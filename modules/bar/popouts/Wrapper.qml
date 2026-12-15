pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Sylenara.Config
import qs.components
import qs.services
import qs.modules.nexus
import qs.modules.windowinfo

Item {
    id: root

    required property ShellScreen screen
    required property real offsetScale

    readonly property alias content: content
    readonly property alias winfo: winfo
    readonly property alias nexus: nexus

    readonly property real nonAnimWidth: children.find(c => c.shouldBeActive)?.implicitWidth ?? content.implicitWidth
    readonly property real nonAnimHeight: children.find(c => c.shouldBeActive)?.implicitHeight ?? content.implicitHeight
    readonly property Item current: (content.item as Content)?.current ?? null
    readonly property bool isDetached: detachedMode.length > 0

    property alias currentName: popoutState.currentName
    property alias hasCurrent: popoutState.hasCurrent
    property alias activityMenuId: popoutState.activityMenuId
    property alias previewToplevel: popoutState.previewToplevel
    property alias previewToplevels: popoutState.previewToplevels
    property alias detailsAddress: popoutState.detailsAddress
    // That window while it exists (a closed one, killed from its details, closes them)
    readonly property var detailsToplevel: detailsAddress ? Hypr.toplevels.values.find(t => t.address === detailsAddress) ?? null : null
    onDetailsToplevelChanged: {
        if (detailsAddress && !detailsToplevel && detachedMode === "winfo")
            close();
    }
    readonly property alias sticky: popoutState.sticky
    property real currentCenter

    property string detachedMode
    property string queuedMode

    // Dummy object so Tokens attached prop resolves to global config
    // Anim configs are not per-monitor
    readonly property QtObject dummy: QtObject {}
    property int animLength: dummy.Tokens.anim.durations.expressiveDefaultSpatial
    property var animCurve: dummy.Tokens.anim.expressiveDefaultSpatial // The easingCurve type is Qt 6.11+ so we gotta use var for now

    function setAnims(detach: bool): void {
        const type = `expressive${detach ? "Slow" : "Default"}Spatial`;
        animLength = dummy.Tokens.anim.durations[type];
        animCurve = dummy.Tokens.anim[type];
    }

    function detach(mode: string): void {
        setAnims(true);
        if (mode === "winfo") {
            detachedMode = mode;
        } else {
            queuedMode = mode;
            detachedMode = "any";
        }
        setAnims(false);
        focus = true;
    }

    function close(): void {
        hasCurrent = false;
        detachedMode = "";
        detailsAddress = "";
    }

    implicitWidth: nonAnimWidth
    implicitHeight: nonAnimHeight

    focus: hasCurrent
    Keys.onEscapePressed: {
        // Forward escape to password / OTP popout if active, otherwise close
        if (currentName === "wirelesspassword" && content.item) {
            const passwordPopout = (content.item as Content)?.children.find(c => c.name === "wirelesspassword");
            if (passwordPopout && passwordPopout.item) {
                passwordPopout.item.closeDialog();
                return;
            }
        }
        // Dialogs of extensions (e.g. the VPN's OTP / settings): same forwarding
        if (isExtensionDialog && content.item) {
            const extPopout = (content.item as Content)?.children.find(c => c.name === currentName);
            if (extPopout && extPopout.item) {
                extPopout.item.closeDialog();
                return;
            }
        }
        if (currentName === "updatesPassword" && content.item) {
            const updatesPw = (content.item as Content)?.children.find(c => c.name === "updatesPassword");
            if (updatesPw && updatesPw.item) {
                updatesPw.item.closeDialog();
                return;
            }
        }
        close();
    }

    Keys.onPressed: event => {
        // Don't intercept keys when password/OTP/settings popout is active - let it handle them
        if (currentName === "wirelesspassword" || isExtensionDialog || currentName === "updatesPassword") {
            event.accepted = false;
        }
    }

    PopoutState {
        id: popoutState

        onDetachRequested: mode => root.detach(mode)
    }

    // The current popout is a dialog contributed by an extension (needs the keyboard)
    readonly property bool isExtensionDialog: hasCurrent && Extensions.popouts.some(p => p.dialog && p.name === currentName)

    readonly property bool needsKeyboard: root.isDetached || (root.hasCurrent && (root.currentName === "wirelesspassword" || root.isExtensionDialog || root.currentName === "updatesPassword" || root.currentName === "clock"))
    readonly property bool exclusiveKeyboard: root.hasCurrent && root.currentName === "updatesPassword"

    HyprlandFocusGrab {
        active: root.isDetached
        windows: [QsWindow.window]
        onCleared: root.close()
    }

    Binding {
        when: root.needsKeyboard

        target: QsWindow.window
        property: "WlrLayershell.keyboardFocus"
        value: root.exclusiveKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    }

    Comp {
        id: content

        shouldBeActive: root.hasCurrent && !root.detachedMode
        anchors.fill: parent

        sourceComponent: Content {
            popouts: popoutState
            screen: root.screen
        }
    }

    Comp {
        id: winfo

        shouldBeActive: root.detachedMode === "winfo"
        anchors.centerIn: parent

        sourceComponent: WindowInfo {
            screen: root.screen
            // The window picked in a preview, otherwise the active one
            client: root.detailsAddress ? root.detailsToplevel : Hypr.activeToplevel
        }
    }

    Comp {
        id: nexus

        shouldBeActive: root.detachedMode === "any"
        anchors.centerIn: parent

        sourceComponent: ClipRect {
            radius: Tokens.rounding.extraLarge
            implicitWidth: nexusInner.implicitWidth
            implicitHeight: nexusInner.implicitHeight

            Nexus {
                id: nexusInner

                anchors.fill: parent
                nState.screen: root.screen
                nState.animatingContainer: nexus.opacity < 1
                nState.currentPageIdx: Math.max(0, PageRegistry.idxOf(root.queuedMode))
                onClose: root.close()
            }
        }
    }

    Behavior on implicitWidth {
        Anim {
            duration: root.animLength
            easing: root.animCurve
        }
    }

    Behavior on implicitHeight {
        enabled: root.offsetScale < 1

        Anim {
            duration: root.animLength
            easing: root.animCurve
        }
    }

    component Comp: Loader {
        id: comp

        property bool shouldBeActive

        active: false
        opacity: 0

        // Makes the loader load on the same frame shouldBeActive becomes true, which ensures size is set
        states: State {
            name: "active"
            when: comp.shouldBeActive

            PropertyChanges {
                comp.opacity: 1
                comp.active: true
            }
        }

        transitions: [
            Transition {
                from: ""
                to: "active"

                SequentialAnimation {
                    PropertyAction {
                        property: "active"
                    }
                    Anim {
                        type: Anim.DefaultEffects
                        property: "opacity"
                    }
                }
            },
            Transition {
                from: "active"
                to: ""

                SequentialAnimation {
                    Anim {
                        type: Anim.DefaultEffects
                        property: "opacity"
                    }
                    PropertyAction {
                        property: "active"
                    }
                }
            }
        ]
    }
}
