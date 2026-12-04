pragma ComponentBehavior: Bound

import QtQuick
import Sylenara.Config
import Sylenara.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    required property var content
    required property ScreenState screenState
    required property var panels
    required property real maxHeight
    required property SearchBar search
    required property int padding
    required property int rounding

    readonly property var currentList: appList.item
    // A sum in the search shows its result in place of the list
    readonly property alias math: mathCard

    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right

    implicitWidth: Tokens.sizes.launcher.itemWidth
    implicitHeight: Math.min(maxHeight, mathCard.active ? mathCard.implicitHeight : appList.implicitHeight > 0 ? appList.implicitHeight : empty.implicitHeight)
    clip: true

    Loader {
        id: appList

        anchors.fill: parent
        opacity: mathCard.active ? 0 : 1
        enabled: !mathCard.active

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        sourceComponent: AppList {
            objectName: "launcherAppList"

            search: root.search
            screenState: root.screenState
        }
    }

    MathCard {
        id: mathCard

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        text: root.search.text
        screenState: root.screenState
    }

    Row {
        id: empty

        readonly property bool shown: root.currentList?.count === 0 && !mathCard.active

        opacity: shown ? 1 : 0
        scale: shown ? 1 : 0.5

        spacing: Tokens.spacing.medium
        padding: Tokens.padding.large

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter

        MaterialIcon {
            text: "manage_search"
            color: Colours.palette.m3onSurfaceVariant
            fontStyle: Tokens.font.icon.extraLarge

            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter

            StyledText {
                text: Tr.tr("No results")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.builders.large.weight(Font.Medium).build()
            }

            StyledText {
                text: Tr.tr("Try searching for something else")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.medium
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {}
        }
    }

    Behavior on implicitWidth {
        enabled: root.screenState.launcher

        Anim {}
    }

    Behavior on implicitHeight {
        enabled: root.screenState.launcher

        Anim {}
    }
}
