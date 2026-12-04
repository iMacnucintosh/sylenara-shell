pragma ComponentBehavior: Bound

import QtQuick
import Sylenara.Blobs
import Sylenara.Config
import Sylenara.I18n
import qs.components.controls
import qs.services

// The frame of Sylenara's own windows, as the Settings window draws it: a content pane inset from the window's
// edges, with a tab in the top right corner that holds the close button, both one shape. Put it in a window first
// (it draws behind what follows); a side column (Settings' or the release history's list) widens the left border.
Item {
    id: root

    // The left border: a side column lives there, on the window's surface
    property real borderLeft: Tokens.padding.medium
    readonly property real border: Tokens.padding.medium
    // The close button's tab, to keep content clear of it
    readonly property alias closeTab: closeRect

    signal closeRequested

    anchors.fill: parent
    z: -1

    BlobGroup {
        id: blobGroup

        smoothing: root.Tokens.rounding.medium
        color: Colours.tPalette.m3surfaceContainerLow
    }

    BlobInvertedRect {
        anchors.fill: parent
        group: blobGroup
        opacity: Colours.tPalette.m3surfaceContainerLow.a
        radius: Tokens.rounding.large

        borderLeft: root.borderLeft
        borderRight: root.border
        borderTop: root.border
        borderBottom: root.border
    }

    BlobRect {
        id: closeRect

        anchors.right: parent.right
        anchors.top: parent.top

        group: blobGroup
        opacity: Colours.tPalette.m3surfaceContainerLow.a
        radius: Tokens.rounding.medium

        implicitWidth: closeBtn.implicitWidth + Tokens.padding.extraSmall * 2
        implicitHeight: closeBtn.implicitHeight + Tokens.padding.extraSmall
    }

    // Over everything in the window, not behind it like the frame
    IconButton {
        id: closeBtn

        parent: root.parent
        z: 1000
        x: root.width - closeRect.width + (closeRect.width - width) / 2
        y: (closeRect.height - height) / 2
        icon: "close"
        tooltip: Tr.tr("Close")
        type: IconButton.Text
        label.fill: 0
        inactiveOnColour: hovered ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
        stateLayer.opacity: 0
        onClicked: root.closeRequested()

        label.scale: pressed ? 0.8 : 1
        label.renderType: Text.QtRendering

        Behavior on label.scale {
            Anim {}
        }
    }
}
