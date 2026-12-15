import QtQuick
import QtQml
import Quickshell
import Quickshell.Io
import Sylenara
import Sylenara.Config
import qs.components.misc
import qs.services
import qs.modules.nexus

Scope {
    id: root

    property bool launcherInterrupted
    readonly property bool hasFullscreen: Hypr.focusedWorkspace?.toplevels.values.some(t => t.lastIpcObject.fullscreen > 1) ?? false

    // qmllint disable unresolved-type
    // Desktops: the workspace of the monitor with focus, and the window keeps its monitor
    Instantiator {
        model: 10

        CustomShortcut {
            required property int index

            name: `desktopGo${index + 1}`
            description: `Go to desktop ${index + 1}`
            onPressed: Activities.focusWorkspace(index + 1)
        }
    }

    Instantiator {
        model: 10

        CustomShortcut {
            required property int index

            name: `desktopMove${index + 1}`
            description: `Move the active window to desktop ${index + 1}`
            onPressed: Activities.moveActiveWindowToDesktop(index + 1)
        }
    }

    Instantiator {
        model: ["Left", "Right", "Up", "Down"]

        CustomShortcut {
            required property string modelData

            name: `moveToMonitor${modelData}`
            description: `Move the active window to the display on the ${modelData.toLowerCase()}`
            onPressed: Activities.moveActiveWindowToMonitor(modelData.toLowerCase())
        }
    }

    CustomShortcut {
        // qmllint enable unresolved-type
        name: "nexus"
        description: "Open nexus"
        onPressed: WindowFactory.create()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "showall"
        description: "Toggle launcher, dashboard and osd"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const v = ShellState.forActive();
            v.launcher = v.dashboard = v.osd = v.utilities = !(v.launcher || v.dashboard || v.osd || v.utilities);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dashboard"
        description: "Toggle dashboard"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.dashboard = !screenState.dashboard;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "session"
        description: "Toggle session menu"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.session = !screenState.session;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcher"
        description: "Toggle launcher"
        onPressed: root.launcherInterrupted = false
        onReleased: {
            if (!root.launcherInterrupted && !root.hasFullscreen) {
                const screenState = ShellState.forActive();
                screenState.launcher = !screenState.launcher;
            }
            root.launcherInterrupted = false;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcherInterrupt"
        description: "Interrupt launcher keybind"
        onPressed: root.launcherInterrupted = true
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "sidebar"
        description: "Toggle sidebar"
        onPressed: {
            if (root.hasFullscreen || !Config.sidebar.enabled)
                return;
            const screenState = ShellState.forActive();
            screenState.sidebar = !screenState.sidebar;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "utilities"
        description: "Toggle utilities"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.utilities = !screenState.utilities;
        }
    }

    CustomShortcut {
        name: "toggleDarkMode"
        description: "Toggle the dark mode override"
        onPressed: Activities.setForceDark(!Activities.forceDark)
    }

    CustomShortcut {
        name: "workspaceNext"
        description: "Switch to next workspace / desktop"
        onPressed: Activities.focusWorkspaceByOffset(1)
    }

    CustomShortcut {
        name: "workspacePrev"
        description: "Switch to previous workspace / desktop"
        onPressed: Activities.focusWorkspaceByOffset(-1)
    }

    CustomShortcut {
        name: "activityNext"
        description: "Switch to next activity"
        onPressed: Activities.focusActivityByOffset(1)
    }

    CustomShortcut {
        name: "activityPrev"
        description: "Switch to previous activity"
        onPressed: Activities.focusActivityByOffset(-1)
    }

    CustomShortcut {
        name: "activityGo1"
        description: "Jump to activity 1"
        onPressed: Activities.focusActivityByIndex(0)
    }

    CustomShortcut {
        name: "activityGo2"
        description: "Jump to activity 2"
        onPressed: Activities.focusActivityByIndex(1)
    }

    CustomShortcut {
        name: "activityGo3"
        description: "Jump to activity 3"
        onPressed: Activities.focusActivityByIndex(2)
    }

    CustomShortcut {
        name: "activityGo4"
        description: "Jump to activity 4"
        onPressed: Activities.focusActivityByIndex(3)
    }

    CustomShortcut {
        name: "moveToActivityNext"
        description: "Move the active window to the next activity"
        onPressed: Activities.moveActiveWindowToActivityOffset(1)
    }

    CustomShortcut {
        name: "moveToActivityPrev"
        description: "Move the active window to the previous activity"
        onPressed: Activities.moveActiveWindowToActivityOffset(-1)
    }

    CustomShortcut {
        // The close-window keys while the overview is open (services/Activities.qml): the hovered thumbnail
        name: "overviewCloseWindow"
        description: "Close the window under the pointer in the overview"
        onPressed: Activities.closeHoveredWindow()
    }

    CustomShortcut {
        name: "activityOverview"
        description: "Toggle activities overview"
        // Allowed over fullscreen so Super+Tab can escape a game into the overview
        // (workspace/activity switches already work; drawers stay gated).
        onPressed: Activities.toggleOverview()
    }

    IpcHandler {
        function toggle(drawer: string): void {
            if (list().split("\n").includes(drawer)) {
                if (root.hasFullscreen && ["launcher", "session", "dashboard"].includes(drawer))
                    return;
                const screenState = ShellState.forActive();
                screenState[drawer] = !screenState[drawer];
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }

        function list(): string {
            const screenState = ShellState.forActive();
            return Object.keys(screenState).filter(k => typeof screenState[k] === "boolean").join("\n");
        }

        function isOpen(drawer: string): string {
            const screenState = ShellState.forActive();
            if (typeof screenState[drawer] !== "boolean")
                return "unknown";
            return screenState[drawer] ? "1" : "0";
        }

        target: "drawers"
    }

    IpcHandler {
        function open(): void {
            WindowFactory.create();
        }

        // Nexus straight on one page (its PageRegistry id: "updates", "bluetooth"…); Things opens the updates this way
        function openPage(pageId: string): void {
            WindowFactory.openPage(pageId);
        }

        target: "nexus"
    }

    IpcHandler {
        function info(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Info);
        }

        function success(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Success);
        }

        function warn(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Warning);
        }

        function error(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Error);
        }

        target: "toaster"
    }

    LoggingCategory {
        id: lc

        name: "sylenara.qml.shortcuts"
        defaultLogLevel: LoggingCategory.Info
    }
}
