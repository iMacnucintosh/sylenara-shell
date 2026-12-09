pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Sylenara
import Sylenara.Config
import Sylenara.I18n
import qs.utils

// Tips about what does not show by itself (a gesture, a hidden shortcut): each one once, as a toast, right after the
// user did something it is about. Declared here, in `tips`: a new tip is an entry there and an `offer(<context>)`
// where it makes sense. At most one every few minutes, never while the welcome guide or the news are open, and
// none at all with Settings → Notifications → Tips off (or after "No more tips").
Singleton {
    id: root

    // context → its tips, in order: the first one not seen yet (and whose `when` holds) is the one offered
    readonly property var tips: ({
            overviewClosed: [
                {
                    id: "overview-drag",
                    icon: "drag_pan",
                    title: Tr.tr("Move windows by dragging them"),
                    text: Tr.tr("In the activities view you can drag a window onto another desktop, also one of another activity.")
                }
            ],
            launcherOpened: [
                {
                    id: "launcher-search",
                    icon: "calculate",
                    title: Tr.tr("The launcher does sums and commands"),
                    text: Tr.tr("Type 3*3 to see the result, or a word such as «lock» or «dark» to find its command.")
                },
                {
                    id: "launcher-hover",
                    icon: "vertical_align_bottom",
                    title: Tr.tr("The launcher, from the bottom edge"),
                    text: Tr.tr("Rest the pointer on the bottom edge of the screen and the launcher comes up; it goes away when the pointer leaves."),
                    when: () => GlobalConfig.launcher.showOnHover
                }
            ],
            barDesktop: [
                {
                    id: "show-desktop",
                    icon: "desktop_windows",
                    title: Tr.tr("See your desktop"),
                    text: Tr.tr("Click the desktop you are on in the bar and its windows slide away; click again and they come back.")
                },
                {
                    id: "window-preview",
                    icon: "preview",
                    title: Tr.tr("Window previews"),
                    text: Tr.tr("Rest the pointer on an app's icon in the bar to see its window."),
                    when: () => GlobalConfig.activities.windowPreview
                }
            ],
            dashboardOpened: [
                {
                    id: "dashboard-carousel",
                    icon: "view_carousel",
                    title: Tr.tr("More than one widget"),
                    text: Tr.tr("The centre of the panel shows one widget at a time: scroll or drag over it to move to the next one."),
                    when: () => DashWidgets.active.length > 1
                }
            ],
            // arg: the extension just turned on ({ dir, manifest })
            extensionEnabled: [
                {
                    id: "extension-commands",
                    icon: "terminal",
                    title: Tr.tr("Extensions in the terminal"),
                    // TRANSLATORS: %1 = the command, such as "syl ext hydration"
                    text: ext => Tr.tr("Some extensions also take orders from a terminal: %1 lists what this one can do.").arg(`syl ext ${ext?.manifest?.id ?? ""}`),
                    when: ext => (ext?.manifest?.contributes?.commands ?? []).length > 0
                }
            ],
            clipboardClosed: [
                {
                    id: "clipboard-keys",
                    icon: "content_paste",
                    title: Tr.tr("Clipboard shortcuts"),
                    text: Tr.tr("Tab switches between history and favourites, and Ctrl+D deletes the chosen entry.")
                }
            ]
        })

    readonly property string statePath: `${Paths.state}/tips.json`
    readonly property int gapMs: 15 * 60 * 1000
    // Not right after the shell starts: what the user does then is mostly the shell's own start
    readonly property int startDelayMs: 2 * 60 * 1000
    readonly property real startedAt: Date.now()

    property var seen: []
    property bool loaded: false
    property real lastShown: 0

    // Something a tip is about just happened: offer its tip, if there is one to give now
    function offer(context: string): void {
        root.show(context, false, null);
    }

    // Same, with something the tip is about (the extension just turned on…): its text and `when` receive it
    function offerFor(context: string, arg: var): void {
        root.show(context, false, arg);
    }

    // `force` skips the waits (the IPC, to try a tip out); the switch and what was seen still count
    function show(context: string, force: bool, arg: var): bool {
        if (!root.loaded || !GlobalConfig.utilities.toasts.tips)
            return false;
        const now = Date.now();
        if (!force && (now - root.startedAt < root.startDelayMs || (root.lastShown > 0 && now - root.lastShown < root.gapMs)))
            return false;
        // The welcome guide comes first; while it or the news are open, nothing else
        if (!Welcome.state?.seen || Welcome.open || Welcome.newsWindow)
            return false;
        const tip = (root.tips[context] ?? []).find(t => !root.seen.includes(t.id) && (!t.when || t.when(arg)));
        if (!tip)
            return false;
        root.lastShown = now;
        root.markSeen(tip.id);
        const text = typeof tip.text === "function" ? tip.text(arg) : tip.text;
        const toast = Toaster.toast(tip.title, text, tip.icon, Toast.Info, 0, "", [Tr.tr("No more tips"), Tr.tr("Got it")]);
        toast.actionTriggered.connect(index => {
            if (index === 0)
                GlobalConfig.utilities.toasts.tips = false;
        });
        return true;
    }

    function markSeen(id: string): void {
        root.seen = [...root.seen, id];
        stateFile.setText(JSON.stringify({ seen: root.seen }) + "\n");
    }

    // Shows the tips again from the start (`qs -c sylenara ipc call tips reset`)
    function reset(): void {
        root.seen = [];
        root.lastShown = 0;
        stateFile.setText(JSON.stringify({ seen: [] }) + "\n");
    }

    Connections {
        function onOpenChanged(): void {
            if (!Clipboard.open)
                root.offer("clipboardClosed");
        }

        target: Clipboard
    }

    FileView {
        id: stateFile

        path: root.statePath
        printErrors: false
        onLoaded: {
            try {
                root.seen = JSON.parse(text()).seen ?? [];
            } catch (e) {
                root.seen = [];
            }
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }

    IpcHandler {
        // Offers a context's tip now, without the waits (to try one out)
        function offer(context: string): string {
            return root.show(context, true, null) ? "shown" : "nothing to show";
        }

        function reset(): void {
            root.reset();
        }

        function list(): string {
            return JSON.stringify(Object.keys(root.tips).map(c => ({ context: c, tips: root.tips[c].map(t => ({ id: t.id, seen: root.seen.includes(t.id) })) })));
        }

        target: "tips"
    }
}
