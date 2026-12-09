import QtQuick
import QtQuick.Layouts
import Quickshell
import M3Shapes
import Sylenara
import Sylenara.Config
import Sylenara.I18n
import qs.components
import qs.components.controls
import qs.components.widgets
import qs.services

// Content card inside the shell border lobe (PanelBg) — same role as Notification.qml.
StyledRect {
    id: root

    required property Toast modelData
    readonly property bool hasImage: !!(modelData?.image)
    // Soft/round masks that read well as a tiny cover (skip arrows/triangles/etc.).
    readonly property list<int> coverShapes: [
        MaterialShape.Cookie4Sided,
        MaterialShape.Cookie6Sided,
        MaterialShape.Cookie7Sided,
        MaterialShape.Cookie9Sided,
        MaterialShape.Cookie12Sided,
        MaterialShape.SoftBurst,
        MaterialShape.Sunny,
        MaterialShape.VerySunny,
        MaterialShape.Pentagon,
        MaterialShape.Gem,
        MaterialShape.Ghostish,
        MaterialShape.Clover4Leaf,
        MaterialShape.Pill
    ]
    property int coverShape: MaterialShape.Cookie12Sided

    implicitHeight: layout.implicitHeight + Tokens.padding.large

    x: implicitWidth
    Component.onCompleted: {
        const pool = root.coverShapes;
        if (pool.length > 0)
            coverShape = pool[Math.floor(Math.random() * pool.length)];
        x = 0;
        modelData.lock(this);
    }
    Component.onDestruction: modelData?.unlock(this)

    Behavior on x {
        Anim {
            easing: Tokens.anim.emphasizedDecel
        }
    }

    radius: Tokens.rounding.large
    color: {
        if (root.modelData?.type === Toast.Success)
            return Colours.palette.m3successContainer;
        if (root.modelData?.type === Toast.Warning)
            return Colours.palette.m3secondary;
        if (root.modelData?.type === Toast.Error)
            return Colours.palette.m3errorContainer;
        return Colours.tPalette.m3surfaceContainer;
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.small
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            // Now playing: same rotating cookie CoverArt as dashboard media (no progress arc —
            // the toast only appears at track start).
            CoverArt {
                visible: root.hasImage
                implicitWidth: visible ? 88 : 0
                implicitHeight: visible ? 88 : 0
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                Layout.alignment: Qt.AlignVCenter
                source: root.modelData?.image ?? ""
                shapeType: root.coverShape
            }

            StyledRect {
                id: glyph

                // icon "sylenara": the animated Sylenara orb instead of a symbol (news of Sylenara itself)
                readonly property bool orb: root.modelData?.icon === "sylenara"

                visible: !root.hasImage
                radius: Tokens.rounding.large
                color: {
                    if (orb)
                        return "transparent";
                    if (root.modelData?.type === Toast.Success)
                        return Colours.palette.m3success;
                    if (root.modelData?.type === Toast.Warning)
                        return Colours.palette.m3secondaryContainer;
                    if (root.modelData?.type === Toast.Error)
                        return Colours.palette.m3error;
                    return Colours.palette.m3surfaceContainerHigh;
                }

                implicitWidth: visible ? implicitHeight : 0
                implicitHeight: visible ? icon.implicitHeight + Tokens.padding.large : 0
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                Layout.alignment: Qt.AlignVCenter

                Loader {
                    anchors.centerIn: parent
                    active: glyph.orb

                    sourceComponent: SylenaraOrb {
                        orbSize: Math.round(glyph.implicitHeight / 1.55)
                    }
                }

                MaterialIcon {
                    id: icon

                    anchors.centerIn: parent
                    opacity: glyph.orb ? 0 : 1
                    text: glyph.orb ? "circle" : (root.modelData?.icon ?? "")
                    color: {
                        if (root.modelData?.type === Toast.Success)
                            return Colours.palette.m3onSuccess;
                        if (root.modelData?.type === Toast.Warning)
                            return Colours.palette.m3onSecondaryContainer;
                        if (root.modelData?.type === Toast.Error)
                            return Colours.palette.m3onError;
                        return Colours.palette.m3onSurfaceVariant;
                    }
                    fontStyle: Tokens.font.icon.builders.large.scale(1.2).build()
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.trMarked(root.modelData?.title ?? "")
                    color: {
                        if (root.modelData?.type === Toast.Success)
                            return Colours.palette.m3onSuccessContainer;
                        if (root.modelData?.type === Toast.Warning)
                            return Colours.palette.m3onSecondary;
                        if (root.modelData?.type === Toast.Error)
                            return Colours.palette.m3onErrorContainer;
                        return Colours.palette.m3onSurface;
                    }
                    font: Tokens.font.title.small
                    // A long title (a tip's) goes on to a second line rather than being cut
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    textFormat: Text.StyledText
                    text: Tr.trMarked(root.modelData?.message ?? "")
                    color: {
                        if (root.modelData?.type === Toast.Success)
                            return Colours.palette.m3onSuccessContainer;
                        if (root.modelData?.type === Toast.Warning)
                            return Colours.palette.m3onSecondary;
                        if (root.modelData?.type === Toast.Error)
                            return Colours.palette.m3onErrorContainer;
                        return Colours.palette.m3onSurface;
                    }
                    opacity: 0.8
                    wrapMode: Text.WordWrap
                }
            }
        }

        // Actions ("Restart now", "Later"…): the last one is the main one, on the right. Under the whole toast (the
        // icon's column too), so two fit in one line; a Flow, so more than fit go on to a second line instead of
        // pushing the toast out of its panel
        Flow {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: (root.modelData?.actions.length ?? 0) > 0
            spacing: Tokens.spacing.small
            layoutDirection: Qt.RightToLeft

            Repeater {
                // Right to left: the main (last) action first
                model: (root.modelData?.actions ?? []).slice().reverse()

                TextButton {
                    required property string modelData
                    required property int index

                    readonly property int action: (root.modelData?.actions.length ?? 0) - 1 - index

                    text: Tr.trMarked(modelData)
                    type: index === 0 ? ButtonBase.Filled : ButtonBase.Text
                    onClicked: root.modelData?.trigger(action)
                }
            }
        }
    }
}
