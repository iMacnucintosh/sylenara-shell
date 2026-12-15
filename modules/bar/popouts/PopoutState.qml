import QtQuick
import qs.services

QtObject {
    property string currentName
    property bool hasCurrent
    // Target activity for the bar-side activity context popout.
    property string activityMenuId
    // The window whose preview is shown (hovering its app icon in the bar)
    property var previewToplevel: null
    // Every window of that app on that monitor and desktop (the icon stands for all of them)
    property var previewToplevels: []
    // Address of the window the detached window details show (the arrow of a window preview); "" = the active window
    property string detailsAddress
    // A password/OTP/settings dialog is open and must survive hover-away. Requires
    // hasCurrent: several close paths (e.g. update started → UpdatesPassword) hide the
    // popout with hasCurrent = false and leave currentName untouched; without this the
    // stale name kept sticky true forever and no bar popout opened until a shell restart.
    readonly property bool sticky: hasCurrent && (currentName === "updatesPassword" || currentName === "wirelesspassword" || Extensions.popouts.some(p => p.dialog && p.name === currentName))

    signal detachRequested(mode: string)
}
