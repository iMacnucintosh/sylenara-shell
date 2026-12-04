pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Sylenara
import Sylenara.Config
import Sylenara.I18n
import qs.components
import qs.services
import "math.js" as MathExpr

// The result of a sum typed in the launcher's search (3*3, 10/3, 2^10, 15%…), in place of the list. Enter or a click
// copies it and closes the launcher. Qalculate does the maths, off the main thread.
Item {
    id: root

    required property string text
    required property ScreenState screenState

    // The search as an expression Qalculate reads, or "" when it is not a sum (math.js)
    readonly property string expression: MathExpr.expression(text)
    readonly property bool active: expression.length > 0

    // Qalculate answers "<what it read> = <result>", or with a message (division by zero, a stray operator…)
    readonly property bool ok: Qalculator.result.length > 0 && Qalculator.result.endsWith(` = ${Qalculator.rawResult}`)
    readonly property string shownExpression: MathExpr.pretty(ok ? Qalculator.result.slice(0, -(Qalculator.rawResult.length + 3)) : expression)
    property bool copied

    function copy(): void {
        if (!ok || copied)
            return;
        Quickshell.execDetached(["wl-copy", Qalculator.rawResult]);
        copied = true;
        closeDelay.restart();
    }

    // The expression itself, not active: that binding may not have caught up yet when this runs
    onExpressionChanged: {
        copied = false;
        if (expression.length > 0)
            Qalculator.evalAsync(expression);
    }

    implicitHeight: active ? card.implicitHeight : 0
    visible: active || card.opacity > 0

    Timer {
        id: closeDelay

        // Long enough to see the tick
        interval: 450
        onTriggered: {
            root.screenState.launcher = false;
            root.copied = false;
        }
    }

    StyledRect {
        id: card

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        implicitHeight: content.implicitHeight + Tokens.padding.large * 2
        radius: Tokens.rounding.large
        color: Colours.layer(Colours.palette.m3surfaceContainerHigh, 2)

        opacity: root.active ? 1 : 0
        scale: root.active ? 1 : 0.95

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {
                type: Anim.FastSpatial
            }
        }

        StateLayer {
            radius: parent.radius
            disabled: !root.ok
            onClicked: root.copy()
        }

        RowLayout {
            id: content

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.large

            // The calculator, or a tick once copied
            StyledRect {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: implicitHeight
                implicitHeight: Tokens.sizes.launcher.itemHeight
                radius: root.copied ? Tokens.rounding.full : Tokens.rounding.large
                color: root.copied ? Colours.palette.m3primary : Colours.palette.m3primaryContainer

                MaterialIcon {
                    anchors.centerIn: parent
                    text: root.copied ? "check" : "calculate"
                    color: root.copied ? Colours.palette.m3onPrimary : Colours.palette.m3onPrimaryContainer
                    fontStyle: Tokens.font.icon.extraLarge
                }

                Behavior on radius {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                Behavior on color {
                    CAnim {}
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: root.shownExpression
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.medium
                    elide: Text.ElideLeft
                }

                StyledText {
                    Layout.fillWidth: true
                    // A message from Qalculate (division by zero…) is shown as it comes, in its language
                    text: root.ok ? `= ${Qalculator.rawResult}` : (Qalculator.busy ? "" : Qalculator.rawResult)
                    color: root.ok ? Colours.palette.m3primary : Colours.palette.m3outline
                    font: root.ok ? Tokens.font.headline.medium : Tokens.font.body.medium
                    elide: Text.ElideRight
                }
            }

            // What Enter does
            StyledText {
                Layout.alignment: Qt.AlignVCenter
                visible: root.ok
                text: root.copied ? Tr.tr("Copied") : Tr.tr("Enter to copy")
                color: Colours.palette.m3outline
                font: Tokens.font.label.medium
            }
        }
    }
}
