pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Sylenara.Config
import Sylenara.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.launcher.items
import qs.modules.launcher.services

// The launcher's results: apps, or (with the action prefix) actions, a calculation, schemes or variants. Scrolling,
// the selection and the pointer live in ScrollingList; this adds the modes, their rows and what a click does.
ScrollingList {
    id: root

    required property SearchBar search
    required property ScreenState screenState

    property string displayText

    readonly property string requestedState: stateForText(search.text)
    readonly property string displayState: stateForText(displayText)

    // One menu for every app row
    property DesktopEntry menuEntry
    property Item menuRow

    function syncDisplayText(): void {
        if (screenState.launcher && requestedState === displayState)
            displayText = search.text;
    }

    function stateForText(text: string): string {
        const prefix = GlobalConfig.launcher.actionPrefix;
        if (text.startsWith(prefix)) {
            for (const action of ["calc", "scheme", "variant"])
                if (text.startsWith(`${prefix}${action} `))
                    return action;

            return "actions";
        }

        return "apps";
    }

    function resultsForText(text: string): var {
        switch (stateForText(text)) {
        case "actions":
            return Actions.query(text);
        case "calc":
            return [0];
        case "scheme":
            return Schemes.query(text);
        case "variant":
            return M3Variants.query(text);
        default:
            return Apps.search(text);
        }
    }

    function openAppMenu(row: Item, entry: DesktopEntry): void {
        menuRow = row;
        menuEntry = entry;
        appMenu.expanded = true;
    }

    rowHeight: Tokens.sizes.launcher.itemHeight
    // The calculation row has buttons of its own
    pointerEnabled: state !== "calc"
    implicitHeight: rowHeight * Math.min(Config.launcher.maxShown, count)

    model: ScriptModel {
        values: root.resultsForText(root.displayText)
        onValuesChanged: root.reset()
    }

    onRowClicked: (index, button) => {
        const row = itemAtIndex(index);
        if (!row)
            return;
        if (state === "apps") {
            if (button === Qt.RightButton) {
                openAppMenu(row, row.modelData);
            } else {
                Apps.launch(row.modelData);
                // A moment for the press to show before the launcher closes
                closeDelay.restart();
            }
        } else if (button === Qt.LeftButton) {
            row.modelData?.onClicked(root);
        }
    }

    onRowPressed: (index, x, y) => {
        ripple.y = originY + index * rowHeight;
        ripple.press(x, y);
    }

    Timer {
        id: closeDelay

        interval: 140
        onTriggered: root.screenState.launcher = false
    }

    // The press ripple, painted by the list over the pressed row (the rows take no pointer of their own)
    StateLayer {
        id: ripple

        parent: root.contentItem
        anchors.fill: undefined
        z: 1
        width: root.width
        height: root.rowHeight
        disabled: true
        stateOpacity: 0
        radius: Tokens.rounding.large
        manualPressOverride: root.pressedIndex >= 0
    }

    // Placed by index, not by the current row's item: rows are recycled, and all have the same height
    highlight: StyledRect {
        radius: Tokens.rounding.large
        color: Colours.palette.m3onSurface
        opacity: root.pressedIndex >= 0 && root.pressedIndex === root.currentIndex ? 0.12 : 0.08

        y: root.originY + Math.max(0, root.currentIndex) * root.rowHeight
        implicitWidth: root.width
        implicitHeight: root.rowHeight
        visible: root.currentIndex >= 0

        Behavior on y {
            enabled: !root.pointerActive

            Anim {
                type: Anim.StandardSmall
            }
        }
    }

    state: screenState.launcher ? requestedState : displayState

    onStateChanged: {
        if (state === "scheme" || state === "variant")
            Schemes.reload();
    }

    Component.onCompleted: displayText = search.text

    states: [
        State {
            name: "apps"

            PropertyChanges {
                root.delegate: appItem
            }
        },
        State {
            name: "actions"

            PropertyChanges {
                root.delegate: actionItem
            }
        },
        State {
            name: "calc"

            PropertyChanges {
                root.delegate: calcItem
            }
        },
        State {
            name: "scheme"

            PropertyChanges {
                root.delegate: schemeItem
            }
        },
        State {
            name: "variant"

            PropertyChanges {
                root.delegate: variantItem
            }
        }
    ]

    // Between modes the list fades out, swaps its rows and fades back in
    transitions: Transition {
        SequentialAnimation {
            ParallelAnimation {
                Anim {
                    target: root
                    property: "opacity"
                    from: 1
                    to: 0
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardAccel
                }
                Anim {
                    target: root
                    property: "scale"
                    from: 1
                    to: 0.9
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardAccel
                }
            }
            PropertyAction {
                target: root
                property: "delegate"
                value: null
            }
            ScriptAction {
                script: root.displayText = root.search.text
            }
            PropertyAction {
                target: root
                property: "delegate"
            }
            ParallelAnimation {
                Anim {
                    target: root
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardDecel
                }
                Anim {
                    target: root
                    property: "scale"
                    from: 0.9
                    to: 1
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardDecel
                }
            }
        }
    }

    StyledScrollBar.vertical: StyledScrollBar {
        flickable: root
        // Flickable's own moving flag never turns on with the list's own scrolling
        shouldBeActive: root.scrolling || hovered
    }

    Menu {
        id: appMenu

        attachTo: root.menuRow ?? root
        attachSideX: Menu.Left
        attachSideY: Menu.Bottom
        thisSideX: Menu.Left
        thisSideY: Menu.Top
        marginX: Tokens.padding.medium
        marginY: Tokens.padding.extraSmall

        items: [
            MenuItem {
                icon: "edit"
                text: Tr.tr("Edit application…")
                onClicked: Apps.requestEdit(root.menuEntry)
            },
            MenuItem {
                icon: Apps.isFavourite(root.menuEntry?.id ?? "") ? "star" : "star_outline"
                text: Apps.isFavourite(root.menuEntry?.id ?? "") ? Tr.tr("Remove from favourites") : Tr.tr("Add to favourites")
                onClicked: Apps.toggleFavourite(root.menuEntry.id)
            },
            MenuItem {
                icon: "visibility_off"
                text: Tr.tr("Hide from launcher")
                onClicked: Apps.hideFromLauncher(root.menuEntry.id)
            },
            MenuItem {
                icon: "restart_alt"
                text: Tr.tr("Reset customization")
                onClicked: Apps.resetDesktopOverride(root.menuEntry.id)
            }
        ]
    }

    Component {
        id: appItem

        AppItem {}
    }

    Component {
        id: actionItem

        ActionItem {
            list: root
        }
    }

    Component {
        id: calcItem

        CalcItem {
            list: root
        }
    }

    Component {
        id: schemeItem

        SchemeItem {
            list: root
        }
    }

    Component {
        id: variantItem

        VariantItem {
            list: root
        }
    }

    Connections {
        function onTextChanged() {
            root.syncDisplayText();
        }

        target: root.search
    }

    Connections {
        function onLauncherChanged() {
            root.syncDisplayText();
        }

        target: root.screenState
    }
}
