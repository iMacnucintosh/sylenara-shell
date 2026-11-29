pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import qs.services

// Weather over the wallpaper (rain, storm, snow, fog, sun), from the current activity (Settings → Activities).
// It reads the wallpaper itself, so the drops refract the real picture. It moves at 30 fps and only while the
// desktop shows (no tiled window on this display): otherwise it stays still on its last frame, which costs
// nothing to keep on screen.
//
// Changing activity, the effect goes with the wallpaper: the old one fades out at once, the new one waits
// for the new wallpaper's transition to start and fades in with it. Moving a slider changes it right away.
Item {
    id: root

    required property ShellScreen screen
    required property Item wallpaper

    // What the current activity asks for
    readonly property var target: Activities.currentDesktopEffect
    readonly property int targetMode: Activities.desktopEffects[target.effect] ?? 0
    readonly property string activityId: Activities.currentActivity?.id ?? ""

    // What is drawn now (set by hand, never bound to the target): it follows the target at once for a
    // change in Settings, and in step with the wallpaper when the activity changes
    property int mode: 0
    property real fade: 0
    property real intensity: 0
    property real lightning: 0

    Component.onCompleted: {
        root.lastActivity = root.activityId;
        root.mode = root.targetMode;
        root.intensity = root.target.intensity;
        root.lightning = root.target.lightning;
        root.fade = root.mode > 0 ? 1 : 0;
    }

    readonly property bool active: (mode > 0 || fade > 0) && !!wallpaper?.item
    readonly property bool desktopShows: Hypr.monitorFor(screen)?.activeWorkspace?.toplevels?.values.every(t => t.lastIpcObject?.floating) ?? true
    readonly property real startedAt: Date.now()

    property string lastActivity
    property bool switching: false

    // The activity's effect and the activity itself change in no fixed order: whichever comes first, an
    // activity that is not the last one seen starts a switch, and nothing of the new effect is drawn yet
    onTargetChanged: sync()
    onActivityIdChanged: sync()

    function sync(): void {
        const id = Activities.currentActivity?.id ?? "";
        if (id !== root.lastActivity) {
            root.beginSwitch(id);
            return;
        }
        if (root.switching)
            return; // it settles to whatever is the target then
        // Picked in Settings, same activity: change at once, fading only from or to nothing
        root.intensity = root.target.intensity;
        root.lightning = root.target.lightning;
        if (root.targetMode === 0) {
            if (root.mode > 0 && !fadeOut.running)
                fadeOut.restart();
        } else {
            const appearing = root.mode === 0 || fadeOut.running || root.fade < 1;
            root.mode = root.targetMode;
            if (appearing) {
                fadeOut.stop();
                fadeIn.restart();
            }
        }
    }

    function beginSwitch(id: string): void {
        root.lastActivity = id;
        root.switching = true;
        fadeIn.stop();
        fadeOut.restart();
        // Wait for the new activity's wallpaper to be on screen with its transition done; with the same
        // wallpaper, only a moment for the look to apply
        const wall = Activities.resolveStyle(id).wallpaper || "";
        const pic = root.wallpaper?.item;
        root.waitWall = wall && (wall !== pic?.shown || !pic?.settled) ? wall : "";
        settleTimer.interval = root.waitWall ? 4000 : 250; // with a wallpaper, a safety net in case it never loads
        settleTimer.restart();
        root.checkWall();
    }

    function settle(): void {
        root.switching = false;
        root.mode = root.targetMode;
        root.intensity = root.target.intensity;
        root.lightning = root.target.lightning;
        if (root.mode > 0)
            fadeIn.restart();
    }

    // The wallpaper the switch waits for ("" = none)
    property string waitWall: ""
    // As soon as the wallpaper's transition starts (the new picture loaded): both come in together
    readonly property bool wallShown: (wallpaper?.item?.progress ?? 0) > 0 && wallpaper.item.shown === waitWall
    onWallShownChanged: checkWall()

    function checkWall(): void {
        if (root.switching && root.waitWall && root.wallShown) {
            settleTimer.stop();
            root.settle(); // waitWall stays until the next switch: clearing it here would loop wallShown
        }
    }

    visible: active

    NumberAnimation {
        id: fadeOut

        target: root
        property: "fade"
        to: 0
        duration: 200
        easing.type: Easing.OutQuad
        onFinished: {
            if (!root.switching && root.targetMode === 0)
                root.mode = 0;
        }
    }

    NumberAnimation {
        id: fadeIn

        target: root
        property: "fade"
        to: 1
        duration: 450
        easing.type: Easing.InOutQuad
    }

    // Settles the switch when there is no new wallpaper to wait for (or it never loads)
    Timer {
        id: settleTimer

        onTriggered: {
            root.waitWall = "";
            root.settle();
        }
    }

    ShaderEffectSource {
        id: picture

        sourceItem: root.active ? root.wallpaper : null
        hideSource: root.active
        live: true
        // At the screen's real resolution, or the wallpaper loses sharpness on a scaled display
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
        running: root.active && (root.desktopShows || fadeIn.running || fadeOut.running)
        // Real seconds (wrapping now and then keeps the float precise)
        onTriggered: shader.time = ((Date.now() - root.startedAt) / 1000) % 1800
    }
}
