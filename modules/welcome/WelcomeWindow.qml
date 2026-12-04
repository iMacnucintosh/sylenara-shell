pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import M3Shapes
import Sylenara.Config
import Sylenara.I18n
import Sylenara.Multimedia
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

// The welcome assistant window (see services/Welcome.qml). Six steps: a cover, the look of the desktop changed live,
// what is inside, the apps of the family, the essential shortcuts, and done. Skipping or finishing both count as seen.
FloatingWindow {
    id: win

    readonly property int stepCount: 6
    property int step: 0
    // Which way the last move went (1 forwards, -1 back): the new page slides in from that side
    property int direction: 1

    property bool done: false

    // The orb is one item of the window that flies to the slot each step reserves for it: big and
    // centred in the first and last steps, small beside the title in the rest. Position = centre of the orb.
    property Item slot: null
    property real slotOrb: 150
    property real orbCx: 0
    property real orbCy: 0
    property real orbPx: 150
    // False until the first placement: the orb must not fly in from a corner when the window opens
    property bool placed: false

    // What the "Make it yours" step changes: the look of Home, which the other activities inherit
    readonly property string targetId: Activities.principalId

    function go(to: int): void {
        if (to < 0 || to >= win.stepCount || to === win.step)
            return;
        win.direction = to > win.step ? 1 : -1;
        win.step = to;
    }

    function registerSlot(item: Item, orbSize: real): void {
        win.slot = item;
        win.slotOrb = orbSize;
        settle.restart();
    }

    function syncOrb(): void {
        if (!win.slot)
            return;
        const p = win.slot.mapToItem(win.contentItem, win.slot.width / 2, win.slot.height / 2);
        // Where the slot ends up, not where the sliding page has it now
        win.orbCx = p.x - slide.x;
        win.orbCy = p.y;
        win.orbPx = win.slotOrb;
        if (!win.placed)
            Qt.callLater(() => win.placed = true);
    }

    signal finished
    signal historyRequested

    // Close the window (finishing, skipping or closing it by hand all end up here)
    function dismiss(): void {
        if (win.done)
            return;
        win.done = true;
        win.finished();
        win.destroy();
    }

    title: Tr.tr("Welcome to Sylenara")
    color: Colours.tPalette.m3surface
    surfaceFormat.opaque: false
    // A small window of fixed size: Hyprland floats those (and centres them) instead of tiling them
    readonly property int windowWidth: 1080
    readonly property int windowHeight: 800
    implicitWidth: windowWidth
    implicitHeight: windowHeight
    minimumSize.width: windowWidth
    minimumSize.height: windowHeight
    maximumSize.width: windowWidth
    maximumSize.height: windowHeight

    contentItem.Config.screen: screen.name
    contentItem.Tokens.screen: screen.name

    onVisibleChanged: {
        if (!visible)
            win.dismiss();
    }

    // Layout settles a moment after a page loads or the window is resized: place the orb then
    onWidthChanged: settle.restart()
    onHeightChanged: settle.restart()

    Timer {
        id: settle

        interval: 60
        onTriggered: win.syncOrb()
    }

    // The content pane and the close button's tab, as in the Settings window
    WindowFrame {
        onCloseRequested: win.dismiss()
    }

    Item {
        anchors.fill: parent
        focus: true

        Keys.onLeftPressed: win.go(win.step - 1)
        Keys.onRightPressed: win.go(win.step + 1)
        Keys.onEscapePressed: win.dismiss()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.extraLarge
        spacing: Tokens.spacing.large

        // ---- Pages ----------------------------------------------------------------------
        Loader {
            id: pages

            Layout.fillWidth: true
            Layout.fillHeight: true
            sourceComponent: [coverPage, lookPage, insidePage, appsPage, shortcutsPage, donePage][win.step]

            transform: Translate {
                id: slide
            }

            onLoaded: enter.restart()

            ParallelAnimation {
                id: enter

                NumberAnimation {
                    target: pages.item
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Tokens.anim.durations.normal
                    easing.type: Easing.OutCubic
                }

                NumberAnimation {
                    target: slide
                    property: "x"
                    from: win.direction * 56
                    to: 0
                    duration: Tokens.anim.durations.large
                    easing.type: Easing.OutCubic
                }
            }
        }

        // ---- Footer ---------------------------------------------------------------------
        Item {
            Layout.fillWidth: true
            implicitHeight: buttons.implicitHeight

            // Step dots, centred whatever the buttons on the sides are; each one jumps to its step
            Row {
                anchors.centerIn: parent
                spacing: Tokens.spacing.small

                Repeater {
                    model: win.stepCount

                    Item {
                        id: dot

                        required property int index

                        anchors.verticalCenter: parent.verticalCenter
                        width: pill.width + Tokens.padding.small
                        height: Tokens.padding.large * 1.5

                        Rectangle {
                            id: pill

                            anchors.centerIn: parent
                            width: dot.index === win.step ? Tokens.padding.large * 1.5 : Tokens.padding.small
                            height: Tokens.padding.small
                            radius: height / 2
                            color: dot.index === win.step ? Colours.palette.m3primary : dotArea.containsMouse ? Colours.palette.m3outline : Colours.palette.m3outlineVariant

                            Behavior on width {
                                Anim {
                                    type: Anim.FastSpatial
                                }
                            }

                            Behavior on color {
                                CAnim {}
                            }
                        }

                        MouseArea {
                            id: dotArea

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.go(dot.index)
                        }
                    }
                }
            }

            RowLayout {
                id: buttons

                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Tokens.spacing.medium

                TextButton {
                    visible: win.step < win.stepCount - 1
                    text: Tr.tr("Skip")
                    type: TextButton.Text
                    isRound: true
                    horizontalPadding: Tokens.padding.large
                    verticalPadding: Tokens.padding.small
                    onClicked: win.dismiss()
                }

                Item {
                    Layout.fillWidth: true
                }

                TextButton {
                    visible: win.step > 0
                    text: Tr.tr("Back")
                    type: TextButton.Tonal
                    isRound: true
                    horizontalPadding: Tokens.padding.extraLarge
                    verticalPadding: Tokens.padding.medium
                    onClicked: win.go(win.step - 1)
                }

                TextButton {
                    text: win.step === 0 ? Tr.tr("Get started") : win.step < win.stepCount - 1 ? Tr.tr("Next") : Tr.tr("Finish")
                    isRound: true
                    horizontalPadding: Tokens.padding.extraLarge
                    verticalPadding: Tokens.padding.medium
                    onClicked: win.step < win.stepCount - 1 ? win.go(win.step + 1) : win.dismiss()
                }
            }
        }
    }

    // A burst of sparks from the orb, when the last step opens
    Item {
        id: burst

        x: win.orbCx
        y: win.orbCy
        z: 1
        property real progress: 0

        function fire(): void {
            burstAnim.restart();
        }

        Repeater {
            model: 14

            Rectangle {
                id: spark

                required property int index
                readonly property real angle: index / 14 * Math.PI * 2 + (index % 2) * 0.2
                readonly property real reach: (index % 3 === 0 ? 150 : index % 3 === 1 ? 120 : 95) * burst.progress

                width: index % 3 === 0 ? 10 : 7
                height: width
                radius: width / 2
                x: Math.cos(angle) * reach - width / 2
                y: Math.sin(angle) * reach - height / 2
                scale: 1 - burst.progress * 0.6
                opacity: burst.progress > 0 && burst.progress < 1 ? 1 - burst.progress : 0
                color: index % 3 === 0 ? Colours.palette.m3primary : index % 3 === 1 ? Colours.palette.m3tertiary : Colours.palette.m3secondary
            }
        }

        NumberAnimation {
            id: burstAnim

            target: burst
            property: "progress"
            from: 0
            to: 1
            duration: 1100
            easing.type: Easing.OutCubic
        }
    }

    // The orb (above the pages)
    SylenaraOrb {
        id: orb

        z: 2
        x: win.orbCx - width / 2
        y: win.orbCy - height / 2
        orbSize: Math.round(win.orbPx)
        welcomed: win.step === win.stepCount - 1

        Behavior on x {
            enabled: win.placed

            Anim {
                type: Anim.DefaultSpatial
            }
        }

        Behavior on y {
            enabled: win.placed

            Anim {
                type: Anim.DefaultSpatial
            }
        }

        Behavior on orbSize {
            enabled: win.placed

            Anim {
                type: Anim.DefaultSpatial
            }
        }
    }

    // ---- Pieces ---------------------------------------------------------------------------

    // Header of the steps in the middle: a slot for the small orb, then title and subtitle
    component PageHeader: RowLayout {
        id: header

        property string title
        property string subtitle

        Layout.fillWidth: true
        spacing: Tokens.spacing.medium

        Item {
            id: headerSlot

            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 56
            implicitHeight: 56

            Component.onCompleted: win.registerSlot(headerSlot, 36)
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall / 2

            StyledText {
                text: header.title
                font: Tokens.font.headline.medium
            }

            StyledText {
                Layout.fillWidth: true
                text: header.subtitle
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.medium
                wrapMode: Text.WordWrap
            }
        }
    }

    // A small heading over a group of controls
    component SectionLabel: StyledText {
        Layout.fillWidth: true
        color: Colours.palette.m3primary
        font: Tokens.font.label.large
    }

    // A Material filter chip: an icon (a tick once chosen) and a word
    component Chip: StyledRect {
        id: chip

        property string icon
        property string text
        property bool selected

        signal clicked

        implicitWidth: chipRow.implicitWidth + Tokens.padding.medium * 2
        implicitHeight: 34
        radius: chip.selected ? Tokens.rounding.large : Tokens.rounding.small
        color: chip.selected ? Colours.palette.m3secondaryContainer : "transparent"
        border.width: chip.selected ? 0 : 1
        border.color: Colours.palette.m3outlineVariant

        Behavior on radius {
            Anim {
                type: Anim.FastSpatial
            }
        }

        StateLayer {
            radius: chip.radius
            color: chip.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
            onClicked: chip.clicked()
        }

        Row {
            id: chipRow

            anchors.centerIn: parent
            spacing: Tokens.spacing.small

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.selected ? "check" : chip.icon
                color: chip.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                fontStyle: Tokens.font.icon.small
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.text
                color: chip.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                font: Tokens.font.label.large
            }
        }
    }

    // A key of the keyboard, drawn with some depth; lit when its card is hovered
    component KeyCap: Item {
        id: cap

        property string text
        property bool lit

        implicitWidth: Math.max(capLabel.implicitWidth + Tokens.padding.medium * 2, 34)
        implicitHeight: capLabel.implicitHeight + Tokens.padding.small * 2 + 3

        // The side of the key
        StyledRect {
            anchors.fill: parent
            radius: Tokens.rounding.small
            color: cap.lit ? Qt.darker(Colours.palette.m3primary, 1.4) : Colours.palette.m3outlineVariant

            Behavior on color {
                CAnim {}
            }
        }

        // Its top, which sinks a little when lit
        StyledRect {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: cap.lit ? 2 : 0
            height: parent.height - 3
            radius: Tokens.rounding.small
            color: cap.lit ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHighest

            Behavior on color {
                CAnim {}
            }

            Behavior on anchors.topMargin {
                Anim {
                    type: Anim.FastSpatial
                }
            }

            StyledText {
                id: capLabel

                anchors.centerIn: parent
                text: cap.text
                color: cap.lit ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                font: Tokens.font.label.large

                Behavior on color {
                    CAnim {}
                }
            }
        }
    }

    // A big button with an icon in a shape, a title and a line under it
    component BigLink: StyledRect {
        id: link

        property string icon
        property string title
        property string text
        property int shape: MaterialShape.Cookie6Sided
        // The accent of the icon; its shape is a soft tint of it
        property color tone: Colours.palette.m3primary

        signal clicked

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: linkCol.implicitHeight + Tokens.padding.large * 2
        radius: Tokens.rounding.extraLarge
        color: Colours.layer(Colours.palette.m3surfaceContainerHigh, 2)

        StateLayer {
            id: linkState

            radius: link.radius
            onClicked: link.clicked()
        }

        ColumnLayout {
            id: linkCol

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.small

            Item {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 64
                implicitHeight: 64

                MaterialShape {
                    anchors.centerIn: parent
                    implicitSize: 64
                    shape: linkState.containsMouse ? MaterialShape.SoftBurst : link.shape
                    color: Qt.alpha(link.tone, linkState.containsMouse ? 0.3 : 0.18)
                    rotation: linkState.containsMouse ? 30 : 0
                    animationEasing: Tokens.anim.expressiveDefaultSpatial
                    animationDuration: Tokens.anim.durations.expressiveDefaultSpatial

                    Behavior on rotation {
                        Anim {
                            type: Anim.DefaultSpatial
                        }
                    }
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    text: link.icon
                    color: link.tone
                    fontStyle: Tokens.font.icon.large
                    fill: 1
                }
            }

            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: link.title
                font: Tokens.font.title.medium
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: link.text
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }
        }
    }

    // ── 1 · Cover ────────────────────────────────────────────────────────────────────────
    Component {
        id: coverPage

        ClipRect {
            id: cover

            radius: Tokens.rounding.extraLarge
            color: Colours.tPalette.m3surfaceContainer

            // Your wallpaper, blurred: the first thing the window shows is your desktop, not a grey pane
            readonly property string wall: {
                void Activities.styleRevision;
                const w = Activities.resolveStyle(win.targetId).wallpaper || Wallpapers.fallback;
                return /\.(mp4|webm|mkv|mov|avi)$/i.test(w) ? Wallpapers.fallback : w;
            }

            Image {
                id: coverWall

                anchors.fill: parent
                source: cover.wall ? `file://${cover.wall}` : ""
                sourceSize.width: 480
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }

            MultiEffect {
                anchors.fill: parent
                source: coverWall
                blurEnabled: true
                blur: 1
                blurMax: 48
                saturation: 0.15
                opacity: coverWall.status === Image.Ready ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            // Fades into the pane below, where the text goes
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop {
                        position: 0
                        color: Qt.alpha(Colours.palette.m3surfaceContainerLow, 0.15)
                    }
                    GradientStop {
                        position: 0.45
                        color: Qt.alpha(Colours.palette.m3surfaceContainerLow, 0.45)
                    }
                    GradientStop {
                        position: 1
                        color: Qt.alpha(Colours.palette.m3surfaceContainerLow, 0.96)
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.extraExtraLarge
                spacing: Tokens.spacing.large

                Item {
                    Layout.fillHeight: true
                }

                // Where the orb sits in this step (it is the window's orb, see above)
                Item {
                    id: heroSlot

                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 150 * 1.55
                    implicitHeight: 150 * 1.55

                    Component.onCompleted: win.registerSlot(heroSlot, 150)
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Sylenara"
                    font: Tokens.font.headline.large
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: 580
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: Tr.tr("A Material You desktop shell for Hyprland, made to be yours: every look, shortcut and widget can be changed, and what you do not need can be left out.")
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.large
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: Tokens.spacing.small
                    spacing: Tokens.spacing.medium

                    StyledText {
                        Layout.alignment: Qt.AlignVCenter
                        // TRANSLATORS: %1 = the author's name on GitHub
                        text: Tr.tr("Made by %1").arg("iMacnucintosh")
                        font: Tokens.font.title.small
                    }

                    IconTextButton {
                        Layout.alignment: Qt.AlignVCenter
                        isRound: true
                        type: IconTextButton.Tonal
                        horizontalPadding: Tokens.padding.large
                        verticalPadding: Tokens.padding.small
                        icon: "open_in_new"
                        text: "GitHub"
                        onClicked: Quickshell.execDetached(["xdg-open", "https://github.com/iMacnucintosh/sylenara-shell"])
                    }
                }

                Item {
                    Layout.preferredHeight: Tokens.spacing.large
                }
            }
        }
    }

    // ── 2 · Make it yours (live: it changes Home, and the desktop behind the window) ─────
    Component {
        id: lookPage

        ColumnLayout {
            id: look

            spacing: Tokens.spacing.large

            readonly property var style: {
                void Activities.styleRevision;
                return Activities.resolveStyle(win.targetId);
            }
            readonly property var effect: {
                void Activities.styleRevision;
                return Activities.desktopEffectFor(win.targetId);
            }

            // The wallpaper in use first, then others from your folder (images only: a video has no thumbnail here)
            readonly property var walls: {
                const current = look.style.wallpaper || "";
                const others = Wallpapers.list.filter(w => w.isImage && w.path !== current).map(w => w.path);
                return (current ? [current] : []).concat(others).slice(0, 5);
            }

            PageHeader {
                title: Tr.tr("Make it yours")
                subtitle: Tr.tr("Try a few things: they change your desktop right now. Every activity takes this look unless it has its own.")
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Tokens.spacing.large

                // The desktop in miniature, as in Settings → Activities
                ColumnLayout {
                    Layout.preferredWidth: 1
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: Tokens.spacing.small

                    ActivityPreview {
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        activityId: win.targetId
                        wallpaper: look.style.wallpaper || ""
                        effect: look.effect
                        transparent: look.style.transparency > 0
                    }

                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: look.effect.auto ? (Weather.cc ? Tr.tr("Follows the weather where you are; now: %1").arg(Weather.description) : Tr.tr("Follows the weather where you are")) : Tr.tr("Wallpaper, colours and desktop effect of Home")
                        color: Colours.palette.m3outline
                        font: Tokens.font.body.small
                        wrapMode: Text.WordWrap
                    }
                }

                // The controls
                ColumnLayout {
                    Layout.preferredWidth: 1
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: Tokens.spacing.medium

                    SectionLabel {
                        text: Tr.tr("Wallpaper")
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        Repeater {
                            model: look.walls

                            ClipRect {
                                id: thumb

                                required property string modelData
                                readonly property bool chosen: modelData === (look.style.wallpaper || "")

                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: width * 0.62
                                radius: chosen ? Tokens.rounding.large : Tokens.rounding.medium
                                color: Colours.tPalette.m3surfaceContainer

                                Behavior on radius {
                                    Anim {
                                        type: Anim.FastSpatial
                                    }
                                }

                                Visual {
                                    anchors.fill: parent
                                    source: thumb.modelData
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: thumb.radius
                                    color: "transparent"
                                    border.width: thumb.chosen ? 3 : 0
                                    border.color: Colours.palette.m3primary
                                }

                                StateLayer {
                                    radius: thumb.radius
                                    color: Colours.palette.m3onSurface
                                    onClicked: Activities.setActivityWallpaper(win.targetId, thumb.modelData)
                                }
                            }
                        }

                        IconButton {
                            Layout.alignment: Qt.AlignVCenter
                            icon: "shuffle"
                            tooltip: Tr.tr("Random wallpaper")
                            type: IconButton.Tonal
                            onClicked: {
                                const path = Wallpapers.randomPath();
                                if (path)
                                    Activities.setActivityWallpaper(win.targetId, path);
                            }
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: look.walls.length <= 1
                        text: Tr.tr("Put images in your wallpapers folder to see them here.")
                        color: Colours.palette.m3outline
                        font: Tokens.font.body.small
                        wrapMode: Text.WordWrap
                    }

                    SectionLabel {
                        Layout.topMargin: Tokens.spacing.small
                        text: Tr.tr("Desktop effect")
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        Repeater {
                            model: [
                                {
                                    value: "none",
                                    icon: "block",
                                    text: Tr.trCtx("None", "desktop effect")
                                },
                                {
                                    value: "auto",
                                    icon: "partly_cloudy_day",
                                    text: Tr.trCtx("Automatic", "desktop effect")
                                },
                                {
                                    value: "rain",
                                    icon: "rainy",
                                    text: Tr.trCtx("Rain", "desktop effect")
                                },
                                {
                                    value: "storm",
                                    icon: "thunderstorm",
                                    text: Tr.trCtx("Storm", "desktop effect")
                                },
                                {
                                    value: "snow",
                                    icon: "weather_snowy",
                                    text: Tr.trCtx("Snow", "desktop effect")
                                },
                                {
                                    value: "fog",
                                    icon: "foggy",
                                    text: Tr.trCtx("Fog", "desktop effect")
                                },
                                {
                                    value: "sun",
                                    icon: "sunny",
                                    text: Tr.trCtx("Sunny", "desktop effect")
                                }
                            ]

                            Chip {
                                required property var modelData

                                icon: modelData.icon
                                text: modelData.text
                                selected: look.effect.chosen === modelData.value
                                onClicked: Activities.setDesktopEffect(win.targetId, modelData.value)
                            }
                        }
                    }

                    SectionLabel {
                        Layout.topMargin: Tokens.spacing.small
                        text: Tr.tr("Theme")
                    }

                    Row {
                        spacing: Tokens.spacing.small

                        Chip {
                            icon: "light_mode"
                            text: Tr.tr("Light")
                            selected: look.style.mode === "light"
                            onClicked: Activities.setActivityMode(win.targetId, "light")
                        }

                        Chip {
                            icon: "dark_mode"
                            text: Tr.tr("Dark")
                            selected: look.style.mode !== "light"
                            onClicked: Activities.setActivityMode(win.targetId, "dark")
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: Activities.forceDark
                        text: Tr.tr("Paused: dark mode is on in the quick toggles")
                        color: Colours.palette.m3outline
                        font: Tokens.font.body.small
                        wrapMode: Text.WordWrap
                    }

                    Item {
                        Layout.fillHeight: true
                    }

                    IconTextButton {
                        Layout.alignment: Qt.AlignRight
                        isRound: true
                        type: IconTextButton.Text
                        horizontalPadding: Tokens.padding.large
                        verticalPadding: Tokens.padding.small
                        icon: "palette"
                        text: Tr.tr("More in Settings")
                        onClicked: WindowFactory.openPage("activities")
                    }
                }
            }
        }
    }

    // ── 3 · What is inside ───────────────────────────────────────────────────────────────
    Component {
        id: insidePage

        ColumnLayout {
            spacing: Tokens.spacing.large

            PageHeader {
                title: Tr.tr("What is inside")
                subtitle: Tr.tr("A quick look. You can change all of it in Settings.")
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 4
                rowSpacing: Tokens.spacing.medium
                columnSpacing: Tokens.spacing.medium

                Repeater {
                    model: [
                        {
                            icon: "grid_view",
                            shape: MaterialShape.Cookie6Sided,
                            title: Tr.tr("Activities"),
                            text: Tr.tr("A look for each part of your day: wallpaper, colours and the apps pinned to its desktops.")
                        },
                        {
                            icon: "space_dashboard",
                            shape: MaterialShape.Gem,
                            title: Tr.tr("Dashboard"),
                            text: Tr.tr("Weather, music, performance and your widgets at a glance.")
                        },
                        {
                            icon: "calculate",
                            shape: MaterialShape.Flower,
                            title: Tr.tr("Launcher"),
                            text: Tr.tr("Apps, sums and commands, all from the same search.")
                        },
                        {
                            icon: "content_paste",
                            shape: MaterialShape.Clover4Leaf,
                            title: Tr.tr("Clipboard"),
                            text: Tr.tr("Everything you copied, with favourites and a preview before you paste.")
                        },
                        {
                            icon: "screenshot_region",
                            shape: MaterialShape.Pentagon,
                            title: Tr.tr("Screenshots"),
                            text: Tr.tr("Capture a region, blur what should not be seen and copy or save it.")
                        },
                        {
                            icon: "extension",
                            shape: MaterialShape.Puffy,
                            title: Tr.tr("Extensions"),
                            text: Tr.tr("Add only what you need: widgets, VPN, games and more. Or build your own.")
                        },
                        {
                            icon: "lock",
                            shape: MaterialShape.Sunny,
                            title: Tr.tr("Lock and login"),
                            text: Tr.tr("A lock screen and a login screen that match the shell.")
                        },
                        {
                            icon: "system_update_alt",
                            shape: MaterialShape.Cookie9Sided,
                            title: Tr.tr("Updates"),
                            text: Tr.tr("System, apps and Sylenara itself, updated from one place.")
                        }
                    ]

                    StyledRect {
                        id: feature

                        required property var modelData
                        required property int index
                        readonly property bool hot: featureHover.hovered
                        // Three accents that take turns: the icon in the accent, on a soft tint of it
                        readonly property color tone: [Colours.palette.m3primary, Colours.palette.m3secondary, Colours.palette.m3tertiary][index % 3]

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 1
                        radius: Tokens.rounding.extraLarge
                        color: feature.hot ? Colours.layer(Colours.palette.m3surfaceContainerHighest, 2) : Colours.layer(Colours.palette.m3surfaceContainerHigh, 2)

                        Behavior on color {
                            CAnim {}
                        }

                        HoverHandler {
                            id: featureHover
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.large
                            spacing: Tokens.spacing.small

                            Item {
                                Layout.fillHeight: true
                            }

                            Item {
                                Layout.alignment: Qt.AlignHCenter
                                implicitWidth: 64
                                implicitHeight: 64

                                MaterialShape {
                                    anchors.centerIn: parent
                                    implicitSize: 64
                                    shape: feature.hot ? MaterialShape.SoftBurst : feature.modelData.shape
                                    color: Qt.alpha(feature.tone, feature.hot ? 0.3 : 0.18)
                                    rotation: feature.hot ? 45 : 0
                                    scale: feature.hot ? 1.06 : 1
                                    animationEasing: Tokens.anim.expressiveDefaultSpatial
                                    animationDuration: Tokens.anim.durations.expressiveDefaultSpatial

                                    Behavior on rotation {
                                        Anim {
                                            type: Anim.DefaultSpatial
                                        }
                                    }

                                    Behavior on scale {
                                        Anim {
                                            type: Anim.FastSpatial
                                        }
                                    }
                                }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    text: feature.modelData.icon
                                    color: feature.tone
                                    fontStyle: Tokens.font.icon.large
                                    fill: 1
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                Layout.topMargin: Tokens.spacing.small
                                horizontalAlignment: Text.AlignHCenter
                                text: feature.modelData.title
                                font: Tokens.font.title.small
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: feature.modelData.text
                                color: Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.label.small
                                wrapMode: Text.WordWrap
                                elide: Text.ElideRight
                                maximumLineCount: 4
                            }

                            Item {
                                Layout.fillHeight: true
                            }
                        }
                    }
                }
            }
        }
    }

    // ── 4 · Apps that come with Sylenara (informative: the base package installs them) ────
    Component {
        id: appsPage

        ColumnLayout {
            spacing: Tokens.spacing.large

            Component.onCompleted: Companions.check()

            PageHeader {
                title: Tr.tr("Apps made for Sylenara")
                subtitle: Tr.tr("They come with Sylenara and follow its theme.")
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 2
                rowSpacing: Tokens.spacing.medium
                columnSpacing: Tokens.spacing.medium

                Repeater {
                    model: ["seeker", "things", "veo", "kitty"]

                    StyledRect {
                        id: appCard

                        required property string modelData
                        readonly property var app: Companions.find(modelData)
                        readonly property bool installed: Companions.isInstalled(modelData)

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 1
                        radius: Tokens.rounding.extraLarge
                        color: Colours.layer(Colours.palette.m3surfaceContainerHigh, 2)

                        StateLayer {
                            radius: appCard.radius
                            disabled: !appCard.installed
                            onClicked: Companions.launch(appCard.modelData)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.extraLarge
                            spacing: Tokens.spacing.large

                            // Its own icon once installed; a symbol until then
                            Item {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: 80
                                implicitHeight: 80

                                AppIcon {
                                    anchors.centerIn: parent
                                    visible: appCard.installed
                                    appClass: appCard.modelData
                                    size: 80
                                }

                                MaterialShape {
                                    anchors.centerIn: parent
                                    visible: !appCard.installed
                                    implicitSize: 72
                                    shape: MaterialShape.Cookie6Sided
                                    color: Qt.alpha(Colours.palette.m3secondary, 0.18)
                                }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    visible: !appCard.installed
                                    text: appCard.app.icon
                                    color: Colours.palette.m3secondary
                                    fontStyle: Tokens.font.icon.extraLarge
                                    fill: 1
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: Tokens.spacing.extraSmall

                                StyledText {
                                    Layout.fillWidth: true
                                    text: appCard.app.name
                                    font: Tokens.font.title.large
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: appCard.app.description
                                    color: Colours.palette.m3onSurfaceVariant
                                    font: Tokens.font.body.small
                                    wrapMode: Text.WordWrap
                                }

                                TextButton {
                                    visible: appCard.installed
                                    Layout.topMargin: Tokens.spacing.small
                                    type: TextButton.Tonal
                                    isRound: true
                                    horizontalPadding: Tokens.padding.large
                                    verticalPadding: Tokens.padding.small
                                    text: Tr.tr("Open")
                                    onClicked: Companions.launch(appCard.modelData)
                                }

                                StyledText {
                                    visible: Companions.checked && !appCard.installed
                                    Layout.topMargin: Tokens.spacing.small
                                    text: Tr.tr("Not installed")
                                    color: Colours.palette.m3outline
                                    font: Tokens.font.label.medium
                                }
                            }
                        }
                    }
                }
            }

            // kitty comes with Sylenara, but nobody is tied to it
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    text: "swap_horiz"
                    color: Colours.palette.m3onSurfaceVariant
                    fontStyle: Tokens.font.icon.large
                }

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("kitty comes preinstalled, but you can use any terminal you like.")
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.medium
                    wrapMode: Text.WordWrap
                }

                TextButton {
                    Layout.alignment: Qt.AlignVCenter
                    type: TextButton.Tonal
                    isRound: true
                    horizontalPadding: Tokens.padding.large
                    verticalPadding: Tokens.padding.small
                    text: Tr.tr("Choose terminal")
                    onClicked: WindowFactory.openPage("apps")
                }
            }
        }
    }

    // ── 5 · The shortcuts ───────────────────────────────────────────────────────────────────
    // What is bound right now (it follows Settings: edit a shortcut there and it changes here)
    Component {
        id: shortcutsPage

        ColumnLayout {
            id: sc

            spacing: Tokens.spacing.large

            property bool showAll: false

            // Keycap names for what Hyprland calls the keys
            readonly property var keyNames: ({
                    super: "Super",
                    ctrl: "Ctrl",
                    alt: "Alt",
                    shift: "Shift",
                    left: "←",
                    right: "→",
                    up: "↑",
                    down: "↓",
                    grave: "`",
                    comma: ",",
                    space: Tr.tr("Space"),
                    equal: "=",
                    minus: "−",
                    backspace: "⌫",
                    delete: "Del",
                    print: Tr.tr("PrtSc"),
                    tab: "Tab",
                    xf86audioraisevolume: Tr.tr("Vol +"),
                    xf86audiolowervolume: Tr.tr("Vol −"),
                    xf86audiomute: Tr.tr("Mute"),
                    xf86audiomicmute: Tr.tr("Mic mute"),
                    xf86monbrightnessup: Tr.tr("Brightness +"),
                    xf86monbrightnessdown: Tr.tr("Brightness −"),
                    xf86audioplay: Tr.tr("Play"),
                    xf86audiopause: Tr.tr("Pause"),
                    xf86audionext: Tr.tr("Next"),
                    xf86audioprev: Tr.tr("Previous"),
                    xf86audiostop: Tr.tr("Stop"),
                    sys_req: "SysRq",
                    "mouse:272": Tr.tr("Left click"),
                    "mouse:273": Tr.tr("Right click"),
                    mouse_down: Tr.tr("Wheel ↓"),
                    mouse_up: Tr.tr("Wheel ↑")
                })

            function keys(bind: string): var {
                if (!bind)
                    return [];
                return bind.split("+").map(k => k.trim()).filter(k => k).map(k => sc.keyNames[k.toLowerCase()] ?? k);
            }

            // The six to learn first
            readonly property var essentials: {
                Keybinds.overrides; // follow the edits
                return [
                    {
                        icon: "search",
                        label: Tr.tr("Open the launcher"),
                        keys: sc.keys(Keybinds.bindFor("launcher"))
                    },
                    {
                        icon: "terminal",
                        label: Tr.tr("Open a terminal"),
                        keys: sc.keys(Keybinds.bindFor("openTerminal"))
                    },
                    {
                        icon: "folder_open",
                        label: Tr.tr("Open your files"),
                        keys: sc.keys(Keybinds.bindFor("openFiles"))
                    },
                    {
                        icon: "looks_one",
                        label: Tr.tr("Go to a workspace"),
                        keys: sc.keys(Keybinds.bindFor("workspace1")).map((k, i, a) => i === a.length - 1 ? "1…0" : k)
                    },
                    {
                        icon: "view_cozy",
                        label: Tr.tr("See your activities"),
                        keys: sc.keys(Keybinds.bindFor("activityOverview"))
                    },
                    {
                        icon: "screenshot_region",
                        label: Tr.tr("Take a screenshot"),
                        keys: sc.keys(Keybinds.bindFor("screenshot"))
                    }
                ];
            }

            // Every shortcut. Numbered families collapse into one row ("Super + 1…0")
            readonly property var rows: {
                Keybinds.overrides; // follow the edits
                const out = [];
                const families = [
                    {
                        prefix: "workspace",
                        label: Tr.tr("Go to workspace 1–10")
                    },
                    {
                        prefix: "moveToWorkspace",
                        label: Tr.tr("Move window to workspace 1–10")
                    },
                    {
                        prefix: "activityGo",
                        label: Tr.tr("Go to activity 1–4")
                    }
                ];
                const isNumbered = id => families.some(f => id.startsWith(f.prefix) && /^\d+$/.test(id.slice(f.prefix.length)));
                for (const cat of ["windows", "workspaces", "activities", "apps", "shell", "notifications", "media", "system", "capture"]) {
                    const acts = Keybinds.catalog.filter(a => a.category === cat);
                    if (!acts.length)
                        continue;
                    out.push({
                        header: Keybinds.categoryLabels[cat]()
                    });
                    for (const f of families) {
                        const first = acts.find(a => a.id === f.prefix + "1");
                        if (first)
                            out.push({
                                label: f.label,
                                keys: sc.keys(Keybinds.bindFor(first.id)).map((k, i, a) => i === a.length - 1 ? k + "…" : k)
                            });
                    }
                    for (const a of acts) {
                        // Unbound by default (dark mode): nothing to show
                        if (isNumbered(a.id) || !Keybinds.bindFor(a.id))
                            continue;
                        out.push({
                            label: a.label(),
                            keys: sc.keys(Keybinds.bindFor(a.id))
                        });
                    }
                    out[out.length - 1].last = true;
                }
                return out;
            }

            PageHeader {
                title: sc.showAll ? Tr.tr("Your shortcuts") : Tr.tr("Six shortcuts to start")
                subtitle: Tr.tr("These are the ones in use now. Change any of them in Settings and they update here.")
            }

            // The essentials, as big cards
            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !sc.showAll
                columns: 3
                rowSpacing: Tokens.spacing.medium
                columnSpacing: Tokens.spacing.medium

                Repeater {
                    model: sc.essentials

                    StyledRect {
                        id: essential

                        required property var modelData
                        readonly property bool hot: essentialHover.hovered

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 1
                        radius: Tokens.rounding.extraLarge
                        color: essential.hot ? Colours.layer(Colours.palette.m3surfaceContainerHighest, 2) : Colours.layer(Colours.palette.m3surfaceContainerHigh, 2)

                        Behavior on color {
                            CAnim {}
                        }

                        HoverHandler {
                            id: essentialHover
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.large
                            spacing: Tokens.spacing.medium

                            // The icon in a shape that morphs and turns when the card is hovered, as in the step before
                            Item {
                                implicitWidth: 52
                                implicitHeight: 52

                                MaterialShape {
                                    anchors.centerIn: parent
                                    implicitSize: 52
                                    shape: essential.hot ? MaterialShape.SoftBurst : MaterialShape.Circle
                                    color: Qt.alpha(Colours.palette.m3primary, essential.hot ? 0.3 : 0.18)
                                    rotation: essential.hot ? 45 : 0
                                    scale: essential.hot ? 1.08 : 1
                                    animationEasing: Tokens.anim.expressiveDefaultSpatial
                                    animationDuration: Tokens.anim.durations.expressiveDefaultSpatial

                                    Behavior on color {
                                        CAnim {}
                                    }

                                    Behavior on rotation {
                                        Anim {
                                            type: Anim.DefaultSpatial
                                        }
                                    }

                                    Behavior on scale {
                                        Anim {
                                            type: Anim.FastSpatial
                                        }
                                    }
                                }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    text: essential.modelData.icon
                                    color: Colours.palette.m3primary
                                    fontStyle: Tokens.font.icon.medium
                                    fill: 1

                                    Behavior on color {
                                        CAnim {}
                                    }
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: essential.modelData.label
                                font: Tokens.font.title.medium
                                wrapMode: Text.WordWrap
                            }

                            Item {
                                Layout.fillHeight: true
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                StyledText {
                                    visible: essential.modelData.keys.length === 0
                                    text: Tr.tr("None")
                                    color: Colours.palette.m3outline
                                    font: Tokens.font.label.large
                                }

                                Repeater {
                                    model: essential.modelData.keys

                                    KeyCap {
                                        required property string modelData

                                        text: modelData
                                        lit: essential.hot
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Every shortcut
            StyledRect {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: sc.showAll
                radius: Tokens.rounding.extraLarge
                color: Colours.layer(Colours.palette.m3surfaceContainerHigh, 2)
                clip: true

                VerticalFadeFlickable {
                    id: allList

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.large
                    contentHeight: allCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: allCol

                        width: allList.width

                        Repeater {
                            model: sc.showAll ? sc.rows : []

                            Item {
                                id: row

                                required property var modelData

                                width: allCol.width
                                implicitHeight: row.modelData.header ? 44 : 38

                                StyledText {
                                    visible: !!row.modelData.header
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: Tokens.padding.small
                                    anchors.leftMargin: Tokens.padding.small
                                    text: row.modelData.header ?? ""
                                    color: Colours.palette.m3primary
                                    font: Tokens.font.label.large
                                }

                                // Divider under every shortcut (not under a header, nor the last row of a group)
                                Rectangle {
                                    visible: !row.modelData.header && !row.modelData.last
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.leftMargin: Tokens.padding.small
                                    anchors.rightMargin: Tokens.padding.small
                                    height: 1
                                    color: Colours.palette.m3outlineVariant
                                    opacity: 0.5
                                }

                                StyledText {
                                    visible: !row.modelData.header
                                    anchors.left: parent.left
                                    anchors.leftMargin: Tokens.padding.small
                                    anchors.right: caps.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: row.modelData.label ?? ""
                                    elide: Text.ElideRight
                                    font: Tokens.font.body.small
                                }

                                Row {
                                    id: caps

                                    visible: !row.modelData.header
                                    anchors.right: parent.right
                                    anchors.rightMargin: Tokens.padding.small
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4

                                    StyledText {
                                        visible: (row.modelData.keys ?? []).length === 0
                                        text: Tr.tr("None")
                                        color: Colours.palette.m3outline
                                        font: Tokens.font.label.medium
                                    }

                                    Repeater {
                                        model: row.modelData.keys ?? []

                                        StyledRect {
                                            id: cap

                                            required property string modelData

                                            implicitWidth: Math.max(capLabel.implicitWidth + Tokens.padding.medium * 2, 26)
                                            implicitHeight: capLabel.implicitHeight + Tokens.padding.small
                                            radius: Tokens.rounding.small
                                            color: Colours.palette.m3secondaryContainer

                                            StyledText {
                                                id: capLabel

                                                anchors.centerIn: parent
                                                color: Colours.palette.m3onSecondaryContainer
                                                text: cap.modelData
                                                font: Tokens.font.label.medium
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("In Settings you can also export and import them.")
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.WordWrap
                }

                IconTextButton {
                    isRound: true
                    type: IconTextButton.Text
                    horizontalPadding: Tokens.padding.large
                    verticalPadding: Tokens.padding.small
                    icon: sc.showAll ? "grid_view" : "list"
                    text: sc.showAll ? Tr.tr("Show the essentials") : Tr.tr("Show all")
                    onClicked: sc.showAll = !sc.showAll
                }

                TextButton {
                    type: TextButton.Tonal
                    isRound: true
                    horizontalPadding: Tokens.padding.large
                    verticalPadding: Tokens.padding.small
                    text: Tr.tr("Edit in Settings")
                    onClicked: WindowFactory.openPage("keybinds")
                }
            }
        }
    }

    // ── 6 · Ready ─────────────────────────────────────────────────────────────────────────
    Component {
        id: donePage

        ColumnLayout {
            spacing: Tokens.spacing.large

            Item {
                Layout.fillHeight: true
            }

            Item {
                id: doneSlot

                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 120 * 1.55
                implicitHeight: 120 * 1.55

                Component.onCompleted: {
                    win.registerSlot(doneSlot, 120);
                    sparkDelay.restart();
                }

                // Once the orb has flown here
                Timer {
                    id: sparkDelay

                    interval: Tokens.anim.durations.large
                    onTriggered: burst.fire()
                }
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Tr.tr("You are all set")
                font: Tokens.font.headline.large
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: 600
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: Tr.tr("Open Settings whenever you want to change something. To see this guide again, click the orb in Settings → About five times.")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.medium
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.large
                spacing: Tokens.spacing.medium

                BigLink {
                    icon: "tune"
                    title: Tr.tr("Settings")
                    text: Tr.tr("Every option, with search")
                    shape: MaterialShape.Cookie6Sided
                    onClicked: WindowFactory.openPage("activities")
                }

                BigLink {
                    icon: "code"
                    title: Tr.tr("Sylenara Hub")
                    text: Tr.tr("Extensions, and how to build your own")
                    shape: MaterialShape.Clover4Leaf
                    tone: Colours.palette.m3tertiary
                    onClicked: Quickshell.execDetached(["xdg-open", "https://github.com/iMacnucintosh/sylenara-hub"])
                }

                BigLink {
                    icon: "history"
                    title: Tr.tr("Release history")
                    text: Tr.tr("What changed in each version")
                    shape: MaterialShape.Gem
                    tone: Colours.palette.m3secondary
                    onClicked: win.historyRequested()
                }
            }

            Item {
                Layout.fillHeight: true
            }
        }
    }
}
