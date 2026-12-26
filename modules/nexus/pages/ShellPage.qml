pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Sylenara.Components
import Sylenara.Config
import Sylenara.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property string principalId: "principal"

    // Curated Material Symbols for activity icons
    readonly property var activityIconOptions: [
        { id: "home", label: Tr.tr("Home") },
        { id: "apartment", label: Tr.tr("Apartment") },
        { id: "work", label: Tr.tr("Work") },
        { id: "work_outline", label: Tr.tr("Work outline") },
        { id: "sports_esports", label: Tr.tr("Games") },
        { id: "stadia_controller", label: Tr.tr("Controller") },
        { id: "school", label: Tr.tr("School") },
        { id: "menu_book", label: Tr.tr("Study") },
        { id: "code", label: Tr.tr("Code") },
        { id: "terminal", label: Tr.tr("Terminal") },
        { id: "brush", label: Tr.tr("Design") },
        { id: "palette", label: Tr.tr("Art") },
        { id: "music_note", label: Tr.tr("Music") },
        { id: "movie", label: Tr.tr("Movies") },
        { id: "photo_camera", label: Tr.tr("Photos") },
        { id: "chat", label: Tr.tr("Chat") },
        { id: "mail", label: Tr.tr("Mail") },
        { id: "public", label: Tr.tr("Web") },
        { id: "cloud", label: Tr.tr("Cloud") },
        { id: "science", label: Tr.tr("Science") },
        { id: "fitness_center", label: Tr.tr("Fitness") },
        { id: "restaurant", label: Tr.tr("Food") },
        { id: "coffee", label: Tr.tr("Coffee") },
        { id: "shopping_bag", label: Tr.tr("Shopping") },
        { id: "travel_explore", label: Tr.tr("Travel") },
        { id: "flight", label: Tr.tr("Flight") },
        { id: "favorite", label: Tr.tr("Favorite") },
        { id: "star", label: Tr.tr("Star") },
        { id: "bolt", label: Tr.tr("Bolt") },
        { id: "dark_mode", label: Tr.tr("Night") },
        { id: "light_mode", label: Tr.tr("Day") },
        { id: "dashboard", label: Tr.tr("Dashboard") },
        { id: "apps", label: Tr.tr("Apps") },
        { id: "layers", label: Tr.tr("Layers") },
        { id: "folder", label: Tr.tr("Folder") },
        { id: "person", label: Tr.tr("Person") },
        { id: "groups", label: Tr.tr("Groups") },
        { id: "settings", label: Tr.tr("Settings") }
    ]

    title: Tr.tr("Activities")

    function newActivityId(): string {
        return `activity-${Date.now().toString(36)}`;
    }

    function isPrincipal(item: var): bool {
        return (item?.id ?? "") === root.principalId;
    }

    function installedApps(): var {
        const apps = [...DesktopEntries.applications.values];
        apps.sort((a, b) => (a.name || "").localeCompare(b.name || ""));
        const out = [];
        const seen = {};
        for (let i = 0; i < apps.length; i++) {
            const a = apps[i];
            const cls = (a.startupClass || a.id || "").trim();
            if (!cls || seen[cls])
                continue;
            seen[cls] = true;
            out.push({
                id: cls,
                label: a.name ? `${a.name} (${cls})` : cls
            });
        }
        return out;
    }

    function appLabelForClass(classMatch: string): string {
        const cls = (classMatch || "").trim();
        if (!cls)
            return Tr.tr("Untitled rule");
        const apps = DesktopEntries.applications.values;
        for (let i = 0; i < apps.length; i++) {
            const a = apps[i];
            if ((a.startupClass || "") === cls || (a.id || "") === cls)
                return a.name || cls;
        }
        return cls;
    }

    function rulesFor(activityId: string, workspaceIndex: int): var {
        return GlobalConfig.activities.appRules.values.filter(r => (r.activityId || "") === activityId && (r.workspaceIndex || 0) === workspaceIndex);
    }

    function removeRule(rule: var): void {
        const vals = GlobalConfig.activities.appRules.values;
        const idx = vals.indexOf(rule);
        if (idx >= 0) {
            GlobalConfig.activities.appRules.remove(idx);
            Activities.syncSoon();
        }
    }

    function addRule(activityId: string, workspaceIndex: int, classMatch: string): void {
        if (!classMatch)
            return;
        const existing = root.rulesFor(activityId, workspaceIndex);
        if (existing.some(r => (r.classMatch || "") === classMatch))
            return;
        // An app has one place: pinning it here replaces where it was pinned before
        const vals = GlobalConfig.activities.appRules.values;
        for (let i = vals.length - 1; i >= 0; i--) {
            if ((vals[i].classMatch || "") === classMatch)
                GlobalConfig.activities.appRules.remove(i);
        }
        const rule = {
            classMatch: classMatch,
            activityId: activityId,
            workspaceIndex: workspaceIndex
        };
        GlobalConfig.activities.appRules.insert(rule);
        Activities.moveOpenWindowsForRule(rule);
        Activities.syncSoon();
    }

    function openLookSubPage(activityId: string, pageIdx: int): void {
        root.nState.editingActivityId = activityId || root.principalId;
        root.nState.openSubPage(pageIdx);
    }

    function resolvedWallpaper(activityId: string): string {
        void Activities.styleRevision;
        return Activities.resolveStyle(activityId).wallpaper || "";
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.small

        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("Group workspaces into activities and give each one its own wallpaper and colours. Empty look fields inherit from Home.")
            color: Colours.palette.m3outline
            font: Tokens.font.body.small
            wrapMode: Text.WordWrap
        }

        SectionHeader {
            first: true
            text: Tr.tr("General")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Show app icons on workspaces")
            subtext: Tr.tr("Use real application icons; when off, show category icons under the workspace marker")
            checked: GlobalConfig.activities.showWindowIcons
            onToggled: GlobalConfig.activities.showWindowIcons = checked
        }

        ToggleRow {
            text: Tr.tr("Cross-activity desktop shortcuts")
            subtext: Tr.tr("Allow next/previous desktop shortcuts to leave the current activity; when off, they stay inside it")
            checked: GlobalConfig.activities.crossActivityWorkspaces
            onToggled: GlobalConfig.activities.crossActivityWorkspaces = checked
        }

        SelectRow {
            id: workspaceAnimationRow

            label: Tr.tr("Desktop transition")
            subtext: Tr.tr("How the screen changes when you move between desktops of an activity; sliding gives a sense of where you are")
            active: workspaceAnimationItems.instances.find(i => i.modelData === Hypr.normalizeWorkspaceAnimation(GlobalConfig.general.workspaceAnimation)) ?? null
            fallbackText: Hypr.workspaceAnimationLabel(GlobalConfig.general.workspaceAnimation)
            onSelected: item => GlobalConfig.general.workspaceAnimation = item.modelData

            menuItems: workspaceAnimationItems.instances

            Variants {
                id: workspaceAnimationItems

                model: ["fade", "slide", "slidevert", "slidefade", "slidefadevert"]

                MenuItem {
                    required property string modelData

                    text: Hypr.workspaceAnimationLabel(modelData)
                }
            }
        }

        SelectRow {
            id: workspaceAnimationSpeedRow

            visible: Hypr.normalizeWorkspaceAnimation(GlobalConfig.general.workspaceAnimation) !== "fade"
            label: Tr.tr("Desktop transition speed")
            subtext: Tr.tr("How fast the desktop transition plays")
            active: workspaceAnimationSpeedItems.instances.find(i => i.modelData === Hypr.normalizeWorkspaceAnimationSpeed(GlobalConfig.general.workspaceAnimationSpeed)) ?? null
            fallbackText: Hypr.workspaceAnimationSpeedLabel(GlobalConfig.general.workspaceAnimationSpeed)
            onSelected: item => GlobalConfig.general.workspaceAnimationSpeed = item.modelData

            menuItems: workspaceAnimationSpeedItems.instances

            Variants {
                id: workspaceAnimationSpeedItems

                model: ["slow", "normal", "fast"]

                MenuItem {
                    required property string modelData

                    text: Hypr.workspaceAnimationSpeedLabel(modelData)
                }
            }
        }

        SelectRow {
            id: activityAnimationRow

            label: Tr.tr("Activity transition")
            subtext: Tr.tr("How the screen changes when you switch to another activity")
            active: activityAnimationItems.instances.find(i => i.modelData === Hypr.normalizeWorkspaceAnimation(GlobalConfig.general.activityAnimation)) ?? null
            fallbackText: Hypr.workspaceAnimationLabel(GlobalConfig.general.activityAnimation)
            onSelected: item => GlobalConfig.general.activityAnimation = item.modelData

            menuItems: activityAnimationItems.instances

            Variants {
                id: activityAnimationItems

                model: ["fade", "slide", "slidevert", "slidefade", "slidefadevert"]

                MenuItem {
                    required property string modelData

                    text: Hypr.workspaceAnimationLabel(modelData)
                }
            }
        }

        SelectRow {
            id: activityAnimationSpeedRow

            visible: Hypr.normalizeWorkspaceAnimation(GlobalConfig.general.activityAnimation) !== "fade"
            label: Tr.tr("Activity transition speed")
            subtext: Tr.tr("How fast the activity transition plays")
            active: activityAnimationSpeedItems.instances.find(i => i.modelData === Hypr.normalizeWorkspaceAnimationSpeed(GlobalConfig.general.activityAnimationSpeed)) ?? null
            fallbackText: Hypr.workspaceAnimationSpeedLabel(GlobalConfig.general.activityAnimationSpeed)
            onSelected: item => GlobalConfig.general.activityAnimationSpeed = item.modelData

            menuItems: activityAnimationSpeedItems.instances

            Variants {
                id: activityAnimationSpeedItems

                model: ["slow", "normal", "fast"]

                MenuItem {
                    required property string modelData

                    text: Hypr.workspaceAnimationSpeedLabel(modelData)
                }
            }
        }

        ToggleRow {
            text: Tr.tr("Display wallpaper")
            subtext: Tr.tr("Turns the wallpaper machinery on or off shell-wide")
            checked: Config.background.wallpaperEnabled
            onToggled: GlobalConfig.background.wallpaperEnabled = checked
        }

        ToggleRow {
            last: true
            text: Tr.tr("Smart colour scheme")
            subtext: Tr.tr("Derive theme mode and variant from the wallpaper (activity look still wins)")
            checked: GlobalConfig.services.smartScheme
            onToggled: GlobalConfig.services.smartScheme = checked
        }

        SectionHeader {
            text: Tr.tr("Desktops in the bar")
        }

        ToggleRow {
            first: true
            text: Tr.trCtx("Show windows", "bar workspaces")
            subtext: Tr.tr("Show icons of open windows on each workspace")
            checked: Config.bar.workspaces.showWindows
            onToggled: GlobalConfig.bar.workspaces.showWindows = checked
        }

        StepperRow {
            // TRANSLATORS: maximum number of window icons shown per workspace
            label: Tr.trCtx("Max window icons", "bar workspaces")
            value: Config.bar.workspaces.maxWindowIcons
            from: 0
            to: 20
            stepSize: 1
            onMoved: v => GlobalConfig.bar.workspaces.maxWindowIcons = v
        }

        NavRow {
            last: true
            icon: "dock_to_bottom"
            text: Tr.tr("Workspace look on the taskbar")
            subtext: Tr.tr("Indicators, trail and occupied background live in Panels → Taskbar → Workspaces")
            onClicked: root.nState.currentPageIdx = PageRegistry.idxOf("panels")
        }

        SectionHeader {
            text: Tr.tr("Activities")
        }

        Repeater {
            model: GlobalConfig.activities.activities.values

            ConnectedRect {
                id: actRow

                required property var modelData
                required property int index

                Layout.fillWidth: true
                first: index === 0
                last: index === GlobalConfig.activities.activities.count - 1
                implicitHeight: actCol.implicitHeight + Tokens.padding.medium * 2

                readonly property string activityId: modelData.id || ""
                readonly property var look: {
                    void Activities.styleRevision;
                    return Activities.resolveStyle(activityId);
                }
                readonly property var effect: {
                    void Activities.styleRevision;
                    return Activities.desktopEffectFor(activityId);
                }
                // Its own effect ("" = the one of Home, for the other activities)
                readonly property string ownEffect: {
                    void Activities.styleRevision;
                    return Activities.activityEntry(activityId)?.desktopEffect ?? "";
                }
                readonly property list<MenuItem> effectItems: [
                    MenuItem {
                        value: ""
                        text: Tr.trCtx("Same as Home", "desktop effect")
                    },
                    MenuItem {
                        value: "none"
                        text: Tr.trCtx("None", "desktop effect")
                    },
                    MenuItem {
                        value: "auto"
                        text: Tr.trCtx("Automatic", "desktop effect")
                    },
                    MenuItem {
                        value: "rain"
                        text: Tr.trCtx("Rain", "desktop effect")
                    },
                    MenuItem {
                        value: "storm"
                        text: Tr.trCtx("Storm", "desktop effect")
                    },
                    MenuItem {
                        value: "snow"
                        text: Tr.trCtx("Snow", "desktop effect")
                    },
                    MenuItem {
                        value: "fog"
                        text: Tr.trCtx("Fog", "desktop effect")
                    },
                    MenuItem {
                        value: "sun"
                        text: Tr.trCtx("Sunny", "desktop effect")
                    }
                ]

                ColumnLayout {
                    id: actCol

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

                        StyledText {
                            Layout.fillWidth: true
                            text: {
                                const mapped = Activities.mappedActivities[actRow.index];
                                const range = mapped ? `${mapped.startWs}–${mapped.endWs}` : "?";
                                // TRANSLATORS: %1 = workspace id range, e.g. "1–2"
                                return Tr.tr("Workspaces %1").arg(range);
                            }
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                        }

                        // Principal doubles as the shell-wide look: non-principal
                        // cards either inherit these fields or override them.
                        StyledText {
                            visible: root.isPrincipal(actRow.modelData)
                            text: Tr.tr("General look")
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.label.medium
                        }

                        IconButton {
                            icon: "delete"
                            tooltip: Tr.tr("Delete activity")
                            type: IconButton.Text
                            isRound: true
                            visible: !root.isPrincipal(actRow.modelData)
                            enabled: !root.isPrincipal(actRow.modelData)
                            onClicked: {
                                if (root.isPrincipal(actRow.modelData))
                                    return;
                                GlobalConfig.activities.activities.remove(actRow.index);
                                Activities.syncSoon();
                            }
                        }
                    }

                    // Name + icon + desktop count on one standalone row
                    ConnectedRect {
                        id: nameIconRow

                        Layout.fillWidth: true
                        first: true
                        last: true
                        implicitHeight: nameIconLayout.implicitHeight + Tokens.padding.medium + Math.max(0, Tokens.padding.large - nameField.verticalPadding) * 2

                        RowLayout {
                            id: nameIconLayout

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            spacing: Tokens.spacing.medium

                            IconButton {
                                Layout.alignment: Qt.AlignVCenter
                                icon: actRow.modelData.icon || "home"
                                tooltip: Tr.tr("Choose icon")
                                type: IconButton.Tonal
                                isRound: true
                                onClicked: iconPicker.open = true
                            }

                            StyledTextField {
                                id: nameField

                                Layout.fillWidth: true
                                Layout.minimumWidth: Tokens.sizes.nexus.smallTextFieldWidth
                                Layout.alignment: Qt.AlignVCenter
                                verticalPadding: Tokens.padding.small
                                // Outlined field cuts a notch for placeholderText — use it as the label
                                placeholderText: Tr.tr("Name")
                                // User-editable: never Tr.trMarked — the mark byte (\u0001) would be saved back.
                                text: actRow.modelData.name || ""
                                onEditingFinished: {
                                    actRow.modelData.name = text;
                                    Activities.syncSoon();
                                }
                            }

                            StyledText {
                                Layout.alignment: Qt.AlignVCenter
                                text: Tr.tr("Desktops")
                                color: Colours.palette.m3outline
                                font: Tokens.font.label.small
                            }

                            StyledSpinBox {
                                Layout.alignment: Qt.AlignVCenter
                                from: 1
                                to: Activities.maxDesktops
                                stepSize: 1
                                value: actRow.modelData.workspaceCount
                                cLayer: 2
                                onValueModified: {
                                    actRow.modelData.workspaceCount = Math.round(value);
                                    Activities.syncSoon();
                                }
                            }
                        }
                    }

                    DialogSelectButton {
                        id: iconPicker

                        Layout.fillWidth: true
                        Layout.preferredHeight: open ? implicitHeight : 0
                        Layout.maximumHeight: open ? 10000 : 0
                        clip: true
                        opacity: open ? 1 : 0
                        rootParent: root.flickable
                        icon: actRow.modelData.icon || "home"
                        label: Tr.tr("Change icon")
                        header: Tr.tr("Activity icon")
                        acceptLabel: Tr.trCtx("Select", "button")
                        searchable: true
                        searchPlaceholder: Tr.tr("Search icons")
                        iconGrid: true
                        iconGridColumns: 6
                        model: root.activityIconOptions
                        onAccepted: {
                            if (!selectedItem)
                                return;
                            actRow.modelData.icon = selectedItem;
                            Activities.syncSoon();
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        Layout.topMargin: Tokens.spacing.small
                        text: Tr.tr("Look")
                        font: Tokens.font.label.large
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: !root.isPrincipal(actRow.modelData) && !Activities.activityHasStyleOverride(actRow.activityId)
                        text: Tr.tr("Inheriting wallpaper and colours from Home")
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                        wrapMode: Text.WordWrap
                    }

                    // The activity's screen in miniature: wallpaper, desktop effect and the shell in its colours
                    ActivityPreview {
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        activityId: actRow.activityId
                        wallpaper: root.resolvedWallpaper(actRow.activityId)
                        effect: actRow.effect
                        transparent: actRow.look.transparency > 0
                    }

                    ButtonRow {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: Tokens.spacing.small

                        IconTextButton {
                            icon: "wallpaper"
                            text: Tr.tr("Wallpapers")
                            isRound: true
                            shapeMorph: true
                            type: IconTextButton.Tonal
                            horizontalPadding: Tokens.padding.large
                            verticalPadding: Tokens.padding.small
                            disabled: !Config.background.wallpaperEnabled
                            onClicked: root.openLookSubPage(actRow.activityId, 1)
                        }

                        IconTextButton {
                            icon: "palette"
                            text: Tr.tr("Colours")
                            isRound: true
                            shapeMorph: true
                            type: IconTextButton.Tonal
                            horizontalPadding: Tokens.padding.large
                            verticalPadding: Tokens.padding.small
                            onClicked: root.openLookSubPage(actRow.activityId, 3)
                        }
                    }

                    ToggleRow {
                        first: true
                        text: Tr.tr("Transparency")
                        checked: actRow.look.transparency > 0
                        onToggled: Activities.setActivityTransparency(actRow.activityId, checked)
                    }

                    ToggleRow {
                        text: Tr.tr("Dark theme")
                        subtext: Activities.forceDark ? Tr.tr("Paused: dark mode is on in the quick toggles") : Tr.tr("Shell and bar colours")
                        checked: actRow.look.mode !== "light"
                        onToggled: Activities.setActivityMode(actRow.activityId, checked ? "dark" : "light")
                    }

                    ToggleRow {
                        last: !Activities.activityHasStyleOverride(actRow.activityId) || root.isPrincipal(actRow.modelData)
                        text: Tr.tr("Light apps")
                        subtext: Activities.forceDark ? Tr.tr("Paused: dark mode is on in the quick toggles") : Tr.tr("Keep GTK/Qt apps light even if the shell is dark")
                        checked: actRow.look.lightApps > 0
                        onToggled: Activities.setActivityLightApps(actRow.activityId, checked)
                    }

                    // An effect over the wallpaper (rain…), with its intensity
                    SelectRow {
                        Layout.topMargin: Tokens.spacing.small
                        first: true
                        last: actRow.effect.auto || actRow.effect.effect === "none"
                        label: Tr.tr("Desktop effect")
                        subtext: actRow.effect.auto ? (Weather.cc ? Tr.tr("Follows the weather where you are; now: %1").arg(Weather.description) : Tr.tr("Follows the weather where you are")) : Tr.tr("Drawn over the wallpaper; it only moves while the desktop shows")
                        menuItems: root.isPrincipal(actRow.modelData) ? actRow.effectItems.slice(1) : actRow.effectItems
                        active: actRow.effectItems.find(i => i.value === (root.isPrincipal(actRow.modelData) ? actRow.effect.chosen : actRow.ownEffect)) ?? actRow.effectItems[1]
                        onSelected: item => Activities.setDesktopEffect(actRow.activityId, item.value)
                    }

                    SliderRow {
                        // Automatic takes the intensity from the weather
                        visible: !actRow.effect.auto && actRow.effect.effect !== "none"
                        last: actRow.effect.effect !== "storm"
                        icon: actRow.effect.effect === "storm" ? "rainy" : "tune"
                        label: actRow.effect.effect === "storm" ? Tr.tr("Rain intensity") : Tr.tr("Intensity")
                        // From 1 % (barely there) to 100 %: 0 would be no effect, which is "None"
                        valueLabel: `${Math.max(1, Math.round(value * 100))} %`
                        value: actRow.effect.intensity
                        // "Same as Home": fixed to the intensity of Principal
                        enabled: !actRow.effect.inherited
                        onMoved: v => Activities.setDesktopEffectIntensity(actRow.activityId, Math.max(1, Math.round(v * 100)))
                    }

                    // The storm: how often lightning strikes
                    SliderRow {
                        visible: !actRow.effect.auto && actRow.effect.effect === "storm"
                        last: true
                        icon: "bolt"
                        label: Tr.tr("Lightning frequency")
                        valueLabel: `${Math.max(1, Math.round(value * 100))} %`
                        value: actRow.effect.lightning
                        enabled: !actRow.effect.inherited
                        onMoved: v => Activities.setDesktopEffectLightning(actRow.activityId, Math.max(1, Math.round(v * 100)))
                    }

                    IconTextButton {
                        Layout.alignment: Qt.AlignRight
                        visible: !root.isPrincipal(actRow.modelData) && Activities.activityHasStyleOverride(actRow.activityId)
                        icon: "reset_settings"
                        text: Tr.tr("Use Home look")
                        type: IconTextButton.Text
                        isRound: true
                        shapeMorph: true
                        onClicked: Activities.clearActivityStyle(actRow.activityId)
                    }

                    // -1: apps pinned to the activity (any of its desktops), then one block per desktop
                    Repeater {
                        model: [-1, ...Array.from({length: Math.max(1, actRow.modelData.workspaceCount || 1)}, (_, i) => i)]

                        ColumnLayout {
                            id: deskBlock

                            required property int modelData
                            readonly property int deskIndex: modelData
                            readonly property var deskRules: root.rulesFor(actRow.modelData.id, deskBlock.deskIndex)

                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small

                            StyledText {
                                Layout.fillWidth: true
                                Layout.topMargin: Tokens.spacing.small
                                // TRANSLATORS: %1 = 1-based desktop number within the activity
                                text: deskBlock.deskIndex < 0 ? Tr.tr("Any desktop") : Tr.tr("Desktop %1").arg(deskBlock.deskIndex + 1)
                                font: Tokens.font.label.large
                            }

                            StyledText {
                                Layout.fillWidth: true
                                visible: deskBlock.deskIndex < 0
                                text: Tr.tr("These apps move freely between the desktops of this activity, but never out of it")
                                color: Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.body.small
                                wrapMode: Text.WordWrap
                            }

                            // Connected Material list: pins + trailing "Add app"
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.extraSmall / 2

                                Repeater {
                                    model: deskBlock.deskRules

                                    ConnectedRect {
                                        id: pinRow

                                        required property var modelData
                                        required property int index

                                        Layout.fillWidth: true
                                        first: index === 0
                                        last: false
                                        implicitHeight: pinLayout.implicitHeight + Tokens.padding.medium * 2

                                        RowLayout {
                                            id: pinLayout

                                            anchors.fill: parent
                                            anchors.margins: Tokens.padding.medium
                                            anchors.leftMargin: Tokens.padding.largeIncreased
                                            anchors.rightMargin: Tokens.padding.largeIncreased
                                            spacing: Tokens.spacing.medium

                                            IconImage {
                                                Layout.alignment: Qt.AlignVCenter
                                                asynchronous: true
                                                implicitSize: Math.round(Tokens.font.icon.medium.pointSize * 1.6)
                                                source: Icons.getAppIcon(pinRow.modelData.classMatch || "", "application-x-executable")
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0

                                                StyledText {
                                                    Layout.fillWidth: true
                                                    text: root.appLabelForClass(pinRow.modelData.classMatch)
                                                    font: Tokens.font.body.small
                                                    elide: Text.ElideRight
                                                }

                                                StyledText {
                                                    Layout.fillWidth: true
                                                    visible: !!(pinRow.modelData.classMatch)
                                                    text: pinRow.modelData.classMatch
                                                    color: Colours.palette.m3outline
                                                    font: Tokens.font.label.small
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            IconButton {
                                                icon: "close"
                                                tooltip: Tr.tr("Remove")
                                                type: IconButton.Text
                                                isRound: true
                                                inactiveOnColour: Colours.palette.m3error
                                                label.fill: 0
                                                onClicked: root.removeRule(pinRow.modelData)
                                            }
                                        }
                                    }
                                }

                                DialogSelectButton {
                                    rootParent: root.flickable
                                    first: deskBlock.deskRules.length === 0
                                    last: true
                                    icon: "add"
                                    label: Tr.tr("Add app")
                                    header: Tr.tr("Installed apps")
                                    acceptLabel: Tr.trCtx("Add", "button")
                                    searchable: true
                                    searchPlaceholder: Tr.tr("Search apps")
                                    model: root.installedApps()
                                    onAccepted: {
                                        if (!selectedItem)
                                            return;
                                        root.addRule(actRow.modelData.id, deskBlock.deskIndex, selectedItem);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        IconTextButton {
            Layout.alignment: Qt.AlignRight
            icon: "add"
            text: Tr.tr("Add activity")
            type: IconTextButton.Tonal
            isRound: true
            shapeMorph: true
            onClicked: {
                GlobalConfig.activities.activities.insert({
                    id: root.newActivityId(),
                    name: Tr.tr("New activity"),
                    icon: "dashboard",
                    workspaceCount: 1
                });
                Activities.syncSoon();
            }
        }
    }
}
