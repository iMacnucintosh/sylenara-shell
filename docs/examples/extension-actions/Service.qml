import QtQuick
import Quickshell
import qs.services

// Actions (manifest contributes.actions): the base lists them in the launcher (unless "launcher": false) and in
// Settings → Shortcuts, and calls action(id) from either. ScreenCapture gives the image: a region chosen with the
// screenshot picker (pickRegion) or the focused screen (captureScreen). The PNG belongs to the extension afterwards.
Scope {
    id: root

    required property var ext

    function action(id: string): void {
        if (id === "region")
            ScreenCapture.pickRegion(root.report);
        else if (id === "screen")
            ScreenCapture.captureScreen(root.report);
    }

    // r: { path, screen, x, y, width, height } or null (cancelled)
    function report(r: var): void {
        if (!r) {
            console.log("actions-example: cancelled");
            return;
        }
        console.log(`actions-example: ${r.width}x${r.height} at ${r.x},${r.y} on ${r.screen.name} → ${r.path}`);
        Quickshell.execDetached(["rm", "-f", r.path]);
    }
}
