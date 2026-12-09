pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Sylenara.Blobs
import Sylenara.Config
import Sylenara.I18n
import qs.components
import qs.components.controls
import qs.components.containers
import qs.components.effects
import qs.services

StyledWindow {
    id: win

    readonly property ShellScreen targetScreen: {
        const screens = Screens.screens;
        for (let i = 0; i < screens.length; i++) {
            const s = screens[i];
            if (Clipboard.cursorX >= s.x && Clipboard.cursorX < s.x + s.width && Clipboard.cursorY >= s.y && Clipboard.cursorY < s.y + s.height)
                return s;
        }
        return screens[0] ?? null;
    }

    screen: targetScreen
    name: "clipboard"
    color: "transparent"
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    onTargetScreenChanged: {
        if (targetScreen)
            Qt.callLater(() => search.forceActiveFocus());
    }

    Component.onCompleted: Qt.callLater(() => search.forceActiveFocus())

    // Image preview that unfolds from the thumbnail: the row asks for it (hover, or keyboard selection)
    // and it appears after a short pause so sweeping over the list does not open one per row.
    property Item previewWanted: null
    property bool keyboardNav: false

    function previewRequest(leading: Item): void {
        previewWanted = leading;
        previewDelay.restart();
    }

    function previewRelease(leading: Item): void {
        if (previewWanted !== leading)
            return;
        previewWanted = null;
        previewDelay.stop();
        // A moment to reach the preview from the row: over it, it stays (to look closer, or scroll a text)
        previewGrace.restart();
    }

    Timer {
        id: previewGrace

        interval: 200
        onTriggered: {
            if (!win.previewWanted && !previewHover.hovered)
                preview.close();
        }
    }

    Timer {
        id: previewDelay

        interval: 300
        onTriggered: {
            if (win.previewWanted)
                preview.open(win.previewWanted);
        }
    }

    // Click outside to dismiss
    MouseArea {
        anchors.fill: parent
        onClicked: event => {
            const p = mapToItem(card, event.x, event.y);
            const inCard = p.x >= 0 && p.y >= 0 && p.x <= card.width && p.y <= card.height;
            if (!inCard && !previewHover.hovered)
                Clipboard.close();
        }
    }

    // Card and image preview are drawn as one shape, like the shell's drawers: the preview grows out of
    // the card's edge with smooth concave corners where they meet.
    Item {
        id: blobLayer

        anchors.fill: parent
        opacity: Colours.tPalette.m3surface.a
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            blurMax: 15
            shadowColor: Qt.alpha(Colours.palette.m3shadow, 0.7)
        }

        BlobGroup {
            id: blobs

            color: Qt.alpha(Colours.tPalette.m3surface, 1)
            smoothing: blobLayer.Tokens.rounding.large
        }

        BlobRect {
            group: blobs
            x: card.x
            y: card.y
            width: card.width
            height: card.height
            radius: card.radius
            deformScale: 0.00001
        }

        BlobRect {
            // How much of it hides under the card, so both always merge
            readonly property real tuck: card.radius
            readonly property real w: preview.lerp(0, preview.contW)

            // Closed: parked inside the card, where it adds nothing to the shape
            readonly property bool shown: preview.visible

            group: blobs
            x: !shown ? card.x + card.radius : preview.side < 0 ? card.x - w : card.x + card.width - tuck
            y: shown ? preview.lerp(preview.fromY, preview.imgY - preview.pad) : card.y + card.height / 2
            width: shown ? w + tuck : 1
            height: shown ? Math.max(1, preview.lerp(preview.fromH, preview.contH)) : 1
            radius: Tokens.rounding.large
            deformScale: 0.00001
        }
    }

    Item {
        id: card

        readonly property real localX: Clipboard.cursorX - (win.screen?.x ?? 0)
        readonly property real localY: Clipboard.cursorY - (win.screen?.y ?? 0)
        readonly property real margin: Tokens.padding.large
        readonly property real maxW: Math.min(520, (win.screen?.width ?? 520) - margin * 2)
        readonly property real maxH: Math.min(520, (win.screen?.height ?? 520) - margin * 2)

        x: Math.min(Math.max(margin, localX), (win.screen?.width ?? width) - width - margin)
        y: Math.min(Math.max(margin, localY), (win.screen?.height ?? height) - height - margin)
        width: maxW
        height: Math.min(maxH, col.implicitHeight + Tokens.padding.large * 2)

        readonly property real radius: Tokens.rounding.large

        StyledRect {
            id: panel

            anchors.fill: parent
            radius: parent.radius
            color: "transparent" // the blob layer above draws the surface
            clip: true

            ColumnLayout {
                id: col

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.small

                SearchBar {
                    id: search

                    Layout.fillWidth: true
                    placeholderText: Tr.tr("Search clipboard…")
                    font: Tokens.font.body.small
                    topPadding: Tokens.padding.medium
                    bottomPadding: Tokens.padding.medium
                    // The clipboard's icon stands in for the title
                    searchIcon.text: "content_paste"
                    // As the Settings window's search
                    bg.color: Colours.tPalette.m3surfaceContainerLowest
                    bg.border.color: Colours.palette.m3outlineVariant
                    text: Clipboard.search
                    onTextChanged: {
                        Clipboard.search = text;
                        Clipboard.currentIndex = 0;
                    }
                    onAccepted: Clipboard.activateCurrent()

                    // The search field keeps the focus, so the list's keys live here (a window takes no Keys)
                    Keys.onUpPressed: {
                        win.keyboardNav = true;
                        Clipboard.moveSelection(-1);
                    }
                    Keys.onDownPressed: {
                        win.keyboardNav = true;
                        Clipboard.moveSelection(1);
                    }
                    Keys.onEscapePressed: Clipboard.close()
                    Keys.onTabPressed: Clipboard.nextTab()
                    Keys.onBacktabPressed: Clipboard.nextTab()
                    // Ctrl+D deletes the selected entry; Delete too, when it has nothing left to delete in the text
                    Keys.onPressed: event => {
                        const ctrlD = (event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_D;
                        if (!ctrlD && !(event.key === Qt.Key_Delete && search.cursorPosition >= search.length))
                            return;
                        const item = Clipboard.flatItems[Clipboard.currentIndex];
                        if (item)
                            Clipboard.deleteEntry(item);
                        event.accepted = true;
                    }
                }

                // History and favourites, apart, as a segmented control: a favourite (a password, say) only shows once
                // its segment is chosen
                StyledRect {
                    id: tabs

                    // While searching, how many favourites match, without showing them
                    readonly property int favMatches: Clipboard.search.trim().length ? Clipboard.filteredFavorites.length : 0
                    readonly property ClipTab current: Clipboard.tab === "favorites" ? favouritesTab : historyTab
                    readonly property real inset: Tokens.padding.extraSmall

                    Layout.fillWidth: true
                    implicitHeight: tabRow.implicitHeight + inset * 2
                    radius: Tokens.rounding.full
                    color: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)

                    // The mouse wheel over the tabs switches between them (down: Favourites, up: History), and so
                    // does a click of the wheel
                    WheelHandler {
                        property real pending: 0

                        target: null
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            pending += event.angleDelta.y !== 0 ? event.angleDelta.y : -event.angleDelta.x;
                            if (Math.abs(pending) < 120)
                                return;
                            Clipboard.setTab(pending < 0 ? "favorites" : "history");
                            pending = 0;
                        }
                    }

                    TapHandler {
                        acceptedButtons: Qt.MiddleButton
                        onTapped: Clipboard.nextTab()
                    }

                    // The chosen segment's pill, which slides between them
                    StyledRect {
                        x: tabs.current.x + tabs.inset
                        y: tabs.inset
                        width: tabs.current.width
                        height: tabs.current.height
                        radius: Tokens.rounding.full
                        color: Colours.palette.m3secondaryContainer

                        Behavior on x {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }

                        Behavior on width {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }
                    }

                    // Two equal halves across the whole panel
                    Row {
                        id: tabRow

                        x: tabs.inset
                        y: tabs.inset
                        width: tabs.width - tabs.inset * 2
                        spacing: 0

                        // Chosen, a click opens its menu (clear the history)
                        ClipTab {
                            id: historyTab

                            name: "history"
                            icon: "history"
                            text: Tr.tr("History")
                            hasMenu: true
                            onMenuRequested: historyMenu.expanded = true

                            Menu {
                                id: historyMenu

                                attachTo: historyTab
                                attachSideX: Menu.Left
                                attachSideY: Menu.Bottom
                                thisSideX: Menu.Left
                                thisSideY: Menu.Top
                                marginY: Tokens.padding.small

                                items: [
                                    MenuItem {
                                        icon: "delete_sweep"
                                        text: Tr.tr("Clear history")
                                        onClicked: Clipboard.clearHistory()
                                    }
                                ]
                            }
                        }

                        ClipTab {
                            id: favouritesTab

                            name: "favorites"
                            icon: "star"
                            text: Tr.tr("Favourites")
                            badge: tabs.favMatches
                        }
                    }
                }

                StyledText {
                    visible: Clipboard.flatItems.length === 0
                    Layout.fillWidth: true
                    Layout.topMargin: Tokens.padding.medium
                    Layout.bottomMargin: Tokens.padding.medium
                    horizontalAlignment: Text.AlignHCenter
                    text: Clipboard.search.length ? Tr.tr("No matches") : Clipboard.tab === "favorites" ? Tr.tr("No favourites yet. Mark an entry with the star to keep it here.") : Tr.tr("Clipboard is empty")
                    wrapMode: Text.WordWrap
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.medium
                }

                ListView {
                    id: list

                    visible: Clipboard.flatItems.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(contentHeight, 360)
                    clip: true
                    model: Clipboard.flatItems
                    currentIndex: Clipboard.currentIndex
                    spacing: Tokens.spacing.extraSmall
                    boundsBehavior: Flickable.StopAtBounds

                    // Rows fade out at the edges while there is more to scroll, as in the Settings window
                    layer.enabled: contentHeight > height
                    layer.effect: Mask {
                        maskSource: listMask

                        Rectangle {
                            id: listMask

                            anchors.fill: parent
                            visible: false
                            layer.enabled: true

                            gradient: Gradient {
                                GradientStop {
                                    position: 0
                                    color: Qt.rgba(0, 0, 0, list.atYBeginning ? 1 : 0)
                                }
                                GradientStop {
                                    position: 0.12
                                    color: Qt.rgba(0, 0, 0, 1)
                                }
                                GradientStop {
                                    position: 0.88
                                    color: Qt.rgba(0, 0, 0, 1)
                                }
                                GradientStop {
                                    position: 1
                                    color: Qt.rgba(0, 0, 0, list.atYEnd ? 1 : 0)
                                }
                            }
                        }
                    }

                    onCurrentIndexChanged: {
                        if (currentIndex !== Clipboard.currentIndex)
                            Clipboard.currentIndex = currentIndex;
                        positionViewAtIndex(currentIndex, ListView.Contain);
                    }

                    Connections {
                        target: Clipboard
                        function onCurrentIndexChanged(): void {
                            list.currentIndex = Clipboard.currentIndex;
                        }
                    }

                    delegate: Item {
                        id: row

                        required property var modelData
                        required property int index

                        readonly property bool isFav: modelData.section === "favorite" || Clipboard.isFavorite(modelData)
                        readonly property bool selected: index === Clipboard.currentIndex
                        // Over the whole row, its buttons included: a MouseArea loses the hover to the star, which then
                        // hid itself and let the click through to the row (pasting instead of marking a favourite)
                        readonly property bool hovered: rowHover.hovered
                        readonly property bool wantsPreview: ((leading.isImage && leading.thumbReady) || leading.isLongText) && (hovered || (selected && win.keyboardNav))

                        onWantsPreviewChanged: {
                            if (wantsPreview)
                                win.previewRequest(leading);
                            else
                                win.previewRelease(leading);
                        }
                        onHoveredChanged: {
                            if (hovered)
                                win.keyboardNav = false;
                        }

                        width: list.width
                        height: Tokens.font.body.small.pointSize + Tokens.padding.large * 2 + Tokens.padding.extraSmall

                        HoverHandler {
                            id: rowHover
                        }

                        // Grouped like the Settings window's rows: the list's ends round, the chosen row round all over
                        StyledRect {
                            id: rowBg

                            readonly property real cornerTop: rowLayer.pressed ? Tokens.rounding.medium : row.selected ? Tokens.rounding.extraLargeIncreased : row.index === 0 ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
                            readonly property real cornerBottom: rowLayer.pressed ? Tokens.rounding.medium : row.selected ? Tokens.rounding.extraLargeIncreased : row.index === list.count - 1 ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall

                            anchors.fill: parent
                            color: row.selected ? Colours.palette.m3secondaryContainer : Colours.layer(Colours.palette.m3surfaceContainerHigh, 2)
                            topLeftRadius: cornerTop
                            topRightRadius: cornerTop
                            bottomLeftRadius: cornerBottom
                            bottomRightRadius: cornerBottom

                            Behavior on topLeftRadius {
                                Anim {
                                    type: Anim.DefaultEffects
                                }
                            }

                            Behavior on topRightRadius {
                                Anim {
                                    type: Anim.DefaultEffects
                                }
                            }

                            Behavior on bottomLeftRadius {
                                Anim {
                                    type: Anim.DefaultEffects
                                }
                            }

                            Behavior on bottomRightRadius {
                                Anim {
                                    type: Anim.DefaultEffects
                                }
                            }
                        }

                        StateLayer {
                            id: rowLayer

                            anchors.fill: parent
                            topLeftRadius: rowBg.topLeftRadius
                            topRightRadius: rowBg.topRightRadius
                            bottomLeftRadius: rowBg.bottomLeftRadius
                            bottomRightRadius: rowBg.bottomRightRadius
                            onClicked: {
                                Clipboard.currentIndex = row.index;
                                Clipboard.select(row.modelData);
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Tokens.padding.small + Tokens.padding.extraSmall
                            anchors.rightMargin: Tokens.padding.small
                            spacing: Tokens.spacing.medium

                            Item {
                                id: leading

                                readonly property bool isImage: row.modelData.kind === "image"
                                readonly property var entry: row.modelData
                                // What a text looks like, and whether it is worth a panel: JSON and code always, plain
                                // text when it does not fit its row
                                readonly property string textKind: Clipboard.textKindOf(row.modelData)
                                readonly property bool isLongText: textKind === "json" || textKind === "code" || (textKind.length > 0 && (row.modelData.text || row.modelData.label || row.modelData.preview || "").length > 48)
                                readonly property string thumbPath: Clipboard.thumbPathFor(row.modelData)
                                property bool thumbReady: false

                                Layout.preferredWidth: height
                                Layout.preferredHeight: parent.height - Tokens.padding.small * 1.5
                                Layout.alignment: Qt.AlignVCenter

                                function ensureThumb(): void {
                                    if (!isImage || !thumbPath.length) {
                                        thumbReady = false;
                                        return;
                                    }
                                    if (row.modelData.path) {
                                        thumbReady = true;
                                        return;
                                    }
                                    thumbReady = false;
                                    if (!thumbProc.running)
                                        thumbProc.running = true;
                                }

                                Component.onCompleted: ensureThumb()
                                onThumbPathChanged: ensureThumb()

                                Process {
                                    id: thumbProc

                                    command: ["bash", "-c", `mkdir -p \"$1\" && f=\"$2\"; [ -s \"$f\" ] || cliphist decode \"$3\" > \"$f\"`, "_", Clipboard.thumbsDir, leading.thumbPath, String(row.modelData.id || "")]
                                    onExited: code => {
                                        leading.thumbReady = code === 0;
                                    }
                                }

                                ClipRect {
                                    anchors.fill: parent
                                    radius: Tokens.rounding.small
                                    visible: leading.isImage
                                    // The thumbnail is out of its row while its preview is open
                                    opacity: preview.leading === leading && preview.progress > 0.001 ? 0 : 1

                                    StyledRect {
                                        anchors.fill: parent
                                        color: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)
                                    }

                                    Image {
                                        id: thumbImage

                                        anchors.fill: parent
                                        asynchronous: true
                                        cache: true
                                        fillMode: Image.PreserveAspectCrop
                                        // Decode to the on-screen thumb size, not the full
                                        // 1440p file (each history row would otherwise ship
                                        // a multi-megapixel texture into VRAM).
                                        sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
                                        source: leading.thumbReady && leading.thumbPath.length ? Qt.resolvedUrl(leading.thumbPath) : ""
                                        visible: status === Image.Ready
                                    }

                                    MaterialIcon {
                                        anchors.centerIn: parent
                                        visible: thumbImage.status !== Image.Ready
                                        text: "image"
                                        color: row.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                                        fontStyle: Tokens.font.icon.small
                                    }
                                }

                                StyledRect {
                                    anchors.fill: parent
                                    visible: !leading.isImage
                                    radius: Tokens.rounding.full
                                    color: row.selected ? Colours.palette.m3primary : Colours.palette.m3secondaryContainer

                                    MaterialIcon {
                                        anchors.centerIn: parent
                                        text: Clipboard.iconFor(row.modelData)
                                        color: row.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondaryContainer
                                        fill: 1
                                    }
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: row.modelData.label || row.modelData.preview || ""
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                color: row.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                                font: Tokens.font.body.small
                            }

                            IconButton {
                                icon: "star"
                                tooltip: row.isFav ? Tr.tr("Remove from favourites") : Tr.tr("Add to favourites")
                                type: IconButton.Text
                                isToggle: true
                                checked: row.isFav
                                implicitWidth: implicitHeight
                                opacity: row.isFav || row.hovered ? 1 : 0
                                visible: opacity > 0
                                enabled: visible
                                // Keep star empty on hover until favourited
                                activeOnColour: Colours.palette.m3primary
                                inactiveOnColour: row.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                                onClicked: Clipboard.toggleFavorite(row.modelData)

                                Behavior on opacity {
                                    Anim {
                                        type: Anim.DefaultEffects
                                    }
                                }
                            }

                            IconButton {
                                icon: "close"
                                tooltip: Tr.tr("Delete")
                                type: IconButton.Text
                                implicitWidth: implicitHeight
                                opacity: row.selected || row.hovered ? 1 : 0.55
                                onClicked: Clipboard.deleteEntry(row.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    // The hovered thumbnail slides out of its row into a panel that grows from the card's edge (to the left
    // unless there is no room) and becomes the big image. A long text (JSON, code…) opens a panel with all of it,
    // scrollable. The pointer can go over the panel without it closing; clicks still go to the list.
    Item {
        id: preview

        readonly property real maxW: 480
        readonly property real maxH: 360
        readonly property real textW: 440
        readonly property real pad: Tokens.padding.small

        property Item leading: null
        // "image" or "text"
        property string mode: "image"
        // The whole text of the entry it shows, and which entry that is (cliphist id or favourite uid)
        property string fullText: ""
        property string textFor: ""
        property bool monospace: false
        property real progress: 0
        property int side: -1 // -1: panel on the card's left, 1: on its right
        // thumbnail rect (start) and final image rect, in window coordinates
        property real fromX
        property real fromY
        property real fromW: 1
        property real fromH: 1
        property real imgX
        property real imgY
        property real imgW: 1
        property real imgH: 1

        readonly property real contW: imgW + pad * 2
        readonly property real contH: imgH + pad * 2

        function lerp(a: real, b: real): real {
            return a + (b - a) * progress;
        }

        function keyOf(entry: var): string {
            return String(entry?.uid || entry?.id || "");
        }

        // JSON is shown indented; anything else as it is
        function tidy(text: string, kind: string): string {
            if (kind === "json") {
                try {
                    return JSON.stringify(JSON.parse(text), null, 2);
                } catch (e) {}
            }
            return text;
        }

        function open(l: Item): void {
            if (!l)
                return;
            if (!l.isImage) {
                openText(l);
                return;
            }
            const nw = big.implicitWidth;
            const nh = big.implicitHeight;
            if (nw <= 0 || nh <= 0)
                return; // not decoded yet: big.onStatusChanged opens it when it is
            const r = Tokens.rounding.large;
            const availH = Math.min(maxH, card.height - r * 2 - pad * 2);
            const k = Math.min(1, maxW / nw, availH / nh);
            // Barely bigger than the thumbnail: nothing to gain from a panel
            if (nw * k < l.width * 1.5 && nh * k < l.height * 1.5)
                return;
            mode = "image";
            place(l, Math.max(l.width, nw * k), Math.max(l.height, nh * k));
        }

        // A text: its whole content first (a favourite keeps it; the history asks cliphist), then a panel its size
        function openText(l: Item): void {
            const key = keyOf(l.entry);
            if (!key)
                return;
            if (textFor !== key) {
                if (l.entry.text) {
                    fullText = tidy(l.entry.text, l.textKind);
                    textFor = key;
                } else {
                    textProc.wantedKey = key;
                    textProc.kind = l.textKind;
                    textProc.command = ["cliphist", "decode", String(l.entry.id)];
                    textProc.running = true;
                    return; // textProc opens it once read
                }
            }
            monospace = l.textKind === "json" || l.textKind === "code" || l.textKind === "command";
            mode = "text";
            const r = Tokens.rounding.large;
            const availH = Math.min(maxH, card.height - r * 2 - pad * 2);
            textMeasure.text = fullText;
            place(l, textW, Math.min(availH, textMeasure.implicitHeight + Tokens.padding.medium * 2));
        }

        // Grows the panel from the row's leading item to a w × h content beside the card
        function place(l: Item, w: real, h: real): void {
            const from = l.mapToItem(null, 0, 0);
            const r = Tokens.rounding.large;
            leading = l;
            fromX = from.x;
            fromY = from.y;
            fromW = l.width;
            fromH = l.height;
            side = card.x - (w + pad * 2) >= card.margin ? -1 : 1;
            imgW = w;
            imgH = h;
            imgX = side < 0 ? card.x - w - pad : card.x + card.width + pad;
            const top = card.y + r;
            const bottom = card.y + card.height - r - (h + pad * 2);
            const wanted = from.y + l.height / 2 - (h + pad * 2) / 2;
            imgY = Math.max(top, Math.min(wanted, Math.max(top, bottom))) + pad;
            progress = 0;
            anim.to = 1;
            anim.restart();
        }

        function close(): void {
            anim.to = 0;
            anim.restart();
        }

        anchors.fill: parent
        visible: leading !== null && progress > 0.001

        Process {
            id: textProc

            property string wantedKey
            property string kind

            stdout: StdioCollector {
                onStreamFinished: {
                    // Enough for a look; the paste still takes all of it
                    preview.fullText = preview.tidy(text.slice(0, 20000), textProc.kind);
                    preview.textFor = textProc.wantedKey;
                    const l = win.previewWanted;
                    if (l && preview.keyOf(l.entry) === textProc.wantedKey)
                        preview.openText(l);
                }
            }
        }

        // Measures the text to size the panel
        StyledText {
            id: textMeasure

            visible: false
            width: preview.textW - Tokens.padding.medium * 2
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            font: preview.monospace ? Tokens.font.mono.small : Tokens.font.body.small
        }

        // Over the open panel: keeps it open while the pointer is on it
        Item {
            x: preview.imgX - preview.pad
            y: preview.imgY - preview.pad
            width: preview.contW
            height: preview.contH
            visible: preview.visible

            HoverHandler {
                id: previewHover

                onHoveredChanged: {
                    if (!hovered)
                        previewGrace.restart();
                }
            }
        }

        // A long text, all of it, in small print and scrollable
        Item {
            x: preview.imgX
            y: preview.imgY
            width: preview.imgW
            height: preview.imgH
            visible: preview.mode === "text"
            opacity: preview.progress * preview.progress
            clip: true

            StyledFlickable {
                id: textFlick

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                contentHeight: fullTextItem.implicitHeight
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds

                StyledText {
                    id: fullTextItem

                    width: textFlick.width
                    text: preview.fullText
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    color: Colours.palette.m3onSurface
                    font: preview.monospace ? Tokens.font.mono.small : Tokens.font.body.small
                }
            }

            StyledScrollBar {
                flickable: textFlick
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.margins: Tokens.padding.extraSmall
            }
        }

        Anim {
            id: anim

            target: preview
            property: "progress"
            type: Anim.DefaultSpatial
            onFinished: {
                if (preview.progress <= 0.001)
                    preview.leading = null;
            }
        }

        // Decoded in the background while the pause runs, so it is ready when the panel opens
        Image {
            id: big

            visible: false
            asynchronous: true
            cache: false
            onStatusChanged: {
                // Decoded after the pause already ran out: open now if it is still wanted
                if (status === Image.Ready && win.previewWanted && !previewDelay.running && preview.progress < 0.001)
                    preview.open(win.previewWanted);
            }
            // Only images: a text has no thumbnail (and resolvedUrl("") would be this file)
            source: {
                const l = preview.leading ?? win.previewWanted;
                return l?.isImage && l.thumbPath ? Qt.resolvedUrl(l.thumbPath) : "";
            }
        }

        // The thumbnail itself: leaves the row and grows into the panel
        ClipRect {
            visible: preview.mode === "image"
            x: preview.lerp(preview.fromX, preview.imgX)
            y: preview.lerp(preview.fromY, preview.imgY)
            width: preview.lerp(preview.fromW, preview.imgW)
            height: preview.lerp(preview.fromH, preview.imgH)
            radius: preview.lerp(Tokens.rounding.small, Tokens.rounding.medium)

            Image {
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                smooth: true
                mipmap: true
                source: big.source
            }
        }
    }

    // One segment of the panel's tabs: icon and label, over the sliding pill when chosen
    component ClipTab: Item {
        id: clipTab

        required property string name
        required property string icon
        required property string text
        property int badge: 0
        // Has a menu, opened by a click once chosen (a small arrow says so)
        property bool hasMenu: false
        readonly property bool current: Clipboard.tab === name

        signal menuRequested
        readonly property color fg: current ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant

        width: parent.width / 2
        implicitWidth: tabContent.implicitWidth + Tokens.padding.large * 2
        implicitHeight: tabContent.implicitHeight + Tokens.padding.small * 2

        StateLayer {
            radius: Tokens.rounding.full
            color: clipTab.fg
            onClicked: {
                if (clipTab.current && clipTab.hasMenu)
                    clipTab.menuRequested();
                else
                    Clipboard.setTab(clipTab.name);
            }
        }

        RowLayout {
            id: tabContent

            anchors.centerIn: parent
            spacing: Tokens.spacing.small

            MaterialIcon {
                text: clipTab.icon
                color: clipTab.fg
                fill: clipTab.current ? 1 : 0
                fontStyle: Tokens.font.icon.small

                Behavior on fill {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                Behavior on color {
                    CAnim {}
                }
            }

            StyledText {
                text: clipTab.text
                color: clipTab.fg
                font: Tokens.font.label.medium

                Behavior on color {
                    CAnim {}
                }
            }

            MaterialIcon {
                visible: clipTab.hasMenu && clipTab.current
                text: "arrow_drop_down"
                color: clipTab.fg
            }

            // How many of its entries match the search, shown on the other segment only
            StyledRect {
                visible: clipTab.badge > 0 && !clipTab.current
                implicitWidth: Math.max(implicitHeight, badgeText.implicitWidth + Tokens.padding.small * 2)
                implicitHeight: badgeText.implicitHeight + 2
                radius: Tokens.rounding.full
                color: Colours.palette.m3primary

                StyledText {
                    id: badgeText

                    anchors.centerIn: parent
                    text: clipTab.badge
                    color: Colours.palette.m3onPrimary
                    font: Tokens.font.label.small
                }
            }
        }
    }
}
