pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.components.containers
import qs.components.misc
import qs.services

Scope {
    LazyLoader {
        id: root

        property bool freeze
        property bool closing
        property bool clipboardOnly
        // For ScreenCapture.pickRegion: the region goes to its callback, not to the preview
        property bool forCapture

        // The picker in one of its modes; a capture an extension was waiting for is cancelled by a normal one
        function open(freeze: bool, clipboardOnly: bool, forCapture: bool): void {
            if (!forCapture && ScreenCapture.picking)
                ScreenCapture._deliver(null);
            root.freeze = freeze;
            root.closing = false;
            root.clipboardOnly = clipboardOnly;
            root.forCapture = forCapture;
            root.activeAsync = true;
        }

        // Closed (Esc) without a region: whoever asked for one is told
        onActiveChanged: {
            if (!active && forCapture && ScreenCapture.picking)
                ScreenCapture._deliver(null);
        }

        // The capture goes to the preview window, which outlives the picker
        function preview(path: string, screen: ShellScreen): void {
            // A capture taken with another one still in the preview: that one is saved (it would be lost, and the
            // window could not show the new one), and the new one gets a window of its own
            if (previewLoader.active) {
                (previewLoader.item as ShotPreview)?.save();
                previewLoader.active = false;
            }
            previewLoader.path = path;
            previewLoader.screen = screen;
            previewLoader.active = true;
        }

        Variants {
            model: Screens.screens

            StyledWindow {
                id: win

                required property ShellScreen modelData

                screen: modelData
                name: "area-picker"
                WlrLayershell.exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: root.closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
                mask: root.closing ? empty : null

                anchors.top: true
                anchors.bottom: true
                anchors.left: true
                anchors.right: true

                Region {
                    id: empty
                }

                Picker {
                    loader: root
                    screen: win.modelData
                }
            }
        }
    }

    LazyLoader {
        id: previewLoader

        property string path
        property ShellScreen screen

        ShotPreview {
            screen: previewLoader.screen
            path: previewLoader.path
            onFinished: previewLoader.active = false
        }
    }

    Connections {
        function onRegionRequested(): void {
            root.open(true, false, true);
        }

        target: ScreenCapture
    }

    IpcHandler {
        function open(): void {
            root.open(false, false, false);
        }

        function openFreeze(): void {
            root.open(true, false, false);
        }

        function openClip(): void {
            root.open(false, true, false);
        }

        function openFreezeClip(): void {
            root.open(true, true, false);
        }

        target: "picker"
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenshot"
        description: "Open screenshot tool"
        onPressed: root.open(false, false, false)
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenshotFreeze"
        description: "Open screenshot tool (freeze mode)"
        onPressed: root.open(true, false, false)
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenshotClip"
        description: "Open screenshot tool (clipboard)"
        onPressed: root.open(false, true, false)
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenshotFreezeClip"
        description: "Open screenshot tool (freeze mode, clipboard)"
        onPressed: root.open(true, true, false)
    }
}
