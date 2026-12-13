pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Captures for extensions (and anything else that wants an image of the screen without the screenshot preview):
// a region chosen with the screenshot picker, or the whole screen under the pointer. The callback receives
// { path, screen, x, y, width, height } (a PNG that now belongs to the caller, the ShellScreen it was taken on and
// the captured rectangle in that screen's logical coordinates), or null when the user cancelled or it failed.
Singleton {
    id: root

    // Waiting for the picker (modules/areapicker/AreaPicker.qml opens when regionRequested() fires)
    property var _pending: null
    readonly property bool picking: _pending !== null

    signal regionRequested

    // The screenshot picker with a frozen screen; the region goes to the callback instead of the preview
    function pickRegion(callback: var): void {
        // A second request replaces the first, which is told it was cancelled
        if (root._pending)
            root._deliver(null);
        root._pending = callback;
        root.regionRequested();
    }

    // The monitor that has the focus, whole
    function captureScreen(callback: var): void {
        const name = Hypr.focusedMonitor?.name ?? "";
        const screen = Quickshell.screens.find(s => s.name === name) ?? null;
        if (!screen) {
            root._call(callback, null);
            return;
        }
        const path = `/tmp/sylenara-capture-${Quickshell.processId}-${Date.now()}.png`;
        const proc = grimComp.createObject(root, {
            command: ["grim", "-o", name, path]
        });
        proc.exited.connect(code => {
            root._call(callback, code === 0 ? {
                path: path,
                screen: screen,
                x: 0,
                y: 0,
                width: screen.width,
                height: screen.height
            } : null);
            proc.destroy();
        });
        proc.running = true;
    }

    // For the picker: the region it saved, or null when it was closed without one
    function _deliver(result: var): void {
        const callback = root._pending;
        root._pending = null;
        root._call(callback, result);
    }

    function _call(callback: var, result: var): void {
        if (typeof callback !== "function")
            return;
        try {
            callback(result);
        } catch (e) {
            console.warn(`ScreenCapture: the callback failed: ${e}`);
        }
    }

    Component {
        id: grimComp

        Process {
            stdinEnabled: false
        }
    }
}
