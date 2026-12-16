pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Sylenara.State
import qs.components.widgets
import qs.services

// Weather over the wallpaper (rain, storm, snow, fog, sun), from the current activity (Settings → Activities), while
// the live wallpaper is on (quick settings).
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
    // None while the live wallpaper is off (quick settings): it fades out, and back in when turned on
    readonly property bool live: PersistentState.wallpaperPlaying
    // The mode of weather.frag the target asks for. A function, not a binding: in onTargetChanged a binding on target
    // still has the old value, and the effect that came with the weather at boot (rain) was never drawn
    function targetMode(): int {
        return root.live ? (Activities.desktopEffects[root.target.effect] ?? 0) : 0;
    }
    readonly property string activityId: Activities.currentActivity?.id ?? ""

    // What is drawn now (set by hand, never bound to the target): it follows the target at once for a
    // change in Settings, and in step with the wallpaper when the activity changes
    property int mode: 0
    property real fade: 0
    property real intensity: 0
    property real lightning: 0

    Component.onCompleted: {
        root.lastActivity = root.activityId;
        root.mode = root.targetMode();
        root.intensity = root.target.intensity;
        root.lightning = root.target.lightning;
        root.fade = root.mode > 0 ? 1 : 0;
        root.askWeather();
    }

    // Automatic needs the weather, which is only fetched once something asks for it
    readonly property bool wantsWeather: !!target.auto
    onWantsWeatherChanged: askWeather()

    function askWeather(): void {
        if (root.wantsWeather && !Weather.cc)
            Weather.reload();
    }

    readonly property bool active: (mode > 0 || fade > 0) && !!wallpaper?.item
    readonly property bool desktopShows: Hypr.monitorFor(screen)?.activeWorkspace?.toplevels?.values.every(t => t.lastIpcObject?.floating) ?? true

    property string lastActivity
    property bool switching: false

    // The activity's effect and the activity itself change in no fixed order: whichever comes first, an
    // activity that is not the last one seen starts a switch, and nothing of the new effect is drawn yet
    onTargetChanged: sync()
    onActivityIdChanged: sync()
    onLiveChanged: sync()

    function sync(): void {
        const id = Activities.currentActivity?.id ?? "";
        if (id !== root.lastActivity) {
            root.beginSwitch(id);
            return;
        }
        if (root.switching)
            return; // it settles to whatever is the target then
        if (root.target.auto && root.mode > 0 && root.targetMode() > 0 && root.targetMode() !== root.mode && root.fade >= 1) {
            // The weather changed (rain to snow…): the old effect fades out with its settings, the new one in
            root.switching = true;
            root.waitWall = "";
            fadeOut.restart();
            settleTimer.interval = 300;
            settleTimer.restart();
            return;
        }
        // Picked in Settings, same activity: change at once, fading only from or to nothing
        root.intensity = root.target.intensity;
        root.lightning = root.target.lightning;
        if (root.targetMode() === 0) {
            if (root.mode > 0 && !fadeOut.running)
                fadeOut.restart();
        } else {
            const appearing = root.mode === 0 || fadeOut.running || root.fade < 1;
            root.mode = root.targetMode();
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
        root.mode = root.targetMode();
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
            if (!root.switching && root.targetMode() === 0)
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

    WeatherLayer {
        anchors.fill: parent
        source: root.wallpaper
        mode: root.mode
        intensity: root.intensity
        lightning: root.lightning
        fade: root.fade
        running: root.desktopShows || fadeIn.running || fadeOut.running
    }
}
