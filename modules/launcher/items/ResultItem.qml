pragma ComponentBehavior: Bound

import QtQuick
import Sylenara.Config
import qs.components

// A row of results: an app or a command, so a plain search can show both in one list (the commands after the apps)
Item {
    id: root

    required property var modelData
    required property int index

    implicitHeight: Tokens.sizes.launcher.itemHeight

    anchors.left: parent?.left
    anchors.right: parent?.right
    // Gives a little under a held button
    scale: ListView.view?.pressedIndex === index ? 0.97 : 1

    Behavior on scale {
        Anim {
            type: Anim.FastSpatial
        }
    }

    Loader {
        anchors.fill: parent
        sourceComponent: root.modelData?.isLauncherAction ? actionRow : appRow
    }

    Component {
        id: appRow

        AppItem {
            entry: root.modelData
        }
    }

    Component {
        id: actionRow

        ActionItem {
            action: root.modelData
        }
    }
}
