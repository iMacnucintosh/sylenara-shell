pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Window
import Quickshell
import Sylenara.Config
import qs.components
import qs.components.widgets
import qs.services

// A screen in miniature for an activity (Settings → Activities): its wallpaper at the screen's proportions,
// its desktop effect moving on it, and an example of the shell over it in that activity's colours (a side
// bar, larger than the real one so it reads, and a floating Seeker window). The colours of an activity that
// is not the current one are worked out without applying them (ActivityLooks). Nothing here is text: the
// window and the bar only show shapes and icons.
Item {
    id: root

    required property string activityId
    property string wallpaper
    // Activities.desktopEffectFor(): { effect, intensity, lightning }
    property var effect: null
    property bool transparent: false

    readonly property real aspect: Screen.height > 0 ? Screen.width / Screen.height : 16 / 9
    // One percent of the width: everything in the example is measured in it
    readonly property real u: width / 100
    readonly property var pal: ActivityLooks.paletteFor(activityId)
    readonly property real surfaceAlpha: transparent ? 0.8 : 1
    readonly property var activity: Activities.activityById(activityId)

    function c(name: string, alpha: real): color {
        if (!root.pal)
            return "transparent";
        const col = Qt.tint(root.pal.colour(name), "transparent");
        return alpha >= 0 ? Qt.alpha(col, alpha * col.a) : col;
    }

    function px(size: real): font {
        return Tokens.font.icon.builders.small.size(Math.max(1, Math.round(size * 0.75))).build();
    }

    implicitHeight: Math.round(width / aspect)

    Component.onCompleted: ActivityLooks.users++
    Component.onDestruction: ActivityLooks.users--

    ClipRect {
        anchors.fill: parent
        radius: Tokens.rounding.large
        color: Colours.tPalette.m3surfaceContainer

        WallpaperImpl {
            id: wall

            anchors.fill: parent
            source: root.wallpaper || Wallpapers.fallback
        }

        WeatherLayer {
            anchors.fill: parent
            source: wall
            mode: Activities.desktopEffects[root.effect?.effect ?? ""] ?? 0
            intensity: root.effect?.intensity ?? 0.2
            lightning: root.effect?.lightning ?? 0.3
            running: root.visible && (root.QsWindow.window?.visible ?? false)
        }

        // The shell, as an example in the activity's colours
        Item {
            id: shell

            anchors.fill: parent
            opacity: root.pal ? 1 : 0

            Behavior on opacity {
                Anim {}
            }

            // The frame around the screen, its inner corners rounded (the outer ones are the preview's)
            Rectangle {
                readonly property real b: root.u * 0.7
                readonly property real r: root.u * 2

                anchors.fill: parent
                anchors.margins: -r
                anchors.leftMargin: -r + bar.width - b
                radius: 2 * r + b
                color: "transparent"
                border.width: b + r
                border.color: root.c("surface", root.surfaceAlpha)
            }

            // Side bar
            Rectangle {
                id: bar

                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: root.u * 7.5
                color: root.c("surface", root.surfaceAlpha)

                Column {
                    anchors.horizontalCenter: parent?.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: root.u * 1.4
                    spacing: root.u * 1.2

                    MaterialIcon {
                        anchors.horizontalCenter: parent?.horizontalCenter
                        text: "blur_on"
                        fill: 1
                        color: root.c("primary", -1)
                        fontStyle: root.px(root.u * 3.6)
                    }

                    // Activities, this one picked
                    Rectangle {
                        anchors.horizontalCenter: parent?.horizontalCenter
                        width: root.u * 5
                        height: acts.height + root.u * 1.2
                        radius: width / 2
                        color: root.c("surfaceContainer", root.surfaceAlpha)

                        Column {
                            id: acts

                            anchors.centerIn: parent
                            spacing: root.u * 0.5

                            Repeater {
                                model: Activities.mappedActivities

                                Rectangle {
                                    id: act

                                    required property var modelData
                                    readonly property bool here: modelData.id === root.activityId

                                    width: root.u * 3.8
                                    height: width
                                    radius: width / 2
                                    color: here ? root.c("primary", -1) : "transparent"

                                    MaterialIcon {
                                        anchors.centerIn: parent
                                        text: act.modelData.icon
                                        fill: act.here ? 1 : 0
                                        color: act.here ? root.c("onPrimary", -1) : root.c("onSurfaceVariant", -1)
                                        fontStyle: root.px(root.u * 2.3)
                                    }
                                }
                            }
                        }
                    }

                    // Its desktops, the first one active
                    Rectangle {
                        anchors.horizontalCenter: parent?.horizontalCenter
                        width: root.u * 5
                        height: desks.height + root.u * 1.6
                        radius: width / 2
                        color: root.c("surfaceContainer", root.surfaceAlpha)

                        Column {
                            id: desks

                            anchors.centerIn: parent
                            spacing: root.u * 0.7

                            Repeater {
                                model: Math.min(4, root.activity?.workspaceCount ?? 2)

                                Rectangle {
                                    required property int index

                                    anchors.horizontalCenter: parent?.horizontalCenter
                                    width: root.u * 1.3
                                    height: index === 0 ? root.u * 3.2 : width
                                    radius: width / 2
                                    color: index === 0 ? root.c("primary", -1) : root.c("outline", 0.8)
                                }
                            }
                        }
                    }
                }

                Column {
                    anchors.horizontalCenter: parent?.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: root.u * 1.4
                    spacing: root.u * 1.2

                    // The clock, hours over minutes
                    Column {
                        anchors.horizontalCenter: parent?.horizontalCenter
                        spacing: -root.u * 0.4

                        Repeater {
                            model: [Qt.formatTime(new Date(), "hh"), Qt.formatTime(new Date(), "mm")]

                            StyledText {
                                required property string modelData

                                anchors.horizontalCenter: parent?.horizontalCenter
                                text: modelData
                                color: root.c("secondary", -1)
                                font.pixelSize: Math.max(1, root.u * 2.2)
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    // Status icons
                    Rectangle {
                        anchors.horizontalCenter: parent?.horizontalCenter
                        width: root.u * 5
                        height: status.height + root.u * 1.6
                        radius: width / 2
                        color: root.c("surfaceContainer", root.surfaceAlpha)

                        Column {
                            id: status

                            anchors.centerIn: parent
                            spacing: root.u * 0.6

                            Repeater {
                                model: ["wifi", "bluetooth", "volume_up"]

                                MaterialIcon {
                                    required property string modelData

                                    anchors.horizontalCenter: parent?.horizontalCenter
                                    text: modelData
                                    color: root.c("onSurface", -1)
                                    fontStyle: root.px(root.u * 2.2)
                                }
                            }
                        }
                    }

                    MaterialIcon {
                        anchors.horizontalCenter: parent?.horizontalCenter
                        text: "power_settings_new"
                        color: root.c("error", -1)
                        fontStyle: root.px(root.u * 2.6)
                    }
                }
            }

            // A floating Seeker window
            Item {
                id: win

                x: root.u * 30
                y: parent.height * 0.17
                width: root.u * 58
                height: parent.height * 0.66

                RectangularShadow {
                    anchors.fill: parent
                    radius: frame.radius
                    blur: root.u * 2.5
                    offset.y: root.u * 0.5
                    color: Qt.alpha("black", 0.35)
                }

                ClipRect {
                    id: frame

                    anchors.fill: parent
                    radius: root.u * 2
                    color: root.c("surface", root.surfaceAlpha)

                    // Places
                    Rectangle {
                        id: rail

                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * 0.27
                        color: root.c("surfaceContainerLow", root.surfaceAlpha)

                        Column {
                            anchors.fill: parent
                            anchors.margins: root.u * 1.2
                            anchors.topMargin: root.u * 1.2
                            spacing: root.u * 0.6

                            Repeater {
                                model: ["home", "desktop_windows", "description", "download", "image", "music_note"]

                                Rectangle {
                                    id: place

                                    required property string modelData
                                    required property int index

                                    width: parent?.width ?? 0
                                    height: root.u * 3
                                    radius: height / 2
                                    color: index === 0 ? root.c("secondaryContainer", -1) : "transparent"

                                    MaterialIcon {
                                        id: placeIcon

                                        anchors.left: parent.left
                                        anchors.leftMargin: root.u * 0.9
                                        anchors.verticalCenter: parent?.verticalCenter
                                        text: place.modelData
                                        fill: place.index === 0 ? 1 : 0
                                        color: place.index === 0 ? root.c("onSecondaryContainer", -1) : root.c("onSurfaceVariant", -1)
                                        fontStyle: root.px(root.u * 1.8)
                                    }

                                    // Its name, as a line
                                    Rectangle {
                                        anchors.left: placeIcon.right
                                        anchors.leftMargin: root.u * 0.8
                                        anchors.verticalCenter: parent?.verticalCenter
                                        width: ((parent?.width ?? 0) - placeIcon.width - (root?.u ?? 0) * 3) * [0.7, 0.85, 0.6, 0.75, 0.55, 0.65][place.index]
                                        height: root.u * 0.6
                                        radius: height / 2
                                        color: place.index === 0 ? root.c("onSecondaryContainer", 0.7) : root.c("onSurfaceVariant", 0.45)
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        anchors.left: rail.right
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.margins: root.u * 1.6

                        // Toolbar, over the content only: back, forward, the path, refresh, view and the menu
                        Row {
                            id: toolbar

                            width: parent.width
                            spacing: root.u * 0.8

                            Repeater {
                                model: ["arrow_back", "arrow_forward"]

                                MaterialIcon {
                                    required property string modelData

                                    anchors.verticalCenter: parent?.verticalCenter
                                    text: modelData
                                    color: root.c("onSurfaceVariant", -1)
                                    fontStyle: root.px(root.u * 2)
                                }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent?.verticalCenter
                                width: toolbar.width - root.u * 17.6
                                height: root.u * 3.2
                                radius: height / 2
                                color: root.c("surfaceContainerHigh", root.surfaceAlpha)

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.leftMargin: root.u * 1.4
                                    anchors.verticalCenter: parent?.verticalCenter
                                    width: parent.width * 0.4
                                    height: root.u * 0.6
                                    radius: height / 2
                                    color: root.c("onSurface", 0.6)
                                }
                            }

                            Repeater {
                                model: ["refresh", "grid_view", "more_vert"]

                                MaterialIcon {
                                    required property string modelData

                                    anchors.verticalCenter: parent?.verticalCenter
                                    text: modelData
                                    color: root.c("onSurfaceVariant", -1)
                                    fontStyle: root.px(root.u * 2)
                                }
                            }
                        }

                        // Folders and files
                        Grid {
                            anchors.top: toolbar.bottom
                            anchors.topMargin: root.u * 2
                            anchors.horizontalCenter: parent?.horizontalCenter
                            columns: 4
                            columnSpacing: root.u * 1.2
                            rowSpacing: root.u * 1

                            Repeater {
                                model: ["folder", "folder", "folder", "folder", "image", "description", "folder", "movie"]

                                Rectangle {
                                    id: file

                                    required property string modelData
                                    required property int index

                                    width: root.u * 7
                                    height: root.u * 7.4
                                    radius: root.u * 1.2
                                    color: index === 1 ? root.c("primaryContainer", 0.9) : "transparent"

                                    MaterialIcon {
                                        anchors.horizontalCenter: parent?.horizontalCenter
                                        anchors.top: parent.top
                                        anchors.topMargin: root.u * 0.4
                                        text: file.modelData
                                        fill: 1
                                        color: file.modelData === "folder" ? root.c("primary", -1) : root.c("tertiary", -1)
                                        fontStyle: root.px(root.u * 4.6)
                                    }

                                    Rectangle {
                                        anchors.horizontalCenter: parent?.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: root.u * 0.9
                                        width: parent.width * [0.7, 0.55, 0.8, 0.6, 0.65, 0.75, 0.5, 0.6][file.index]
                                        height: root.u * 0.55
                                        radius: height / 2
                                        color: file.index === 1 ? root.c("onPrimaryContainer", 0.7) : root.c("onSurfaceVariant", 0.5)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
