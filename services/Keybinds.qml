pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Sylenara.Config
import Sylenara.I18n
import qs.utils

Singleton {
    id: root

    property bool loaded
    property var overrides: ({})
    property string conflictWarning

    // The shell's own actions; `catalog` adds those of the loaded extensions
    readonly property list<var> builtinCatalog: [
        // --- Window manager: windows ---
        {
            id: "closeWindow",
            label: () => Tr.tr("Close window"),
            description: () => Tr.tr("Close the active window"),
            defaultBind: "SUPER + C",
            dispatch: "hl.dsp.window.close()",
            category: "windows"
        },
        {
            id: "toggleFloat",
            label: () => Tr.tr("Toggle floating"),
            description: () => Tr.tr("Toggle floating mode for the active window"),
            defaultBind: "SUPER + V",
            dispatch: "hl.dsp.window.float({ action = \"toggle\" })",
            category: "windows"
        },
        {
            id: "togglePseudo",
            label: () => Tr.tr("Toggle pseudo"),
            description: () => Tr.tr("Toggle dwindle pseudo-tiling"),
            defaultBind: "SUPER + P",
            dispatch: "hl.dsp.window.pseudo()",
            category: "windows"
        },
        {
            id: "toggleSplit",
            label: () => Tr.tr("Toggle split"),
            description: () => Tr.tr("Toggle dwindle split direction"),
            defaultBind: "SUPER + J",
            dispatch: "hl.dsp.layout(\"togglesplit\")",
            category: "windows"
        },
        {
            id: "focusLeft",
            label: () => Tr.tr("Focus left"),
            description: () => Tr.tr("Move focus to the window on the left"),
            defaultBind: "SUPER + left",
            dispatch: "hl.dsp.focus({ direction = \"left\" })",
            category: "windows"
        },
        {
            id: "focusRight",
            label: () => Tr.tr("Focus right"),
            description: () => Tr.tr("Move focus to the window on the right"),
            defaultBind: "SUPER + right",
            dispatch: "hl.dsp.focus({ direction = \"right\" })",
            category: "windows"
        },
        {
            id: "focusUp",
            label: () => Tr.tr("Focus up"),
            description: () => Tr.tr("Move focus to the window above"),
            defaultBind: "SUPER + up",
            dispatch: "hl.dsp.focus({ direction = \"up\" })",
            category: "windows"
        },
        {
            id: "focusDown",
            label: () => Tr.tr("Focus down"),
            description: () => Tr.tr("Move focus to the window below"),
            defaultBind: "SUPER + down",
            dispatch: "hl.dsp.focus({ direction = \"down\" })",
            category: "windows"
        },
        {
            id: "focusLast",
            label: () => Tr.tr("Focus last window"),
            description: () => Tr.tr("Toggle focus between the current and previously focused window (any desktop or activity)"),
            defaultBind: "SUPER + grave",
            dispatch: "hl.dsp.focus({ last = true })",
            category: "windows"
        },
        {
            id: "windowDrag",
            label: () => Tr.tr("Move window (drag)"),
            description: () => Tr.tr("Drag the active window with the mouse"),
            defaultBind: "SUPER + mouse:272",
            dispatch: "hl.dsp.window.drag()",
            category: "windows",
            flags: {
                mouse: true
            }
        },
        {
            id: "windowResize",
            label: () => Tr.tr("Resize window (drag)"),
            description: () => Tr.tr("Resize the active window with the mouse"),
            defaultBind: "SUPER + mouse:273",
            dispatch: "hl.dsp.window.resize()",
            category: "windows",
            flags: {
                mouse: true
            }
        },
        // --- Window manager: workspaces ---
        {
            id: "workspace1",
            label: () => Tr.tr("Workspace %1").arg(1),
            description: () => Tr.tr("Switch to workspace %1").arg(1),
            defaultBind: "SUPER + 1",
            global: "sylenara:desktopGo1",
            category: "workspaces"
        },
        {
            id: "workspace2",
            label: () => Tr.tr("Workspace %1").arg(2),
            description: () => Tr.tr("Switch to workspace %1").arg(2),
            defaultBind: "SUPER + 2",
            global: "sylenara:desktopGo2",
            category: "workspaces"
        },
        {
            id: "workspace3",
            label: () => Tr.tr("Workspace %1").arg(3),
            description: () => Tr.tr("Switch to workspace %1").arg(3),
            defaultBind: "SUPER + 3",
            global: "sylenara:desktopGo3",
            category: "workspaces"
        },
        {
            id: "workspace4",
            label: () => Tr.tr("Workspace %1").arg(4),
            description: () => Tr.tr("Switch to workspace %1").arg(4),
            defaultBind: "SUPER + 4",
            global: "sylenara:desktopGo4",
            category: "workspaces"
        },
        {
            id: "workspace5",
            label: () => Tr.tr("Workspace %1").arg(5),
            description: () => Tr.tr("Switch to workspace %1").arg(5),
            defaultBind: "SUPER + 5",
            global: "sylenara:desktopGo5",
            category: "workspaces"
        },
        {
            id: "workspace6",
            label: () => Tr.tr("Workspace %1").arg(6),
            description: () => Tr.tr("Switch to workspace %1").arg(6),
            defaultBind: "SUPER + 6",
            global: "sylenara:desktopGo6",
            category: "workspaces"
        },
        {
            id: "workspace7",
            label: () => Tr.tr("Workspace %1").arg(7),
            description: () => Tr.tr("Switch to workspace %1").arg(7),
            defaultBind: "SUPER + 7",
            global: "sylenara:desktopGo7",
            category: "workspaces"
        },
        {
            id: "workspace8",
            label: () => Tr.tr("Workspace %1").arg(8),
            description: () => Tr.tr("Switch to workspace %1").arg(8),
            defaultBind: "SUPER + 8",
            global: "sylenara:desktopGo8",
            category: "workspaces"
        },
        {
            id: "workspace9",
            label: () => Tr.tr("Workspace %1").arg(9),
            description: () => Tr.tr("Switch to workspace %1").arg(9),
            defaultBind: "SUPER + 9",
            global: "sylenara:desktopGo9",
            category: "workspaces"
        },
        {
            id: "workspace10",
            label: () => Tr.tr("Workspace %1").arg(10),
            description: () => Tr.tr("Switch to workspace %1").arg(10),
            defaultBind: "SUPER + 0",
            global: "sylenara:desktopGo10",
            category: "workspaces"
        },
        {
            id: "moveToWorkspace1",
            label: () => Tr.tr("Move to workspace %1").arg(1),
            description: () => Tr.tr("Move the active window to workspace %1").arg(1),
            defaultBind: "SUPER + SHIFT + 1",
            global: "sylenara:desktopMove1",
            category: "workspaces"
        },
        {
            id: "moveToWorkspace2",
            label: () => Tr.tr("Move to workspace %1").arg(2),
            description: () => Tr.tr("Move the active window to workspace %1").arg(2),
            defaultBind: "SUPER + SHIFT + 2",
            global: "sylenara:desktopMove2",
            category: "workspaces"
        },
        {
            id: "moveToWorkspace3",
            label: () => Tr.tr("Move to workspace %1").arg(3),
            description: () => Tr.tr("Move the active window to workspace %1").arg(3),
            defaultBind: "SUPER + SHIFT + 3",
            global: "sylenara:desktopMove3",
            category: "workspaces"
        },
        {
            id: "moveToWorkspace4",
            label: () => Tr.tr("Move to workspace %1").arg(4),
            description: () => Tr.tr("Move the active window to workspace %1").arg(4),
            defaultBind: "SUPER + SHIFT + 4",
            global: "sylenara:desktopMove4",
            category: "workspaces"
        },
        {
            id: "moveToWorkspace5",
            label: () => Tr.tr("Move to workspace %1").arg(5),
            description: () => Tr.tr("Move the active window to workspace %1").arg(5),
            defaultBind: "SUPER + SHIFT + 5",
            global: "sylenara:desktopMove5",
            category: "workspaces"
        },
        {
            id: "moveToWorkspace6",
            label: () => Tr.tr("Move to workspace %1").arg(6),
            description: () => Tr.tr("Move the active window to workspace %1").arg(6),
            defaultBind: "SUPER + SHIFT + 6",
            global: "sylenara:desktopMove6",
            category: "workspaces"
        },
        {
            id: "moveToWorkspace7",
            label: () => Tr.tr("Move to workspace %1").arg(7),
            description: () => Tr.tr("Move the active window to workspace %1").arg(7),
            defaultBind: "SUPER + SHIFT + 7",
            global: "sylenara:desktopMove7",
            category: "workspaces"
        },
        {
            id: "moveToWorkspace8",
            label: () => Tr.tr("Move to workspace %1").arg(8),
            description: () => Tr.tr("Move the active window to workspace %1").arg(8),
            defaultBind: "SUPER + SHIFT + 8",
            global: "sylenara:desktopMove8",
            category: "workspaces"
        },
        {
            id: "moveToWorkspace9",
            label: () => Tr.tr("Move to workspace %1").arg(9),
            description: () => Tr.tr("Move the active window to workspace %1").arg(9),
            defaultBind: "SUPER + SHIFT + 9",
            global: "sylenara:desktopMove9",
            category: "workspaces"
        },
        {
            id: "moveToWorkspace10",
            label: () => Tr.tr("Move to workspace %1").arg(10),
            description: () => Tr.tr("Move the active window to workspace %1").arg(10),
            defaultBind: "SUPER + SHIFT + 0",
            global: "sylenara:desktopMove10",
            category: "workspaces"
        },
        {
            id: "moveToMonitorLeft",
            label: () => Tr.tr("Move window to the display left"),
            description: () => Tr.tr("Send the active window to the display on the left, on the same desktop, and follow it"),
            defaultBind: "SUPER + ALT + left",
            global: "sylenara:moveToMonitorLeft",
            category: "workspaces"
        },
        {
            id: "moveToMonitorRight",
            label: () => Tr.tr("Move window to the display right"),
            description: () => Tr.tr("Send the active window to the display on the right, on the same desktop, and follow it"),
            defaultBind: "SUPER + ALT + right",
            global: "sylenara:moveToMonitorRight",
            category: "workspaces"
        },
        {
            id: "moveToMonitorUp",
            label: () => Tr.tr("Move window to the display up"),
            description: () => Tr.tr("Send the active window to the display above, on the same desktop, and follow it"),
            defaultBind: "SUPER + ALT + up",
            global: "sylenara:moveToMonitorUp",
            category: "workspaces"
        },
        {
            id: "moveToMonitorDown",
            label: () => Tr.tr("Move window to the display down"),
            description: () => Tr.tr("Send the active window to the display below, on the same desktop, and follow it"),
            defaultBind: "SUPER + ALT + down",
            global: "sylenara:moveToMonitorDown",
            category: "workspaces"
        },
        {
            id: "toggleSpecial",
            label: () => Tr.tr("Toggle scratchpad"),
            description: () => Tr.tr("Show or hide the special workspace"),
            // Unbound by default: right next to WASD, a game lost the focus to an empty dimmed workspace
            defaultBind: "",
            // Hyprland's default configuration gives it these keys; freed while the action has no keys of its own
            hyprlandDefault: "SUPER + S",
            dispatch: "hl.dsp.workspace.toggle_special(\"magic\")",
            category: "workspaces"
        },
        {
            id: "moveToSpecial",
            label: () => Tr.tr("Move to scratchpad"),
            description: () => Tr.tr("Move the active window to the special workspace"),
            // Unbound by default: right next to WASD, a game lost the focus to an empty dimmed workspace
            defaultBind: "",
            // Hyprland's default configuration gives it these keys; freed while the action has no keys of its own
            hyprlandDefault: "SUPER + SHIFT + S",
            dispatch: "hl.dsp.window.move({ workspace = \"special:magic\" })",
            category: "workspaces"
        },
        {
            id: "workspaceNext",
            label: () => Tr.tr("Next workspace"),
            description: () => Tr.tr("Switch to the next desktop (respects activity boundaries unless cross-activity is enabled)"),
            defaultBind: "SUPER + mouse_down",
            global: "sylenara:workspaceNext",
            category: "workspaces"
        },
        {
            id: "workspacePrev",
            label: () => Tr.tr("Previous workspace"),
            description: () => Tr.tr("Switch to the previous desktop (respects activity boundaries unless cross-activity is enabled)"),
            defaultBind: "SUPER + mouse_up",
            global: "sylenara:workspacePrev",
            category: "workspaces"
        },
        {
            id: "activityNext",
            label: () => Tr.tr("Next activity"),
            description: () => Tr.tr("Jump to the first desktop of the next activity"),
            defaultBind: "SUPER + CTRL + Right",
            global: "sylenara:activityNext",
            category: "activities"
        },
        {
            id: "activityPrev",
            label: () => Tr.tr("Previous activity"),
            description: () => Tr.tr("Jump to the first desktop of the previous activity"),
            defaultBind: "SUPER + CTRL + Left",
            global: "sylenara:activityPrev",
            category: "activities"
        },
        {
            id: "activityOverview",
            label: () => Tr.tr("Activities overview"),
            description: () => Tr.tr("Show a preview of all activities and desktops"),
            defaultBind: "SUPER + Tab",
            global: "sylenara:activityOverview",
            category: "activities"
        },
        // --- Window manager: apps ---
        {
            id: "openTerminal",
            label: () => Tr.tr("Terminal"),
            description: () => Tr.tr("Open the terminal"),
            defaultBind: "SUPER + Q",
            dispatch: "hl.dsp.exec_cmd(\"kitty\")",
            category: "apps"
        },
        {
            id: "openFiles",
            label: () => Tr.tr("File manager"),
            description: () => Tr.tr("Open the file manager"),
            defaultBind: "SUPER + E",
            // Resolved at apply-time from GlobalConfig.general.apps.explorer
            dispatch: "hl.dsp.exec_cmd(\"seeker\")",
            category: "apps"
        },
        {
            id: "openMenu",
            label: () => Tr.tr("Launcher (second shortcut)"),
            description: () => Tr.tr("Another shortcut to toggle the app launcher"),
            defaultBind: "SUPER + R",
            global: "sylenara:launcher",
            category: "apps"
        },
        {
            id: "exitHyprland",
            label: () => Tr.tr("Exit Hyprland"),
            description: () => Tr.tr("Exit the compositor session"),
            defaultBind: "SUPER + M",
            dispatch: "hl.dsp.exec_cmd(\"command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch exit\")",
            category: "apps"
        },
        // --- Sylenara shell ---
        {
            id: "launcher",
            label: () => Tr.tr("Launcher"),
            description: () => Tr.tr("Toggle the app launcher"),
            defaultBind: "SUPER + Space",
            global: "sylenara:launcher",
            category: "shell"
        },
        {
            id: "nexus",
            label: () => Tr.tr("Settings"),
            description: () => Tr.tr("Open Sylenara settings"),
            defaultBind: "SUPER + COMMA",
            global: "sylenara:nexus",
            category: "shell"
        },
        {
            id: "dashboard",
            label: () => Tr.tr("Dashboard"),
            description: () => Tr.tr("Toggle the dashboard"),
            defaultBind: "SUPER + D",
            global: "sylenara:dashboard",
            category: "shell"
        },
        {
            id: "session",
            label: () => Tr.tr("Session menu"),
            description: () => Tr.tr("Power / session menu"),
            defaultBind: "CTRL + ALT + Delete",
            global: "sylenara:session",
            category: "shell"
        },
        {
            id: "sidebar",
            label: () => Tr.tr("Side panel"),
            description: () => Tr.tr("Toggle the side panel"),
            defaultBind: "SUPER + N",
            global: "sylenara:sidebar",
            category: "shell"
        },
        {
            id: "utilities",
            label: () => Tr.tr("Utilities"),
            description: () => Tr.tr("Toggle utilities panel"),
            defaultBind: "SUPER + U",
            global: "sylenara:utilities",
            category: "shell"
        },
        {
            id: "toggleDarkMode",
            label: () => Tr.tr("Dark mode"),
            description: () => Tr.tr("Turn the dark mode quick toggle on or off"),
            defaultBind: "",
            global: "sylenara:toggleDarkMode",
            category: "shell"
        },
        {
            id: "showall",
            label: () => Tr.tr("Show panels"),
            description: () => Tr.tr("Toggle launcher, dashboard and OSD"),
            defaultBind: "SUPER + K",
            global: "sylenara:showall",
            category: "shell"
        },
        {
            id: "lock",
            label: () => Tr.tr("Lock screen"),
            description: () => Tr.tr("Lock the session"),
            defaultBind: "SUPER + L",
            global: "sylenara:lock",
            category: "shell",
            flags: {
                locked: true
            }
        },
        {
            id: "clearNotifs",
            label: () => Tr.tr("Clear notifications"),
            description: () => Tr.tr("Dismiss all notifications"),
            defaultBind: "CTRL + ALT + C",
            global: "sylenara:clearNotifs",
            category: "notifications",
            flags: {
                locked: true
            }
        },
        {
            id: "toggleDnd",
            label: () => Tr.tr("Do not disturb"),
            description: () => Tr.tr("Toggle do not disturb"),
            defaultBind: "SUPER + SHIFT + N",
            global: "sylenara:toggleDnd",
            category: "notifications"
        },
        {
            id: "mediaToggle",
            label: () => Tr.tr("Play / pause"),
            description: () => Tr.tr("Toggle media playback"),
            defaultBind: "CTRL + SUPER + Space",
            global: "sylenara:mediaToggle",
            category: "media"
        },
        {
            id: "mediaNext",
            label: () => Tr.tr("Next track"),
            description: () => Tr.tr("Skip to next track"),
            defaultBind: "CTRL + SUPER + Equal",
            global: "sylenara:mediaNext",
            category: "media"
        },
        {
            id: "mediaPrev",
            label: () => Tr.tr("Previous track"),
            description: () => Tr.tr("Go to previous track"),
            defaultBind: "CTRL + SUPER + Minus",
            global: "sylenara:mediaPrev",
            category: "media"
        },
        {
            id: "mediaStop",
            label: () => Tr.tr("Stop media"),
            description: () => Tr.tr("Stop media playback"),
            defaultBind: "CTRL + SUPER + Backspace",
            global: "sylenara:mediaStop",
            category: "media"
        },
        {
            id: "brightnessUp",
            label: () => Tr.tr("Brightness up"),
            description: () => Tr.tr("Increase screen brightness"),
            defaultBind: "XF86MonBrightnessUp",
            global: "sylenara:brightnessUp",
            category: "system",
            flags: {
                locked: true,
                repeating: true
            }
        },
        {
            id: "brightnessDown",
            label: () => Tr.tr("Brightness down"),
            description: () => Tr.tr("Decrease screen brightness"),
            defaultBind: "XF86MonBrightnessDown",
            global: "sylenara:brightnessDown",
            category: "system",
            flags: {
                locked: true,
                repeating: true
            }
        },
        {
            id: "screenshot",
            label: () => Tr.tr("Screenshot region"),
            description: () => Tr.tr("Capture a screen region"),
            defaultBind: "ALT + Sys_Req",
            global: "sylenara:screenshot",
            category: "capture"
        },
        {
            id: "screenshotFreeze",
            label: () => Tr.tr("Screenshot region (freeze)"),
            description: () => Tr.tr("Capture a region with a frozen screen"),
            defaultBind: "SHIFT + Print",
            global: "sylenara:screenshotFreeze",
            category: "capture"
        },
        {
            id: "screenshotClip",
            label: () => Tr.tr("Screenshot to clipboard"),
            description: () => Tr.tr("Capture a region to the clipboard"),
            defaultBind: "SUPER + Print",
            global: "sylenara:screenshotClip",
            category: "capture"
        },
        {
            id: "screenshotFreezeClip",
            label: () => Tr.tr("Screenshot freeze + clipboard"),
            description: () => Tr.tr("Frozen region capture to the clipboard"),
            defaultBind: "Print",
            global: "sylenara:screenshotFreezeClip",
            category: "capture"
        },
        {
            id: "clipboard",
            label: () => Tr.tr("Clipboard history"),
            description: () => Tr.tr("Open clipboard history and paste into the focused window"),
            defaultBind: "SUPER + SHIFT + V",
            global: "sylenara:clipboard",
            category: "shell"
        },
        {
            id: "toggleFullscreen",
            label: () => Tr.tr("Toggle fullscreen"),
            description: () => Tr.tr("Make the active window fullscreen or back"),
            defaultBind: "SUPER + F",
            dispatch: "hl.dsp.window.fullscreen()",
            category: "windows"
        },
        {
            id: "moveWindowLeft",
            label: () => Tr.tr("Move window left"),
            description: () => Tr.tr("Move the active window left"),
            defaultBind: "SUPER + SHIFT + Left",
            dispatch: "hl.dsp.window.move({ direction = \"left\" })",
            category: "windows"
        },
        {
            id: "moveWindowRight",
            label: () => Tr.tr("Move window right"),
            description: () => Tr.tr("Move the active window right"),
            defaultBind: "SUPER + SHIFT + Right",
            dispatch: "hl.dsp.window.move({ direction = \"right\" })",
            category: "windows"
        },
        {
            id: "moveWindowUp",
            label: () => Tr.tr("Move window up"),
            description: () => Tr.tr("Move the active window up"),
            defaultBind: "SUPER + SHIFT + Up",
            dispatch: "hl.dsp.window.move({ direction = \"up\" })",
            category: "windows"
        },
        {
            id: "moveWindowDown",
            label: () => Tr.tr("Move window down"),
            description: () => Tr.tr("Move the active window down"),
            defaultBind: "SUPER + SHIFT + Down",
            dispatch: "hl.dsp.window.move({ direction = \"down\" })",
            category: "windows"
        },
        {
            id: "togglePin",
            label: () => Tr.tr("Pin window"),
            description: () => Tr.tr("Keep the active floating window on every workspace"),
            defaultBind: "SUPER + SHIFT + P",
            dispatch: "hl.dsp.window.pin()",
            category: "windows"
        },
        {
            id: "activityGo1",
            label: () => Tr.tr("Activity %1").arg(1),
            description: () => Tr.tr("Jump to the first desktop of activity %1").arg(1),
            defaultBind: "SUPER + CTRL + 1",
            global: "sylenara:activityGo1",
            category: "activities"
        },
        {
            id: "activityGo2",
            label: () => Tr.tr("Activity %1").arg(2),
            description: () => Tr.tr("Jump to the first desktop of activity %1").arg(2),
            defaultBind: "SUPER + CTRL + 2",
            global: "sylenara:activityGo2",
            category: "activities"
        },
        {
            id: "activityGo3",
            label: () => Tr.tr("Activity %1").arg(3),
            description: () => Tr.tr("Jump to the first desktop of activity %1").arg(3),
            defaultBind: "SUPER + CTRL + 3",
            global: "sylenara:activityGo3",
            category: "activities"
        },
        {
            id: "activityGo4",
            label: () => Tr.tr("Activity %1").arg(4),
            description: () => Tr.tr("Jump to the first desktop of activity %1").arg(4),
            defaultBind: "SUPER + CTRL + 4",
            global: "sylenara:activityGo4",
            category: "activities"
        },
        {
            id: "moveToActivityNext",
            label: () => Tr.tr("Move window to next activity"),
            description: () => Tr.tr("Send the active window to the next activity and follow it"),
            defaultBind: "SUPER + CTRL + SHIFT + Right",
            global: "sylenara:moveToActivityNext",
            category: "activities"
        },
        {
            id: "moveToActivityPrev",
            label: () => Tr.tr("Move window to previous activity"),
            description: () => Tr.tr("Send the active window to the previous activity and follow it"),
            defaultBind: "SUPER + CTRL + SHIFT + Left",
            global: "sylenara:moveToActivityPrev",
            category: "activities"
        },
        {
            id: "volumeUp",
            label: () => Tr.tr("Volume up"),
            description: () => Tr.tr("Raise the volume of the default output"),
            defaultBind: "XF86AudioRaiseVolume",
            dispatch: "hl.dsp.exec_cmd(\"wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+\")",
            category: "system",
            flags: {
                locked: true,
                repeating: true
            }
        },
        {
            id: "volumeDown",
            label: () => Tr.tr("Volume down"),
            description: () => Tr.tr("Lower the volume of the default output"),
            defaultBind: "XF86AudioLowerVolume",
            dispatch: "hl.dsp.exec_cmd(\"wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-\")",
            category: "system",
            flags: {
                locked: true,
                repeating: true
            }
        },
        {
            id: "volumeMute",
            label: () => Tr.tr("Mute"),
            description: () => Tr.tr("Mute or unmute the default output"),
            defaultBind: "XF86AudioMute",
            dispatch: "hl.dsp.exec_cmd(\"wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle\")",
            category: "system",
            flags: {
                locked: true,
                repeating: true
            }
        },
        {
            id: "micMute",
            label: () => Tr.tr("Mute microphone"),
            description: () => Tr.tr("Mute or unmute the default input"),
            defaultBind: "XF86AudioMicMute",
            dispatch: "hl.dsp.exec_cmd(\"wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle\")",
            category: "system",
            flags: {
                locked: true,
                repeating: true
            }
        }
    ]

    // Actions of the loaded extensions (Extensions.actions), as catalog entries: id "ext.<extension>.<action>", one
    // category per extension. Their suggested keys only when no shortcut of the shell nor an earlier extension
    // action has them (a new extension never takes keys away).
    readonly property var extensionCatalog: {
        const used = new Set();
        for (const a of root.builtinCatalog)
            used.add(root.normalizeBind(a.id in root.overrides ? root.overrides[a.id] : a.defaultBind));
        const out = [];
        for (const a of Extensions.actions) {
            const id = `ext.${a.extId}.${a.id}`;
            const suggested = root.normalizeBind(a.defaultBind);
            const free = suggested && !used.has(suggested);
            const bind = id in root.overrides ? root.overrides[id] : (free ? a.defaultBind : "");
            used.add(root.normalizeBind(bind));
            out.push({
                id: id,
                label: () => Tr.tr(a.name),
                description: () => a.description ? Tr.tr(a.description) : "",
                defaultBind: free ? a.defaultBind : "",
                global: `sylenara:${a.shortcut}`,
                category: `ext:${a.extId}`,
                categoryName: a.extName
            });
        }
        return out;
    }

    readonly property var catalog: [...root.builtinCatalog, ...root.extensionCatalog]

    // Sections of the shortcuts page, in order: the shell's, then one per extension with actions
    readonly property var categories: {
        const out = ["windows", "workspaces", "activities", "apps", "shell", "notifications", "media", "system", "capture"];
        for (const a of root.extensionCatalog)
            if (!out.includes(a.category))
                out.push(a.category);
        return out;
    }

    function categoryLabel(category: string): string {
        if (root.categoryLabels[category])
            return root.categoryLabels[category]();
        const ext = root.extensionCatalog.find(a => a.category === category);
        return ext ? Tr.tr(ext.categoryName) : category;
    }

    // An extension came or went: its shortcuts are bound or dropped (only when the file changes)
    onCatalogChanged: {
        if (root.loaded)
            root.apply();
    }

    readonly property var categoryLabels: ({
            windows: () => Tr.tr("Windows"),
            workspaces: () => Tr.tr("Workspaces"),
            activities: () => Tr.tr("Activities"),
            apps: () => Tr.tr("Applications"),
            shell: () => Tr.tr("Shell"),
            notifications: () => Tr.tr("Notifications"),
            media: () => Tr.tr("Media"),
            system: () => Tr.tr("System"),
            capture: () => Tr.tr("Screenshots")
        })

    function normalizeBind(bind: string): string {
        return (bind || "").replace(/\s+/g, "").toLowerCase();
    }

    function bindFor(actionId: string): string {
        if (actionId in root.overrides)
            return root.overrides[actionId] ?? "";
        const action = root.catalog.find(a => a.id === actionId);
        return action?.defaultBind ?? "";
    }

    function isDefault(actionId: string): bool {
        if (!(actionId in root.overrides))
            return true;
        const action = root.catalog.find(a => a.id === actionId);
        return root.normalizeBind(root.overrides[actionId] ?? "") === root.normalizeBind(action?.defaultBind ?? "");
    }

    function findConflict(actionId: string, bind: string): var {
        const norm = root.normalizeBind(bind);
        if (!norm)
            return null;
        for (const action of root.catalog) {
            if (action.id === actionId)
                continue;
            if (root.normalizeBind(root.bindFor(action.id)) === norm)
                return action;
        }
        return null;
    }

    function setBind(actionId: string, bind: string, replaceConflict: bool): bool {
        root.conflictWarning = "";
        const trimmed = (bind || "").trim();

        if (trimmed) {
            const conflict = root.findConflict(actionId, trimmed);
            if (conflict) {
                if (!replaceConflict) {
                    root.conflictWarning = Tr.tr("Already used by “%1”").arg(conflict.label());
                    return false;
                }
                root.overrides[conflict.id] = "";
            }
        }

        const action = root.catalog.find(a => a.id === actionId);
        if (!action)
            return false;

        if (!trimmed || root.normalizeBind(trimmed) === root.normalizeBind(action.defaultBind))
            delete root.overrides[actionId];
        else
            root.overrides[actionId] = trimmed;

        // Trigger property change for UI
        root.overrides = Object.assign({}, root.overrides);
        root.persist();
        root.apply();
        return true;
    }

    function resetBind(actionId: string): void {
        delete root.overrides[actionId];
        root.overrides = Object.assign({}, root.overrides);
        root.conflictWarning = "";
        root.persist();
        root.apply();
    }

    function resetAll(): void {
        root.overrides = {};
        root.conflictWarning = "";
        root.persist();
        root.apply();
    }

    // ── Export / import of the current shortcuts ────────────────────────────────────────────────
    // The file is {"format": "sylenara-keybinds", "version": 1, "binds": {<action id>: <bind>}}: the same
    // overrides keybinds.json keeps (what differs from the defaults; "" = unbound).
    readonly property string exportName: "sylenara-keybinds.json"
    // Result of the last export / import, for the page: {ok, text}
    property var ioResult: null

    function exportTo(folder: string): void {
        const dir = folder.startsWith("file://") ? decodeURIComponent(folder.slice(7)) : folder;
        const path = `${dir.replace(/\/+$/, "")}/${root.exportName}`;
        exportFile.path = path;
        exportFile.setText(JSON.stringify({
                format: "sylenara-keybinds",
                version: 1,
                binds: root.overrides
            }, null, 4) + "\n");
        // Paths.shortenHome keeps the message short
        root.ioResult = {
            ok: true,
            text: Tr.tr("Exported to %1").arg(Paths.shortenHome(path))
        };
    }

    function importFrom(path: string): void {
        importFile.path = "";
        importFile.path = path;
    }

    // Validates an imported document; returns {binds, applied, ignored} or null if it is not a keybinds file
    function parseImport(raw: string): var {
        let data;
        try {
            data = JSON.parse(raw);
        } catch (e) {
            return null;
        }
        if (!data || typeof data !== "object" || typeof data.binds !== "object" || data.binds === null || Array.isArray(data.binds))
            return null;
        if (data.format !== undefined && data.format !== "sylenara-keybinds")
            return null;
        const binds = {};
        let ignored = 0;
        for (const id of Object.keys(data.binds)) {
            const action = root.catalog.find(a => a.id === id);
            const value = data.binds[id];
            if (!action || typeof value !== "string" || value.length > 80) {
                ignored++;
                continue;
            }
            const bind = value.trim();
            if (bind && root.normalizeBind(bind) === root.normalizeBind(action.defaultBind))
                continue; // same as the default: nothing to store
            binds[id] = bind;
        }
        // Two actions on the same shortcut would fight in Hyprland: keep the first and unbind the rest
        const seen = {};
        for (const action of root.catalog) {
            const bind = action.id in binds ? binds[action.id] : action.defaultBind;
            const norm = root.normalizeBind(bind);
            if (!norm)
                continue;
            if (norm in seen) {
                if (action.id in binds) {
                    binds[action.id] = "";
                    ignored++;
                }
                continue;
            }
            seen[norm] = action.id;
        }
        return {
            binds: binds,
            applied: Object.keys(binds).length,
            ignored: ignored
        };
    }

    function persist(): void {
        storage.setText(JSON.stringify({
                binds: root.overrides
            }, null, 4) + "\n");
    }

    function flagsLua(flags: var): string {
        if (!flags)
            return "";
        const parts = [];
        if (flags.locked)
            parts.push("locked = true");
        if (flags.release)
            parts.push("release = true");
        if (flags.repeating)
            parts.push("repeating = true");
        if (flags.mouse)
            parts.push("mouse = true");
        if (parts.length === 0)
            return "";
        return `, { ${parts.join(", ")} }`;
    }

    function dispatcherLua(action: var): string {
        if (action.global)
            return `hl.dsp.global("${Strings.luaString(action.global)}")`;
        if (action.id === "openFiles") {
            // Hyprland runs it through sh, and its PATH has no ~/.local/bin: put it first, so a user-local build
            // (development) wins and a packaged one (/usr/bin) is found otherwise. Each word single-quoted.
            const parts = GlobalConfig.general.apps.explorer;
            const argv = (parts && parts.length) ? Array.from(parts).map(String) : ["seeker"];
            const cmd = argv.map(a => `'${a.replace(/'/g, "'\\''")}'`).join(" ");
            return `hl.dsp.exec_cmd("${Strings.luaString(`PATH="$HOME/.local/bin:$PATH" exec ${cmd}`)}")`;
        }
        if (action.dispatch)
            return action.dispatch;
        return "hl.dsp.no_op()";
    }

    readonly property string grabSubmap: "sylenara-keybind-grab"

    function generateLua(): string {
        let out = "-- Auto-generated by Sylenara Keybinds. Do not edit.\n";
        out += "-- Source: ~/.config/sylenara/keybinds.json\n\n";

        // Grab submap: while recording, compositor shortcuts are suppressed so
        // keys reach the settings UI (Plasma-style). Needs ≥1 bind to register.
        out += `hl.define_submap("${root.grabSubmap}", function()\n`;
        out += `    hl.bind("Escape", hl.dsp.submap("reset"), { non_consuming = true })\n`;
        out += `end)\n\n`;

        // Keys Hyprland's default configuration (where a hyprland.lua starts from) gives an action that Sylenara leaves
        // without keys: freed, so that they do not keep doing it behind the shell's back. Not when one of the
        // shell's actions uses them, which binds them below.
        const used = new Set(root.catalog.map(a => root.normalizeBind(root.bindFor(a.id))));
        for (const action of root.catalog) {
            const keys = action.hyprlandDefault ?? "";
            if (keys && !root.bindFor(action.id) && !used.has(root.normalizeBind(keys)))
                out += `hl.unbind("${Strings.luaString(keys)}") -- ${action.id}: unbound in Sylenara\n`;
        }
        out += "\n";

        for (const action of root.catalog) {
            const bind = root.bindFor(action.id);
            if (!bind) {
                out += `-- ${action.id}: unbound\n`;
                continue;
            }
            // A plain left or right click would take every click of the desktop (a wrong recording did it): never
            if (root.isBareClick(bind)) {
                out += `-- ${action.id}: ${bind} ignored (a click without a modifier would take every click)\n`;
                continue;
            }
            // Replace whatever hyprland.lua bound to the same keys (Hyprland's default config has Super+Q, Super+C, Super+E…):
            // without this both actions run (two terminals for one Super+Q)
            const key = Strings.luaString(bind);
            out += `hl.unbind("${key}")\n`;
            out += `hl.bind("${key}", ${root.dispatcherLua(action)}${root.flagsLua(action.flags)})\n`;
        }
        return out;
    }

    // What apply() last wrote: the same file again would only cost a reload of Hyprland
    property string _appliedLua

    function apply(): void {
        const lua = root.generateLua();
        if (lua === root._appliedLua)
            return;
        root._appliedLua = lua;
        luaFile.setText(lua);
        Quickshell.execDetached(["hyprctl", "reload"]);
    }

    // Point the keys of an action somewhere else until restoreBind() (the overview takes the close-window keys):
    // live, with hyprctl eval, so the file keeps the real binding and any reload puts it back
    function bindTemporarily(actionId: string, dispatcher: string): void {
        const bind = root.bindFor(actionId);
        if (!bind || root.isBareClick(bind))
            return;
        const key = Strings.luaString(bind);
        Quickshell.execDetached(["hyprctl", "eval", `hl.unbind("${key}"); hl.bind("${key}", ${dispatcher})`]);
    }

    function restoreBind(actionId: string): void {
        const action = root.catalog.find(a => a.id === actionId);
        const bind = root.bindFor(actionId);
        if (!action || !bind || root.isBareClick(bind))
            return;
        const key = Strings.luaString(bind);
        Quickshell.execDetached(["hyprctl", "eval", `hl.unbind("${key}"); hl.bind("${key}", ${root.dispatcherLua(action)}${root.flagsLua(action.flags)})`]);
    }

    function setGrabActive(active: bool): void {
        const target = active ? root.grabSubmap : "reset";
        Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.submap("${target}")`]);
    }

    function keyEventToBind(event: var): string {
        const key = event.key;
        const modOnly = [Qt.Key_Control, Qt.Key_Shift, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_AltGr, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Hyper_L, Qt.Key_Hyper_R];
        if (modOnly.includes(key))
            return "";

        const mods = [];
        // Ignore the modifier bit that matches the key itself when relevant
        if (event.modifiers & Qt.MetaModifier)
            mods.push("SUPER");
        if (event.modifiers & Qt.ControlModifier)
            mods.push("CTRL");
        if (event.modifiers & Qt.AltModifier)
            mods.push("ALT");
        if (event.modifiers & Qt.ShiftModifier)
            mods.push("SHIFT");

        const name = root.qtKeyToHypr(key, event.text || "");
        if (!name)
            return "";

        return [...mods, name].join(" + ");
    }

    // Left or right click with no modifier: as a shortcut it would take every click
    function isBareClick(bind: string): bool {
        return bind === "mouse:272" || bind === "mouse:273";
    }

    // A mouse button while recording, with the modifiers held (as for keys). "" for a plain left or right click,
    // which cannot be a shortcut (the click that picks another row would become one)
    function mouseEventToBind(button: int, modifiers: int): string {
        const mods = [];
        if (modifiers & Qt.MetaModifier)
            mods.push("SUPER");
        if (modifiers & Qt.ControlModifier)
            mods.push("CTRL");
        if (modifiers & Qt.AltModifier)
            mods.push("ALT");
        if (modifiers & Qt.ShiftModifier)
            mods.push("SHIFT");
        // Hyprland BTN_* codes: left 272, right 273, middle 274, back 275, forward 276
        const map = {
            [Qt.LeftButton]: "mouse:272",
            [Qt.RightButton]: "mouse:273",
            [Qt.MiddleButton]: "mouse:274",
            [Qt.BackButton]: "mouse:275",
            [Qt.ForwardButton]: "mouse:276"
        };
        const name = map[button] ?? "";
        if (!name || (mods.length === 0 && root.isBareClick(name)))
            return "";
        return [...mods, name].join(" + ");
    }

    function qtKeyToHypr(key: int, text: string): string {
        const special = {
            [Qt.Key_Escape]: "Escape",
            [Qt.Key_Tab]: "Tab",
            [Qt.Key_Backtab]: "Tab",
            [Qt.Key_Backspace]: "Backspace",
            [Qt.Key_Return]: "Return",
            [Qt.Key_Enter]: "Return",
            [Qt.Key_Insert]: "Insert",
            [Qt.Key_Delete]: "Delete",
            [Qt.Key_Pause]: "Pause",
            [Qt.Key_Print]: "Print",
            [Qt.Key_SysReq]: "Sys_Req",
            [Qt.Key_Home]: "Home",
            [Qt.Key_End]: "End",
            [Qt.Key_Left]: "Left",
            [Qt.Key_Up]: "Up",
            [Qt.Key_Right]: "Right",
            [Qt.Key_Down]: "Down",
            [Qt.Key_PageUp]: "Page_Up",
            [Qt.Key_PageDown]: "Page_Down",
            [Qt.Key_CapsLock]: "Caps_Lock",
            [Qt.Key_NumLock]: "Num_Lock",
            [Qt.Key_ScrollLock]: "Scroll_Lock",
            [Qt.Key_F1]: "F1",
            [Qt.Key_F2]: "F2",
            [Qt.Key_F3]: "F3",
            [Qt.Key_F4]: "F4",
            [Qt.Key_F5]: "F5",
            [Qt.Key_F6]: "F6",
            [Qt.Key_F7]: "F7",
            [Qt.Key_F8]: "F8",
            [Qt.Key_F9]: "F9",
            [Qt.Key_F10]: "F10",
            [Qt.Key_F11]: "F11",
            [Qt.Key_F12]: "F12",
            // Extra F-keys often used when remapping mouse side buttons
            [Qt.Key_F13]: "F13",
            [Qt.Key_F14]: "F14",
            [Qt.Key_F15]: "F15",
            [Qt.Key_F16]: "F16",
            [Qt.Key_F17]: "F17",
            [Qt.Key_F18]: "F18",
            [Qt.Key_F19]: "F19",
            [Qt.Key_F20]: "F20",
            [Qt.Key_F21]: "F21",
            [Qt.Key_F22]: "F22",
            [Qt.Key_F23]: "F23",
            [Qt.Key_F24]: "F24",
            [Qt.Key_F25]: "F25",
            [Qt.Key_F26]: "F26",
            [Qt.Key_F27]: "F27",
            [Qt.Key_F28]: "F28",
            [Qt.Key_F29]: "F29",
            [Qt.Key_F30]: "F30",
            [Qt.Key_F31]: "F31",
            [Qt.Key_F32]: "F32",
            [Qt.Key_F33]: "F33",
            [Qt.Key_F34]: "F34",
            [Qt.Key_F35]: "F35",
            [Qt.Key_Space]: "Space",
            [Qt.Key_Minus]: "Minus",
            [Qt.Key_Equal]: "Equal",
            [Qt.Key_Plus]: "Equal",
            [Qt.Key_Comma]: "comma",
            [Qt.Key_Period]: "Period",
            [Qt.Key_Slash]: "Slash",
            [Qt.Key_Semicolon]: "Semicolon",
            [Qt.Key_Apostrophe]: "Apostrophe",
            [Qt.Key_BracketLeft]: "bracketleft",
            [Qt.Key_BracketRight]: "bracketright",
            [Qt.Key_Backslash]: "backslash",
            [Qt.Key_QuoteLeft]: "grave",
            [Qt.Key_VolumeMute]: "XF86AudioMute",
            [Qt.Key_VolumeDown]: "XF86AudioLowerVolume",
            [Qt.Key_VolumeUp]: "XF86AudioRaiseVolume",
            [Qt.Key_MediaPlay]: "XF86AudioPlay",
            [Qt.Key_MediaStop]: "XF86AudioStop",
            [Qt.Key_MediaPrevious]: "XF86AudioPrev",
            [Qt.Key_MediaNext]: "XF86AudioNext",
            [Qt.Key_MonBrightnessUp]: "XF86MonBrightnessUp",
            [Qt.Key_MonBrightnessDown]: "XF86MonBrightnessDown"
        };

        if (special[key])
            return special[key];

        // Letters / digits
        if (key >= Qt.Key_A && key <= Qt.Key_Z)
            return String.fromCharCode(key);
        if (key >= Qt.Key_0 && key <= Qt.Key_9)
            return String.fromCharCode(key);

        if (text && text.length === 1 && text !== " ")
            return text.toUpperCase() === text.toLowerCase() ? text : text.toUpperCase();

        return "";
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.config}/keybinds.json`
        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.overrides = data.binds ?? {};
            } catch (e) {
                root.overrides = {};
            }
            root.loaded = true;
            root.apply();
        }
        onLoadFailed: err => {
            root.overrides = {};
            root.loaded = true;
            if (err === FileViewError.FileNotFound) {
                Qt.callLater(() => {
                    root.persist();
                    root.apply();
                });
            }
        }
    }

    FileView {
        id: exportFile

        printErrors: false
        onSaveFailed: root.ioResult = {
            ok: false,
            text: Tr.tr("Could not write the file")
        }
    }

    FileView {
        id: importFile

        printErrors: false
        onLoaded: {
            const r = root.parseImport(text());
            if (!r) {
                root.ioResult = {
                    ok: false,
                    text: Tr.tr("That is not a Sylenara shortcuts file")
                };
                return;
            }
            root.overrides = r.binds;
            root.conflictWarning = "";
            root.persist();
            root.apply();
            root.ioResult = {
                ok: true,
                text: r.ignored > 0 ? Tr.trN("Imported %n custom shortcut (%1 ignored)", "Imported %n custom shortcuts (%1 ignored)", r.applied).arg(r.ignored) : Tr.trN("Imported %n custom shortcut", "Imported %n custom shortcuts", r.applied)
            };
        }
        onLoadFailed: root.ioResult = {
            ok: false,
            text: Tr.tr("Could not read the file")
        }
    }

    FileView {
        id: luaFile

        printErrors: false
        path: `${Quickshell.env("HOME")}/.config/hypr/sylenara-binds.lua`
    }
}
