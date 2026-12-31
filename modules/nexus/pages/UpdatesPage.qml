pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Sylenara.Config
import Sylenara.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import "../../../utils/scripts/updategroups.js" as UpdateGroups

PageBase {
    id: root

    title: Tr.tr("Updates")

    // Updates.entries by category; collapsed: category key → true while folded
    readonly property var groups: UpdateGroups.categorize(Updates.entries)
    property var collapsed: ({})

    function toggleCategory(key: string): void {
        const next = Object.assign({}, root.collapsed);
        next[key] = !next[key];
        root.collapsed = next;
    }

    function categoryName(key: string): string {
        switch (key) {
        case "sylenara":
            return "Sylenara";
        case "system":
            return Tr.trCtx("System", "updates category");
        case "apps":
            return Tr.trCtx("Apps", "updates category");
        case "aur":
            return "AUR";
        case "flatpak":
            return "Flatpak";
        }
        return key;
    }

    function categoryIcon(key: string): string {
        return key === "system" ? "memory" : key === "flatpak" ? "deployed_code" : "apps";
    }

    function kindName(kind: string): string {
        switch (kind) {
        case "major":
            return Tr.trCtx("Major version", "kind of update");
        case "minor":
            return Tr.trCtx("New version", "kind of update");
        case "patch":
            return Tr.trCtx("Fix", "kind of update");
        case "rebuild":
            return Tr.trCtx("Rebuild only", "kind of update");
        case "new":
            return Tr.trCtx("New", "update list");
        }
        return "";
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.padding.large
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        // Toolbar
        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            implicitHeight: toolbar.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: toolbar

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                IconButton {
                    icon: Updates.busy ? "stop" : "autorenew"
                    tooltip: Updates.busy ? Tr.tr("Stop") : Tr.tr("Check for updates")
                    type: IconButton.Tonal
                    isRound: true
                    enabled: !Updates.installing
                    onClicked: Updates.busy ? Updates.stop() : Updates.refresh()
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: Updates.statusMessage || Tr.tr("System updates")
                        font: Tokens.font.body.small
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: !Updates.error && !Updates.busy && Updates.lastChecked > 0
                        text: Tr.tr("Checked at %1").arg(Qt.formatDateTime(new Date(Updates.lastChecked), Units.twelveHourClock ? "h:mm AP" : "HH:mm"))
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: !!Updates.error
                        text: Updates.error
                        color: Colours.palette.m3error
                        font: Tokens.font.label.small
                        elide: Text.ElideRight
                    }
                }

                IconTextButton {
                    visible: Updates.hasUpdates || Updates.installing
                    icon: Updates.installing ? "stop" : "install_desktop"
                    text: Updates.installing ? Tr.trCtx("Cancel", "button") : Tr.tr("Update")
                    type: IconTextButton.Tonal
                    isRound: true
                    shapeMorph: true
                    enabled: !Updates.busy
                    onClicked: {
                        if (Updates.installing) {
                            Updates.stopInstall();
                            return;
                        }
                        Updates.requestUpdateSystem("logged");
                        nexusPwField.text = "";
                        Qt.callLater(() => nexusPwField.forceActiveFocus());
                    }
                }

                IconButton {
                    icon: "settings"
                    tooltip: Tr.tr("Settings")
                    type: IconButton.Text
                    isRound: true
                    onClicked: root.nState.openSubPage(1)
                }
            }
        }

        // A new release of Sylenara, with its notes
        ConnectedRect {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            visible: SylenaraUpdates.hasUpdate && !!(SylenaraUpdates.shell ?? SylenaraUpdates.updates[0] ?? {}).notes
            first: true
            last: true
            implicitHeight: sylCol.implicitHeight + Tokens.padding.medium * 2

            ColumnLayout {
                id: sylCol

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.medium

                    SylenaraOrb {
                        orbSize: Math.round(Tokens.font.icon.medium.pointSize * 1.4)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: Tr.tr("Sylenara %1 is available").arg(SylenaraUpdates.version)
                            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: SylenaraUpdates.updates.map(u => `${u.name} ${u.installed} → ${u.latest}`).join(" · ")
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: (SylenaraUpdates.shell ?? SylenaraUpdates.updates[0] ?? {}).notes ?? ""
                    textFormat: Text.MarkdownText
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.WordWrap
                }
            }
        }

        // The password for an update (the whole system or one row) and the warning before updating one package
        // alone: a dialog over the page, wherever the list is scrolled
        MouseArea {
            id: dialogBackdrop

            readonly property bool askPassword: Updates.awaitingPassword && Updates.pendingMode === "logged"
            readonly property var target: Updates.singleTarget

            parent: root.flickable
            anchors.fill: parent
            z: 10
            visible: askPassword || Updates.showSingleWarning
            enabled: visible

            function close(): void {
                if (askPassword)
                    Updates.cancelPassword();
                Updates.showSingleWarning = false;
                nexusPwField.text = "";
            }

            function submit(): void {
                if (!nexusPwField.text.length || Updates.installing)
                    return;
                Updates.confirmPassword(nexusPwField.text);
                nexusPwField.text = "";
            }

            onClicked: close()
            onAskPasswordChanged: {
                nexusPwField.text = "";
                if (askPassword)
                    Qt.callLater(() => nexusPwField.forceActiveFocus());
            }

            Connections {
                target: Updates

                function onAuthErrorChanged(): void {
                    if (dialogBackdrop.askPassword && Updates.authError.length)
                        Qt.callLater(() => nexusPwField.forceActiveFocus());
                }
            }

            StyledRect {
                anchors.fill: parent
                color: Colours.palette.m3scrim
                opacity: 0.32
            }

            StyledRect {
                anchors.centerIn: parent
                width: Math.min(parent.width - Tokens.padding.extraLarge * 2, 420)
                radius: Tokens.rounding.extraLarge
                color: Colours.palette.m3surfaceContainerHigh
                implicitHeight: dialogCol.implicitHeight + Tokens.padding.extraLarge * 2

                MouseArea {
                    anchors.fill: parent
                }

                ColumnLayout {
                    id: dialogCol

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Tokens.padding.extraLarge
                    spacing: Tokens.spacing.medium

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: dialogBackdrop.askPassword ? "lock" : "warning"
                        color: dialogBackdrop.askPassword ? Colours.palette.m3secondary : Colours.palette.m3error
                        fontStyle: Tokens.font.icon.large
                    }

                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: !dialogBackdrop.askPassword ? Tr.tr("Update a single package?") : dialogBackdrop.target ? Tr.tr("Update %1").arg(dialogBackdrop.target.name) : Tr.tr("Authenticate")
                        font: Tokens.font.title.small
                        wrapMode: Text.WordWrap
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: !dialogBackdrop.askPassword ? Tr.tr("Updating single packages is blocked by default due to high risk of system breakage. Enable it in settings?") : dialogBackdrop.target ? Tr.tr("Enter your password to update %1.").arg(dialogBackdrop.target.name) : Tr.tr("Enter your password to start the system update.")
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.medium
                        wrapMode: Text.WordWrap
                    }

                    StyledTextField {
                        id: nexusPwField

                        Layout.fillWidth: true
                        visible: dialogBackdrop.askPassword
                        placeholderText: Tr.tr("Password")
                        echoMode: TextInput.Password
                        enabled: !Updates.installing
                        Keys.onReturnPressed: dialogBackdrop.submit()
                        Keys.onEnterPressed: dialogBackdrop.submit()
                        Keys.onEscapePressed: dialogBackdrop.close()
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: dialogBackdrop.askPassword && Updates.authError.length > 0
                        text: Updates.authError
                        color: Colours.palette.m3error
                        font: Tokens.font.body.small
                        wrapMode: Text.WordWrap
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        Item {
                            Layout.fillWidth: true
                        }

                        IconTextButton {
                            text: Tr.trCtx("Cancel", "button")
                            type: IconTextButton.Text
                            isRound: true
                            shapeMorph: true
                            enabled: !Updates.installing
                            onClicked: dialogBackdrop.close()
                        }

                        IconTextButton {
                            visible: dialogBackdrop.askPassword
                            text: Tr.tr("Update")
                            type: IconTextButton.Tonal
                            isRound: true
                            shapeMorph: true
                            enabled: nexusPwField.text.length > 0 && !Updates.installing
                            onClicked: dialogBackdrop.submit()
                        }

                        IconTextButton {
                            visible: !dialogBackdrop.askPassword
                            text: Tr.trCtx("Enable", "button")
                            type: IconTextButton.Tonal
                            isRound: true
                            shapeMorph: true
                            onClicked: {
                                GlobalConfig.utilities.updates.allowSingleModification = true;
                                Updates.showSingleWarning = false;
                            }
                        }
                    }
                }
            }
        }

        // Summary of what is waiting
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            visible: Updates.hasUpdates || Updates.busy
            spacing: Tokens.spacing.small

            SectionHeader {
                Layout.fillWidth: true
                text: Tr.tr("Available")
            }

            UpdateChip {
                visible: root.groups.some(g => g.restart)
                icon: "restart_alt"
                text: Tr.tr("Requires a restart")
                tone: UpdateChip.Tertiary
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            visible: !Updates.busy && !Updates.hasUpdates
            text: Tr.tr("No updates available.")
            color: Colours.palette.m3outline
            font: Tokens.font.body.medium
            horizontalAlignment: Text.AlignHCenter
        }

        // One section per category, with packages of one family folded into a row
        Repeater {
            model: root.groups

            ColumnLayout {
                id: catCol

                required property var modelData
                required property int index

                readonly property bool open: !root.collapsed[modelData.key]

                Layout.fillWidth: true
                Layout.topMargin: index > 0 ? Tokens.spacing.medium : 0
                spacing: Tokens.spacing.extraSmall / 2

                ConnectedRect {
                    Layout.fillWidth: true
                    first: true
                    last: !catCol.open
                    implicitHeight: catHead.implicitHeight + Tokens.padding.medium * 2

                    StateLayer {
                        topLeftRadius: parent.topLeftRadius
                        topRightRadius: parent.topRightRadius
                        bottomLeftRadius: parent.bottomLeftRadius
                        bottomRightRadius: parent.bottomRightRadius
                        onClicked: root.toggleCategory(catCol.modelData.key)
                    }

                    RowLayout {
                        id: catHead

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Tokens.padding.largeIncreased
                        anchors.rightMargin: Tokens.padding.largeIncreased
                        spacing: Tokens.spacing.medium

                        Item {
                            Layout.preferredWidth: Tokens.font.icon.medium.pointSize * 1.6
                            Layout.preferredHeight: Tokens.font.icon.medium.pointSize * 1.6

                            SylenaraOrb {
                                anchors.centerIn: parent
                                visible: catCol.modelData.key === "sylenara"
                                orbSize: Math.round(Tokens.font.icon.medium.pointSize * 1.1)
                            }

                            StyledText {
                                anchors.centerIn: parent
                                visible: catCol.modelData.key === "aur"
                                text: "👽"
                                font.family: "Noto Color Emoji"
                                font.pixelSize: Math.round(Tokens.font.icon.medium.pointSize * 1.35)
                            }

                            MaterialIcon {
                                anchors.centerIn: parent
                                visible: catCol.modelData.key !== "sylenara" && catCol.modelData.key !== "aur"
                                text: root.categoryIcon(catCol.modelData.key)
                                color: Colours.palette.m3primary
                                fontStyle: Tokens.font.icon.medium
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: root.categoryName(catCol.modelData.key)
                                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: {
                                    const n = Tr.trN("%n update", "%n updates", catCol.modelData.count);
                                    const size = Updates.humanize(catCol.modelData.size);
                                    return size ? `${n}  ·  ${size}` : n;
                                }
                                color: Colours.palette.m3outline
                                font: Tokens.font.label.small
                                elide: Text.ElideRight
                            }
                        }

                        MaterialIcon {
                            visible: catCol.modelData.restart
                            text: "restart_alt"
                            color: Colours.palette.m3tertiary
                            fontStyle: Tokens.font.icon.small

                            HoverHandler {
                                id: catRestartHover
                            }

                            StyledToolTip {
                                text: Tr.tr("Requires a restart")
                                shown: catRestartHover.hovered
                            }
                        }

                        MaterialIcon {
                            text: catCol.open ? "expand_less" : "expand_more"
                            color: Colours.palette.m3onSurfaceVariant
                            fontStyle: Tokens.font.icon.medium
                        }
                    }
                }

                Repeater {
                    model: catCol.open ? catCol.modelData.rows : []

                    ConnectedRect {
                        id: pkgRow

                        required property var modelData
                        required property int index

                        readonly property var entry: modelData.members[0]
                        readonly property bool family: modelData.members.length > 1
                        readonly property bool updating: modelData.members.some(m => Updates.isUpdating(m))
                        property bool expanded

                        Layout.fillWidth: true
                        last: index === catCol.modelData.rows.length - 1
                        implicitHeight: pkgCol.implicitHeight + Tokens.padding.medium * 2

                        ColumnLayout {
                            id: pkgCol

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Tokens.padding.medium
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            spacing: Tokens.spacing.small

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: {
                                            if (pkgRow.family)
                                                return `${pkgRow.modelData.name}  ·  ${Tr.trN("%n package", "%n packages", pkgRow.modelData.members.length)}`;
                                            // A Flatpak's name is its whole ref (app/<id>/x86_64/stable): its id reads better
                                            return pkgRow.entry.source?.startsWith("FLATPAK") && pkgRow.entry.from ? pkgRow.entry.from : pkgRow.modelData.name;
                                        }
                                        font: Tokens.font.body.small
                                        elide: Text.ElideRight
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: {
                                            if (pkgRow.updating)
                                                return Tr.tr("Updating…");
                                            const e = pkgRow.entry;
                                            const src = e.source === "EXTENSION" ? Tr.tr("Extension") : "";
                                            const ver = e.isNew ? (e.to ? Tr.tr("New · %1").arg(e.to) : Tr.trCtx("New", "update list")) : e.source?.startsWith("FLATPAK") ? (e.to || "") : `${e.from ?? ""} → ${e.to ?? ""}`;
                                            return [src, ver].filter(t => t).join("  ·  ");
                                        }
                                        color: Colours.palette.m3outline
                                        font: Tokens.font.label.small
                                        elide: Text.ElideRight
                                    }
                                }

                                LoadingIndicator {
                                    visible: pkgRow.updating
                                    implicitSize: Tokens.font.icon.medium.pointSize * 1.8
                                }

                                MaterialIcon {
                                    visible: pkgRow.modelData.restart && !pkgRow.updating
                                    text: "restart_alt"
                                    color: Colours.palette.m3tertiary
                                    fontStyle: Tokens.font.icon.small

                                    HoverHandler {
                                        id: rowRestartHover
                                    }

                                    StyledToolTip {
                                        text: Tr.tr("Requires a restart")
                                        shown: rowRestartHover.hovered
                                    }
                                }

                                UpdateChip {
                                    visible: !!pkgRow.modelData.kind && !pkgRow.entry.isNew && !pkgRow.updating
                                    text: root.kindName(pkgRow.modelData.kind)
                                    tone: pkgRow.modelData.kind === "major" ? UpdateChip.Primary : UpdateChip.Neutral
                                }

                                IconButton {
                                    icon: pkgRow.expanded ? "expand_less" : "expand_more"
                                    tooltip: pkgRow.expanded ? Tr.tr("Hide details") : Tr.tr("Show details")
                                    type: IconButton.Text
                                    isRound: true
                                    onClicked: pkgRow.expanded = !pkgRow.expanded
                                }
                            }

                            // A family: each package with its version and its info
                            Repeater {
                                model: pkgRow.family && pkgRow.expanded ? pkgRow.modelData.members : []

                                RowLayout {
                                    id: memberRow

                                    required property var modelData

                                    Layout.fillWidth: true
                                    spacing: Tokens.spacing.small

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: memberRow.modelData.name
                                        color: Colours.palette.m3onSurfaceVariant
                                        font: Tokens.font.label.medium
                                        elide: Text.ElideRight
                                    }

                                    StyledText {
                                        text: Updates.humanize(Number(memberRow.modelData.size) || 0)
                                        color: Colours.palette.m3outline
                                        font: Tokens.font.label.small
                                    }

                                    IconButton {
                                        icon: "info"
                                        tooltip: Tr.tr("Info")
                                        type: IconButton.Text
                                        isRound: true
                                        onClicked: Updates.showPackageInfo(memberRow.modelData)
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: pkgRow.expanded && !pkgRow.family
                                spacing: Tokens.spacing.medium

                                UpdateDetails {
                                    Layout.fillWidth: true
                                    Layout.topMargin: Tokens.spacing.extraSmall
                                    entry: pkgRow.entry
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Tokens.spacing.extraSmall

                                    IconTextButton {
                                        visible: pkgRow.entry.source !== "EXTENSION"
                                        icon: "info"
                                        text: Tr.tr("Info")
                                        type: IconTextButton.Text
                                        onClicked: Updates.showPackageInfo(pkgRow.entry)
                                    }

                                    IconTextButton {
                                        icon: "download"
                                        text: Tr.tr("Update")
                                        type: IconTextButton.Text
                                        enabled: !Updates.installing && !Updates.busy
                                        onClicked: Updates.updatePackage(pkgRow.entry)
                                    }

                                    IconTextButton {
                                        // Sylenara and its extensions are removed elsewhere (Things), not from here
                                        visible: pkgRow.entry.source !== "SYLENARA" && pkgRow.entry.source !== "EXTENSION"
                                        icon: "delete"
                                        text: Tr.tr("Uninstall")
                                        type: IconTextButton.Text
                                        enabled: !Updates.installing
                                        onClicked: Updates.uninstallPackage(pkgRow.entry)
                                    }

                                    IconTextButton {
                                        visible: !!(pkgRow.entry.url)
                                        icon: "link"
                                        text: Tr.tr("URL")
                                        type: IconTextButton.Text
                                        onClicked: Updates.openPackageUrl(pkgRow.entry)
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Footer actions
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            spacing: Tokens.spacing.small

            IconTextButton {
                icon: "delete_sweep"
                text: Tr.tr("Clear orphans")
                type: IconTextButton.Text
                enabled: !Updates.installing
                onClicked: Updates.cleanupOrphans()
            }

            Item {
                Layout.fillWidth: true
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Tokens.spacing.medium
        }

        // Live update output
        ConnectedRect {
            Layout.fillWidth: true
            Layout.preferredHeight: 220
            visible: Updates.logVisible
            first: true
            last: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Output")
                        font: Tokens.font.title.small
                    }

                    IconButton {
                        visible: Updates.installing
                        icon: "stop"
                        tooltip: Tr.tr("Stop")
                        type: IconButton.Text
                        isRound: true
                        onClicked: Updates.stopInstall()
                    }

                    IconButton {
                        visible: !Updates.installing
                        icon: "close"
                        tooltip: Tr.tr("Close")
                        type: IconButton.Text
                        isRound: true
                        onClicked: Updates.logVisible = false
                    }
                }

                ListView {
                    id: logList

                    // Reassigning logLines resets the view to the top; keep pinned
                    // to the end unless the user scrolls up while reading.
                    property bool stickToEnd: true

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: Updates.logLines
                    boundsBehavior: Flickable.StopAtBounds

                    function scrollToLatest(): void {
                        if (!stickToEnd)
                            return;
                        Qt.callLater(() => {
                            if (stickToEnd)
                                logList.positionViewAtEnd();
                        });
                    }

                    delegate: StyledText {
                        required property string modelData
                        width: logList.width
                        text: modelData
                        font: Tokens.font.mono.small
                        color: Colours.palette.m3onSurfaceVariant
                        wrapMode: Text.WrapAnywhere
                    }

                    StyledScrollBar.vertical: StyledScrollBar {
                        flickable: logList
                    }

                    onMovementEnded: stickToEnd = atYEnd
                    onCountChanged: scrollToLatest()
                    onContentHeightChanged: scrollToLatest()

                    Connections {
                        target: Updates
                        function onLogLinesChanged(): void {
                            logList.scrollToLatest();
                        }
                        function onInstallingChanged(): void {
                            if (Updates.installing)
                                logList.stickToEnd = true;
                        }
                    }
                }
            }
        }
    }
}
