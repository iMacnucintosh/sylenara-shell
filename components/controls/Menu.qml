pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Sylenara
import Sylenara.Config
import qs.components
import qs.components.effects
import qs.services
import qs.modules.drawers

MouseArea {
    id: root

    enum Side {
        Top,
        Bottom,
        Left,
        Right
    }

    required property Item attachTo
    property int attachSideX: Menu.Right
    property int attachSideY: Menu.Bottom
    property int thisSideX: Menu.Right
    property int thisSideY: Menu.Top
    property real marginX
    property real marginY

    property list<MenuItem> items
    property MenuItem active: items[0] ?? null
    property bool expanded

    // Window-local popup geometry for the drawers input mask (Regions.qml).
    // Opens the other way when it would not fit: below the button near the bottom of the window, a long
    // menu ran off its edge and its last items could not be clicked
    readonly property bool flipped: {
        CUtils.dependency(watcher.transform);
        const item = root.attachTo;
        if (!item || !root.parent)
            return false;
        const top = item.mapToItem(root.parent, 0, 0).y;
        const h = menu.implicitHeight + Math.abs(root.marginY);
        if (root.attachSideY === Menu.Bottom && root.thisSideY === Menu.Top)
            return top + item.height + h > root.parent.height && top - h >= 0;
        if (root.attachSideY === Menu.Top && root.thisSideY === Menu.Bottom)
            return top - h < 0 && top + item.height + h <= root.parent.height;
        return false;
    }
    readonly property int sideY: flipped ? (attachSideY === Menu.Bottom ? Menu.Top : Menu.Bottom) : attachSideY
    readonly property int thisY: flipped ? (thisSideY === Menu.Top ? Menu.Bottom : Menu.Top) : thisSideY
    readonly property real gapY: flipped ? -marginY : marginY

    readonly property real regionX: menu.x
    readonly property real regionY: menu.y
    readonly property real regionWidth: menu.implicitWidth
    readonly property real regionHeight: menu.implicitHeight

    signal itemSelected(item: MenuItem)

    // Over the whole window, so nothing covers it. Built before its window is known (a page still being
    // made), it stays by its button only until then: opening it looks again, so it never opens there, where
    // the items below took its hover and clicks.
    parent: {
        void root.expanded;
        // The window of the button it opens from (its own is not known before it is placed)
        const win = root.attachTo ? root.attachTo.QsWindow.window : QsWindow.window;
        if (!win)
            return root.attachTo;
        const contentWin = win as ContentWindow; // If inside the drawer content window, put it inside the interaction wrapper so hover works
        return contentWin ? contentWin.interactionWrapper : (win as QsWindow).contentItem;
    }
    anchors.fill: parent

    enabled: expanded
    hoverEnabled: expanded
    cursorShape: expanded ? Qt.ArrowCursor : undefined
    // Left click outside dismisses; right click passes through so another item can open its menu
    acceptedButtons: Qt.LeftButton
    onClicked: expanded = false
    z: expanded ? 1000 : 0

    onExpandedChanged: {
        if (expanded)
            Menus.activate(root);
        else
            Menus.deactivate(root);
    }

    opacity: expanded ? 1 : 0
    layer.enabled: opacity < 1

    Behavior on opacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }

    TransformWatcher {
        id: watcher

        a: root.parent
        b: root.attachTo
    }

    Elevation {
        id: menu

        x: {
            CUtils.dependency(watcher.transform); // mapToItem is not reactive so this forces updates
            const item = root.attachTo;
            let off = root.attachSideX === Menu.Left ? 0 : item.width;
            if (root.thisSideX === Menu.Right)
                off -= width;
            return item.mapToItem(root.parent, off, 0).x + root.marginX;
        }
        y: {
            CUtils.dependency(watcher.transform); // mapToItem is not reactive so this forces updates
            const item = root.attachTo;
            let off = root.sideY === Menu.Top ? 0 : item.height;
            if (root.thisY === Menu.Bottom)
                off -= height;
            return item.mapToItem(root.parent, 0, off).y + root.gapY;
        }

        radius: Tokens.rounding.large
        level: 2

        implicitWidth: Math.max(200, column.implicitWidth + column.anchors.margins * 2)
        implicitHeight: column.implicitHeight + column.anchors.margins * 2

        transform: Scale {
            yScale: root.expanded ? 1 : 0.1
            origin.y: root.thisY === Menu.Bottom ? menu.height : 0

            Behavior on yScale {
                Anim {}
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            hoverEnabled: true
            onWheel: e => e.accepted = true
        }

        StyledRect {
            anchors.fill: parent
            radius: parent.radius
            color: Colours.palette.m3surfaceContainerLow

            ColumnLayout {
                id: column

                anchors.fill: parent
                anchors.margins: Tokens.padding.extraSmall
                spacing: 0

                Repeater {
                    id: repeater

                    model: root.items

                    StyledRect {
                        id: item

                        required property int index
                        required property MenuItem modelData
                        readonly property bool active: modelData === root?.active

                        Layout.fillWidth: true
                        implicitWidth: menuOptionRow.implicitWidth + Tokens.padding.medium * 2
                        implicitHeight: menuOptionRow.implicitHeight + Tokens.padding.medium * 2

                        radius: active ? Tokens.rounding.medium : Tokens.rounding.extraSmall
                        topLeftRadius: index === 0 ? Tokens.rounding.medium : radius
                        topRightRadius: index === 0 ? Tokens.rounding.medium : radius
                        bottomLeftRadius: index === repeater?.count - 1 ? Tokens.rounding.medium : radius
                        bottomRightRadius: index === repeater?.count - 1 ? Tokens.rounding.medium : radius

                        color: Qt.alpha(Colours.palette.m3tertiaryContainer, active ? 1 : 0)

                        Behavior on radius {
                            Anim {}
                        }

                        RowLayout {
                            id: menuOptionRow

                            anchors.fill: parent
                            anchors.margins: Tokens.padding.medium
                            spacing: Tokens.spacing.small

                            MaterialIcon {
                                Layout.alignment: Qt.AlignVCenter
                                text: item.modelData?.icon ?? ""
                                color: item.active ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurfaceVariant
                            }

                            StyledText {
                                Layout.alignment: Qt.AlignVCenter
                                Layout.fillWidth: true
                                text: item.modelData?.text ?? ""
                                color: item.active ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurface
                            }

                            Loader {
                                asynchronous: true
                                Layout.alignment: Qt.AlignVCenter
                                active: item.modelData?.trailingIcon.length > 0
                                visible: active

                                sourceComponent: MaterialIcon {
                                    text: item.modelData.trailingIcon
                                    color: item.active ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurfaceVariant
                                }
                            }
                        }

                        StateLayer {
                            id: stateLayerVisual

                            z: 1
                            topLeftRadius: parent.topLeftRadius
                            topRightRadius: parent.topRightRadius
                            bottomLeftRadius: parent.bottomLeftRadius
                            bottomRightRadius: parent.bottomRightRadius

                            color: item.active ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurface
                            disabled: true
                            manualHoverOverride: clickArea.containsMouse
                            manualPressOverride: clickArea.pressed
                        }

                        // Empty hit target above icon/text — no children that can steal events
                        MouseArea {
                            id: clickArea

                            anchors.fill: parent
                            z: 2
                            enabled: root.expanded
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: e => stateLayerVisual.press(e.x, e.y)
                            onClicked: {
                                const selected = item.modelData;
                                root.itemSelected(selected);
                                root.active = selected;
                                // Invoke action before closing — collapsing first lets the
                                // click fall through to widgets underneath (e.g. SplitButton
                                // re-firing the same action, which toggles record off).
                                selected.clicked();
                                Qt.callLater(() => {
                                    root.expanded = false;
                                });
                            }
                        }
                    }
                }
            }
        }
    }
}
