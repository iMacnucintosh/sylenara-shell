import QtQuick
import QtQuick.Window

// Draws a weather effect (weather.frag) over another item, which it reads and hides: the drops refract the
// real picture. Used by the desktop (modules/background/DesktopEffect.qml) and the previews of Settings →
// Activities. It only draws while it has an effect (mode > 0 or still fading) and moves at 30 fps while
// `running`; otherwise it stays on its last frame.
Item {
    id: root

    // The picture under the effect (a wallpaper)
    property Item source
    // 0 none, 1 rain, 2 storm, 3 snow, 4 fog, 5 sun (Activities.desktopEffects)
    property int mode: 0
    property real intensity: 0.2
    property real lightning: 0.3
    // 0 = the plain picture, 1 = the full effect
    property real fade: 1
    property bool running: true

    readonly property bool active: (mode > 0 && fade > 0) && !!source
    readonly property real startedAt: Date.now()

    visible: active

    ShaderEffectSource {
        id: picture

        sourceItem: root.active ? root.source : null
        hideSource: root.active
        live: true
        // At the real resolution, or the wallpaper loses sharpness on a scaled display
        textureSize: Qt.size(root.width * Screen.devicePixelRatio, root.height * Screen.devicePixelRatio)
        // Fog reads blurred copies of the wallpaper (to soften what it covers and take the scene's light)
        mipmap: root.mode === 4
    }

    ShaderEffect {
        id: shader

        property var source: picture
        property real time: 0
        property real intensity: root.intensity
        property size size: Qt.size(width, height)
        property real mode: root.mode
        property real lightning: root.lightning
        property real fade: root.fade

        anchors.fill: parent
        fragmentShader: "qrc:/shaders/weather.frag.qsb"
    }

    Timer {
        interval: 33
        repeat: true
        running: root.active && root.running
        // Real seconds (wrapping now and then keeps the float precise)
        onTriggered: shader.time = ((Date.now() - root.startedAt) / 1000) % 1800
    }
}
