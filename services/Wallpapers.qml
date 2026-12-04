pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Sylenara.Config
import Sylenara.Models
import qs.services
import qs.utils

Searcher {
    id: root

    readonly property string currentNamePath: `${Paths.state}/wallpaper/path.txt`
    readonly property list<string> smartArg: GlobalConfig.services.smartScheme ? [] : ["--no-smart"]
    readonly property string fallback: Quickshell.shellPath("assets/wallpapers/trail-of-footprints.jpg")

    property bool showPreview: false
    readonly property string current: showPreview ? previewPath : actualCurrent
    property string previewPath
    property string actualCurrent
    property bool previewColourLock
    property bool pendingPreviewClear

    function getCategoryFor(w: FileSystemEntry): string {
        let category = w.parentDir.slice(Paths.wallsdir.length + 1);
        if (category.includes("/"))
            category = category.slice(0, category.indexOf("/"));
        return category;
    }

    readonly property string quietCli: Quickshell.shellPath("scripts/sylenara-quiet.py")

    // Use quiet wrapper so apply_terms does not broadcast OSC to every PTY
    // (that spam surfaces as a system notification in some clients).
    function runWallpaper(cliArgs: list<string>): void {
        Quickshell.execDetached(["python3", root.quietCli, ...cliArgs]);
    }

    // A wallpaper from the list other than the one on screen ("" with none). The look belongs to an activity, so the
    // caller stores it there (Activities.setActivityWallpaper) instead of setting it straight away.
    function randomPath(): string {
        const others = root.list.map(w => w.path).filter(p => p !== root.actualCurrent);
        return others.length > 0 ? others[Math.floor(Math.random() * others.length)] : "";
    }

    function setWallpaper(path: string, noSmart = false): void {
        actualCurrent = path;
        const smart = noSmart || !GlobalConfig.services.smartScheme ? ["--no-smart"] : [];
        root.runWallpaper(["wallpaper", "-f", path, ...smart]);
    }

    function preview(path: string): void {
        previewPath = path;
        showPreview = true;

        if (Colours.scheme === "dynamic")
            getPreviewColoursProc.running = true;
    }

    function stopPreview(): void {
        showPreview = false;
        if (previewColourLock)
            pendingPreviewClear = true;
        else
            Colours.showPreview = false;
    }

    onPreviewColourLockChanged: {
        if (!previewColourLock && pendingPreviewClear)
            Colours.showPreview = false;
    }

    list: wallpapers.entries
    key: "relativePath"
    useFuzzy: GlobalConfig.launcher.useFuzzy.wallpapers
    extraOpts: useFuzzy ? ({}) : ({
            forward: false
        })

    IpcHandler {
        function get(): string {
            return root.actualCurrent;
        }

        // Into the current activity, which owns the look (set straight away, the next apply put the activity's back)
        function set(path: string): void {
            Activities.setActivityWallpaper(Activities.styleTargetId(), path);
        }

        function list(): string {
            return root.list.map(w => w.path).join("\n");
        }

        target: "wallpaper"
    }

    FileView {
        path: root.currentNamePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let wall = text().trim();
            if (!wall) {
                wall = root.fallback;
                root.runWallpaper(["wallpaper", "-f", root.fallback, ...root.smartArg]);
            }
            root.actualCurrent = wall;
            root.previewColourLock = false;
        }
        onLoadFailed: {
            root.actualCurrent = root.fallback;
            root.previewColourLock = false;
            root.runWallpaper(["wallpaper", "-f", root.fallback, ...root.smartArg]);
        }
    }

    FileSystemModel {
        id: wallpapers

        recursive: true
        path: Paths.wallsdir
        filter: FileSystemModel.Images | FileSystemModel.Videos
    }

    Process {
        id: getPreviewColoursProc

        command: ["syl", "wallpaper", "-p", root.previewPath, ...root.smartArg]
        stdout: StdioCollector {
            onStreamFinished: {
                Colours.load(text, true);
                Colours.showPreview = true;
            }
        }
    }
}
