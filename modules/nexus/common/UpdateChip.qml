import QtQuick
import Sylenara.Config
import qs.components
import qs.services

// A small label in the updates list: the kind of a change, or that it needs a restart
StyledRect {
    id: root

    enum Tone {
        Neutral,
        Primary,
        Tertiary
    }

    property string text
    property string icon
    property int tone: UpdateChip.Neutral

    readonly property color onColour: tone === UpdateChip.Primary ? Colours.palette.m3onPrimaryContainer : tone === UpdateChip.Tertiary ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurfaceVariant

    implicitWidth: row.implicitWidth + Tokens.padding.medium * 2
    implicitHeight: row.implicitHeight + Tokens.padding.extraSmall * 2
    radius: Tokens.rounding.full
    color: tone === UpdateChip.Primary ? Colours.palette.m3primaryContainer : tone === UpdateChip.Tertiary ? Colours.palette.m3tertiaryContainer : Colours.tPalette.m3surfaceContainerHighest

    Row {
        id: row

        anchors.centerIn: parent
        spacing: Tokens.spacing.extraSmall

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: !!root.icon
            text: root.icon
            color: root.onColour
            fontStyle: Tokens.font.icon.small
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.onColour
            font: Tokens.font.label.small
        }
    }
}
