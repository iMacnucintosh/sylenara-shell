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

// The launcher's results: apps (and, for a search, the commands whose name matches it, after them), or with the
// action prefix only the commands or a calculation. Scrolling,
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
            if (text.startsWith(`${prefix}calc `))
                return "calc";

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
        default:
            {
                const apps = Apps.search(text);
                // Commands only for a plain search, not with nothing typed or with the special prefix (@)
                if (!text.trim() || text.startsWith(GlobalConfig.launcher.specialPrefix))
                    return apps;
                return [...apps, ...Actions.matchingWords(text)];
            }
        }
    }

    // What a click or Enter does with a row: open the app or run the command (right button: the app's menu). Enter
    // comes with no button.
    function activate(index: int, button: int): void {
        if (state === "calc") {
            itemAtIndex(0)?.onClicked();
            return;
        }
        const row = itemAtIndex(index);
        const data = row?.modelData;
        if (!data)
            return;
        if (data.isLauncherAction) {
            if (button !== Qt.RightButton)
                data.onClicked(root);
        } else if (button === Qt.RightButton) {
            openAppMenu(row, data);
        } else {
            Apps.launch(data);
            // After a click, a moment for the press to show before the launcher closes
            if (button === Qt.NoButton)
                screenState.launcher = false;
            else
                closeDelay.restart();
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

    onRowClicked: (index, button) => activate(index, button)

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

    Component.onCompleted: displayText = search.text

    states: [
        State {
            name: "apps"

            PropertyChanges {
                root.delegate: resultItem
            }
        },
        State {
            name: "actions"

            PropertyChanges {
                root.delegate: resultItem
            }
        },
        State {
            name: "calc"

            PropertyChanges {
                root.delegate: calcItem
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
        id: resultItem

        ResultItem {}
    }

    Component {
        id: calcItem

        CalcItem {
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
