pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import qs.services

// An effect drawn over the wallpaper (rain…), from the current activity (Settings → Activities). It reads
// the wallpaper itself, so the drops refract the real picture. It moves at 30 fps and only while the
// desktop shows (no tiled window on this display): otherwise it stays still on its last frame, which costs
// nothing to keep on screen.
Item {
    id: root

    required property ShellScreen screen
    required property Item wallpaper

    readonly property var effect: Activities.currentDesktopEffect
    readonly property string shaderUrl: Activities.desktopEffects[effect.effect] ?? ""
    readonly property bool active: shaderUrl !== "" && !!wallpaper?.item
    readonly property bool desktopShows: Hypr.monitorFor(screen)?.activeWorkspace?.toplevels?.values.every(t => t.lastIpcObject?.floating) ?? true
    readonly property real startedAt: Date.now()

    visible: active

    ShaderEffectSource {
        id: picture

        sourceItem: root.active ? root.wallpaper : null
        hideSource: root.active
        live: true
        // At the screen's real resolution, or the wallpaper loses sharpness on a scaled display
        textureSize: Qt.size(root.width * Screen.devicePixelRatio, root.height * Screen.devicePixelRatio)
    }

    ShaderEffect {
        id: shader

        property var source: picture
        property real time: 0
        property real intensity: root.effect.intensity
        property size size: Qt.size(width, height)

        anchors.fill: parent
        fragmentShader: root.shaderUrl
    }

    Timer {
        interval: 33
        repeat: true
        running: root.active && root.desktopShows
        // Real seconds (wrapping now and then keeps the float precise)
        onTriggered: shader.time = ((Date.now() - root.startedAt) / 1000) % 1800
    }
}
