pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Sylenara
import Sylenara.Config
import Sylenara.I18n
import qs.components
import qs.components.controls
import qs.components.containers
import qs.services

// Every release of Sylenara and what it changed, to browse at any time (Settings → About, or
// `qs -c sylenara ipc call welcome history`). Laid out like the Settings window: the versions on the left in grouped
// rows, the chosen one in the content pane on the right with its highlights (whatsnew.json) and its notes
// (CHANGELOG.md). See services/Welcome.qml.
FloatingWindow {
    id: win

    // [{ version, date, notes, highlights }], newest first; version "" is what is not released yet (only when the shell
    // runs from a git checkout)
    required property var releases
    property int selected: Math.max(0, releases.findIndex(r => r.version === win.installed))
    readonly property var current: releases[selected] ?? null
    // The installed version, without what git describe adds after it (0.11.0-3-gabc → 0.11.0)
    readonly property string installed: String(CUtils.version).split("-")[0]
    property bool done: false

    signal finished
    // The presentation of a release ({ version, highlights }), shown by the service in the What's new window
    signal presentationRequested(var release)

    function localised(texts: var): string {
        if (!texts)
            return "";
        const lang = (Tr.language || Qt.locale().name).split(/[_-]/)[0];
        return texts[lang] ?? texts.en ?? "";
    }

    function label(release: var): string {
        if (!release)
            return "";
        // TRANSLATORS: %1 = a version, e.g. 0.11.0
        return release.version ? Tr.tr("Version %1").arg(release.version) : Tr.tr("In development");
    }

    function dateOf(release: var, format: string): string {
        return release?.date ? new Date(release.date + "T12:00:00").toLocaleDateString(Qt.locale(), format) : "";
    }

    // The group a release goes in, in the list: the month it came out ("diciembre de 2026"), or not released yet
    function groupOf(release: var): string {
        if (!release?.version)
            return Tr.tr("Not released yet");
        const month = win.dateOf(release, "MMMM yyyy");
        return month.charAt(0).toUpperCase() + month.slice(1);
    }

    function dismiss(): void {
        if (win.done)
            return;
        win.done = true;
        win.finished();
        win.destroy();
    }

    title: Tr.tr("Release history")
    color: Colours.tPalette.m3surface
    surfaceFormat.opaque: false
    // Fixed size: Hyprland floats (and centres) those
    readonly property int windowWidth: 1120
    readonly property int windowHeight: 740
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

    onSelectedChanged: {
        detail.contentY = -detail.topMargin;
        nav.ensureVisible(win.selected);
    }

    Shortcut {
        sequences: ["Down", "PgDown"]
        onActivated: win.selected = Math.min(win.releases.length - 1, win.selected + 1)
    }

    Shortcut {
        sequences: ["Up", "PgUp"]
        onActivated: win.selected = Math.max(0, win.selected - 1)
    }

    Shortcut {
        sequence: "Escape"
        onActivated: win.dismiss()
    }

    Item {
        id: frame

        readonly property int navWidth: 300

        anchors.fill: parent

        // The content pane and the close button's tab, as in the Settings window; the versions on its left border
        WindowFrame {
            id: windowFrame

            borderLeft: frame.navWidth + Tokens.padding.large * 2
            onCloseRequested: win.dismiss()
        }

        // ---- The versions -------------------------------------------------------------------
        ColumnLayout {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.margins: Tokens.padding.large
            width: frame.navWidth
            spacing: Tokens.spacing.large

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                Layout.topMargin: Tokens.padding.small
                spacing: Tokens.spacing.medium

                StyledRect {
                    implicitWidth: implicitHeight
                    implicitHeight: Tokens.sizes.launcher.itemHeight
                    radius: Tokens.rounding.full
                    color: Colours.palette.m3primaryContainer

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: "history"
                        color: Colours.palette.m3onPrimaryContainer
                        fontStyle: Tokens.font.icon.large
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Release history")
                        font: Tokens.font.title.medium
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        // TRANSLATORS: %1 = the installed version
                        text: Tr.tr("You have %1").arg(win.installed)
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.medium
                        elide: Text.ElideRight
                    }
                }
            }

            VerticalFadeFlickable {
                id: nav

                function ensureVisible(index: int): void {
                    const row = rows.itemAt(index);
                    if (!row)
                        return;
                    const top = row.y + row.rowTop;
                    const bottom = row.y + row.height;
                    if (top < contentY)
                        contentY = Math.max(-topMargin, top - Tokens.padding.large);
                    else if (bottom > contentY + height)
                        contentY = bottom - height + Tokens.padding.large;
                }

                Layout.fillWidth: true
                Layout.fillHeight: true
                topMargin: Tokens.padding.large
                bottomMargin: Tokens.padding.large
                contentHeight: navContent.implicitHeight

                ColumnLayout {
                    id: navContent

                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: Tokens.spacing.extraSmall

                    Repeater {
                        id: rows

                        model: win.releases

                        ColumnLayout {
                            id: item

                            required property var modelData
                            required property int index

                            readonly property bool chosen: index === win.selected
                            readonly property bool isInstalled: modelData.version === win.installed
                            readonly property string group: win.groupOf(modelData)
                            readonly property bool groupStart: index === 0 || win.groupOf(win.releases[index - 1]) !== group
                            readonly property bool groupEnd: index === win.releases.length - 1 || win.groupOf(win.releases[index + 1]) !== group
                            // Where the row starts below its group's label, to scroll to it
                            readonly property real rowTop: rowRect.y

                            Layout.fillWidth: true
                            Layout.topMargin: index !== 0 && groupStart ? Tokens.spacing.medium : 0
                            spacing: Tokens.spacing.extraSmall

                            StyledText {
                                visible: item.groupStart
                                Layout.fillWidth: true
                                Layout.leftMargin: Tokens.padding.large
                                text: item.group
                                color: Colours.palette.m3outline
                                font: Tokens.font.label.medium
                                elide: Text.ElideRight
                            }

                            // The row: grouped like the Settings window's, round when chosen
                            StyledRect {
                                id: rowRect

                                readonly property real cornerTop: rowLayer.pressed ? Tokens.rounding.medium : item.chosen ? Tokens.rounding.extraLargeIncreased : item.groupStart ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
                                readonly property real cornerBottom: rowLayer.pressed ? Tokens.rounding.medium : item.chosen ? Tokens.rounding.extraLargeIncreased : item.groupEnd ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall

                                Layout.fillWidth: true
                                implicitHeight: {
                                    const h = rowContent.implicitHeight + rowContent.anchors.margins * 2;
                                    return h % 2 === 0 ? h : h + 1;
                                }

                                color: item.chosen ? Colours.palette.m3secondaryContainer : Colours.layer(Colours.palette.m3surfaceContainerHigh, 2)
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

                                StateLayer {
                                    id: rowLayer

                                    anchors.fill: parent
                                    topLeftRadius: parent.topLeftRadius
                                    topRightRadius: parent.topRightRadius
                                    bottomLeftRadius: parent.bottomLeftRadius
                                    bottomRightRadius: parent.bottomRightRadius
                                    onClicked: win.selected = item.index
                                }

                                RowLayout {
                                    id: rowContent

                                    anchors.fill: parent
                                    anchors.margins: Tokens.padding.large
                                    spacing: Tokens.spacing.medium

                                    // A sparkle for releases with a presentation, a hard hat for what is not out yet
                                    StyledRect {
                                        Layout.fillHeight: true
                                        Layout.topMargin: -1
                                        Layout.bottomMargin: -1
                                        implicitWidth: height
                                        radius: Tokens.rounding.full
                                        color: item.chosen ? Colours.palette.m3primary : Colours.palette.m3secondaryContainer

                                        MaterialIcon {
                                            anchors.centerIn: parent
                                            anchors.verticalCenterOffset: 1
                                            text: !item.modelData.version ? "construction" : item.modelData.highlights.length > 0 ? "auto_awesome" : "history"
                                            color: item.chosen ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondaryContainer
                                            fontStyle: Tokens.font.icon.builders.medium.weight(Font.Medium).build()
                                            grade: 25
                                            fill: 1
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: item.modelData.version || Tr.tr("In development")
                                            font: Tokens.font.body.medium
                                            elide: Text.ElideRight
                                        }

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: item.modelData.version ? win.dateOf(item.modelData, "d MMM yyyy") : Tr.tr("Changes not released yet")
                                            color: Colours.palette.m3onSurfaceVariant
                                            font: Tokens.font.label.small
                                            elide: Text.ElideRight
                                        }
                                    }

                                    StyledRect {
                                        visible: item.isInstalled
                                        implicitWidth: installedText.implicitWidth + Tokens.padding.medium * 2
                                        implicitHeight: installedText.implicitHeight + Tokens.padding.extraSmall * 2
                                        radius: Tokens.rounding.full
                                        color: Colours.palette.m3primary

                                        StyledText {
                                            id: installedText

                                            anchors.centerIn: parent
                                            text: Tr.trCtx("Installed", "release history: the version you have")
                                            color: Colours.palette.m3onPrimary
                                            font: Tokens.font.label.small
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- The chosen release, in the content pane ------------------------------------------
        ColumnLayout {
            anchors.left: parent.left
            anchors.leftMargin: frame.navWidth + Tokens.padding.large * 2 + Tokens.padding.extraLarge
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padding.extraLarge
            spacing: Tokens.spacing.large

            RowLayout {
                Layout.fillWidth: true
                // Clear of the close button
                Layout.rightMargin: windowFrame.closeTab.width
                spacing: Tokens.spacing.large

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: win.label(win.current)
                        font: Tokens.font.title.large
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: win.current?.version ? win.dateOf(win.current, "d MMMM yyyy") : Tr.tr("Changes not released yet")
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                    }
                }

                // The version's presentation, as it was shown after the update
                IconTextButton {
                    visible: (win.current?.highlights.length ?? 0) > 0
                    icon: "slideshow"
                    text: Tr.tr("Presentation")
                    type: IconTextButton.Tonal
                    isRound: true
                    horizontalPadding: Tokens.padding.large
                    verticalPadding: Tokens.padding.small
                    onClicked: win.presentationRequested({
                        version: win.current.version,
                        highlights: win.current.highlights
                    })
                }
            }

            VerticalFadeFlickable {
                id: detail

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: -topMargin
                topMargin: Tokens.padding.large
                bottomMargin: Tokens.padding.extraLarge
                contentHeight: detailCol.implicitHeight

                ColumnLayout {
                    id: detailCol

                    width: detail.width
                    spacing: Tokens.spacing.large

                    // The highlights, as cards
                    GridLayout {
                        Layout.fillWidth: true
                        visible: (win.current?.highlights.length ?? 0) > 0
                        columns: 2
                        rowSpacing: Tokens.spacing.small
                        columnSpacing: Tokens.spacing.small

                        Repeater {
                            model: win.current?.highlights ?? []

                            StyledRect {
                                id: card

                                required property var modelData

                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.fillHeight: true
                                implicitHeight: cardCol.implicitHeight + Tokens.padding.large * 2
                                radius: Tokens.rounding.large
                                color: Colours.tPalette.m3surfaceContainer

                                ColumnLayout {
                                    id: cardCol

                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: Tokens.padding.large
                                    spacing: Tokens.spacing.small

                                    ClippingRectangle {
                                        Layout.fillWidth: true
                                        visible: !!card.modelData.image
                                        implicitHeight: visible ? width * 9 / 16 : 0
                                        radius: Tokens.rounding.medium
                                        color: Colours.tPalette.m3surfaceContainerHigh

                                        Image {
                                            anchors.fill: parent
                                            source: card.modelData.image ? `file://${Quickshell.shellPath(`whatsnew/${card.modelData.image}`)}` : ""
                                            sourceSize.width: 480
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            smooth: true
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: Tokens.spacing.medium

                                        StyledRect {
                                            Layout.alignment: Qt.AlignTop
                                            implicitWidth: implicitHeight
                                            implicitHeight: cardIcon.implicitHeight + Tokens.padding.small * 2
                                            radius: Tokens.rounding.full
                                            color: Colours.palette.m3secondaryContainer

                                            MaterialIcon {
                                                id: cardIcon

                                                anchors.centerIn: parent
                                                text: card.modelData.icon || "auto_awesome"
                                                color: Colours.palette.m3onSecondaryContainer
                                                fill: 1
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: Tokens.spacing.extraSmall

                                            StyledText {
                                                Layout.fillWidth: true
                                                text: win.localised(card.modelData.title)
                                                font: Tokens.font.body.medium
                                                wrapMode: Text.WordWrap
                                            }

                                            StyledText {
                                                Layout.fillWidth: true
                                                text: win.localised(card.modelData.text)
                                                color: Colours.palette.m3onSurfaceVariant
                                                font: Tokens.font.label.medium
                                                wrapMode: Text.WordWrap
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Every change, in a card of its own
                    StyledText {
                        Layout.topMargin: Tokens.spacing.small
                        Layout.leftMargin: Tokens.padding.small
                        visible: (win.current?.highlights.length ?? 0) > 0
                        text: Tr.tr("Every change")
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.medium
                    }

                    StyledRect {
                        Layout.fillWidth: true
                        implicitHeight: notes.implicitHeight + Tokens.padding.large * 2
                        radius: Tokens.rounding.large
                        color: Colours.tPalette.m3surfaceContainer

                        StyledText {
                            id: notes

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Tokens.padding.large
                            text: win.current?.notes || Tr.tr("The list of changes is not available.")
                            textFormat: Text.MarkdownText
                            wrapMode: Text.WordWrap
                            font: Tokens.font.body.small
                            onLinkActivated: link => Qt.openUrlExternally(link)
                        }
                    }
                }
            }
        }
    }
}
