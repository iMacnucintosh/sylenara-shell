pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import Sylenara.Components
import Sylenara.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.launcher.services

Item {
    id: root

    // The look of an app in ResultItem
    property DesktopEntry entry

    Item {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        anchors.margins: Tokens.padding.small

        Item {
            id: icon

            implicitWidth: parent.height * 0.8
            implicitHeight: parent.height * 0.8
            anchors.verticalCenter: parent.verticalCenter

            readonly property string iconSource: Icons.resolveThemeIcon(root.entry?.icon || "", "application-x-executable")

            IconImage {
                id: iconImage

                anchors.fill: parent
                asynchronous: true
                source: icon.iconSource
                visible: icon.iconSource.length > 0 && status !== Image.Error
            }

            StyledRect {
                anchors.fill: parent
                radius: width * 0.22
                color: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)
                visible: icon.iconSource.length === 0 || iconImage.status === Image.Error

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "apps"
                    color: Colours.palette.m3onSurfaceVariant
                    fontStyle: Tokens.font.icon.extraLarge
                }
            }
        }

        Item {
            anchors.left: icon.right
            anchors.leftMargin: Tokens.spacing.medium
            anchors.verticalCenter: icon.verticalCenter

            implicitWidth: parent.width - icon.width - (favouriteIcon.visible ? favouriteIcon.width : 0)
            implicitHeight: name.implicitHeight + comment.implicitHeight

            StyledText {
                id: name

                text: root.entry?.name ?? ""
                font: Tokens.font.body.medium
            }

            StyledText {
                id: comment

                text: (root.entry?.comment || root.entry?.genericName || root.entry?.name) ?? ""
                font: Tokens.font.body.small
                color: Colours.palette.m3outline

                elide: Text.ElideRight
                width: root.width - icon.width - (favouriteIcon.visible ? favouriteIcon.width : 0) - Tokens.rounding.extraLargeIncreased

                anchors.top: name.bottom
            }
        }

        MaterialIcon {
            id: favouriteIcon

            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            visible: !!root.entry && Strings.testRegexList(GlobalConfig.launcher.favouriteApps, root.entry.id)
            text: "favorite"
            fill: 1
            color: Colours.palette.m3primary
        }
    }
}
