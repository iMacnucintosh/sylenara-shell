pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Sylenara.Config
import qs.services
import qs.modules.launcher.services
import qs.utils

Singleton {
    id: root

    // Always on: one or many activities (Principal alone is valid). The old
    // config toggle is ignored and forced true on startup for migration.
    readonly property bool enabled: true
    property bool overviewOpen: false
    // The window under the pointer in the overview (its Hyprland address, without 0x): the close-window shortcut
    // closes it while the overview is open
    property string overviewHoveredAddress


    function closeHoveredWindow(): void {
        const address = root.overviewHoveredAddress;
        if (!root.overviewOpen || !/^[0-9a-fA-F]+$/.test(address))
            return;
        Hypr.dispatch(Hypr.usingLua ? `hl.dsp.window.close({ window = "address:0x${address}" })` : `closewindow address:0x${address}`);
    }
    property Item overviewDragLayer: null
    property int overviewDropTargetWs: -1
    // The window being dragged in the overview (null when none): the cards it cannot go to are dimmed
    property var overviewDragToplevel: null
    property var overviewCards: []
    // Fullscreen XWayland games keep pointer/keyboard grab over Overlay OnDemand;
    // we briefly leave fullscreen while the overview is open, then restore on dismiss,
    // or on the next visit to that workspace if the user jumped elsewhere.
    property string overviewFsAddr: ""
    property int overviewFsMode: 0
    property int overviewFsWs: -1
    property bool overviewFsPending: false
    property string rulesPath: `${Quickshell.env("HOME")}/.config/hypr/sylenara-activity-rules.lua`

    readonly property var mappedActivities: {
        const list = [];
        let next = 1;
        const values = GlobalConfig.activities.activities.values;
        for (let i = 0; i < values.length; i++) {
            const a = values[i];
            const count = Math.max(1, a.workspaceCount || 1);
            const ids = [];
            for (let w = 0; w < count; w++)
                ids.push(next + w);
            // Strip i18n mark / other C0 controls that once leaked into saved names.
            const rawName = String(a.name || "");
            let name = "";
            for (let c = 0; c < rawName.length; c++) {
                const code = rawName.charCodeAt(c);
                if (code >= 32)
                    name += rawName[c];
            }
            name = name.trim() || a.id || `Activity ${i + 1}`;
            list.push({
                id: a.id || `activity-${i}`,
                name: name,
                icon: a.icon || "home",
                workspaceCount: count,
                startWs: next,
                endWs: next + count - 1,
                workspaceIds: ids,
                index: i
            });
            next += count;
        }
        return list;
    }

    readonly property int totalWorkspaces: {
        const acts = root.mappedActivities;
        if (acts.length === 0)
            return 0;
        return acts[acts.length - 1].endWs;
    }

    readonly property int activeWsId: Hyprland.focusedWorkspace?.id ?? 1

    // ---- Linked desktops: one Hyprland workspace per monitor ---------------------------------------------------------
    // A desktop (the 1 of Games) is a set of workspaces, one per monitor. The first monitor keeps the ids 1..N; the
    // second one has 1001..1000+N, the third 2001.. and so on. Changing desktop changes every monitor (linkDesktops).
    readonly property int slotStep: 1000
    // Monitors in a stable order (the id Hyprland gave them): their position is their slot
    // The monitors by name: a monitor keeps its workspaces whichever is plugged first or wherever it is on the desk
    readonly property var monitorNames: Hyprland.monitors.values.map(m => m.name).sort()
    // The main display: the one chosen with the star, else the first by name
    readonly property string primaryName: root.monitorNames.includes(GlobalConfig.general.primaryDisplay) ? GlobalConfig.general.primaryDisplay : (root.monitorNames[0] ?? "")
    // The main display first, then the others by name (the order of the icons in the bar)
    readonly property var displayOrder: [root.primaryName].concat(root.monitorNames.filter(n => n !== root.primaryName)).filter(n => n !== "")

    // The desktop a workspace belongs to (special workspaces are negative and stay as they are)
    function desktopOf(ws: int): int {
        return ws > 0 ? ws % root.slotStep : ws;
    }

    function slotOf(monitorName: string): int {
        return Math.max(0, root.monitorNames.indexOf(monitorName));
    }

    // The workspace a desktop has on a monitor
    function wsFor(desktop: int, monitorName: string): int {
        return desktop > 0 ? root.slotOf(monitorName) * root.slotStep + desktop : desktop;
    }

    readonly property int activeDesktop: root.desktopOf(root.activeWsId)

    // Notifications, toasts, volume and brightness go to the main display only (all of them when there is just one)
    function isPrimaryScreen(screenName: string): bool {
        return root.monitorNames.length < 2 || root.primaryName === screenName;
    }

    // The size a monitor has in the layout (scaled and turned), and where it is
    function logicalRect(m: var): var {
        const i = m?.lastIpcObject ?? ({});
        const sc = Math.max(0.1, i.scale ?? 1);
        const sideways = (i.transform ?? 0) % 2 === 1;
        const w = (sideways ? i.height : i.width) ?? 1920;
        const h = (sideways ? i.width : i.height) ?? 1080;
        return {
            x: i.x ?? m?.x ?? 0,
            y: i.y ?? m?.y ?? 0,
            w: w / sc,
            h: h / sc
        };
    }

    // The monitors as the overview draws them, in slot order
    readonly property var monitorRects: {
        const mons = Hyprland.monitors.values;
        return root.monitorNames.map(n => mons.find(m => m.name === n)).filter(m => !!m).map(m => Object.assign({
                    monitor: m,
                    name: m.name
                }, root.logicalRect(m)));
    }

    // The box that holds all the monitors
    readonly property var monitorBounds: {
        const r = root.monitorRects;
        if (r.length === 0)
            return {
                x: 0,
                y: 0,
                w: 1920,
                h: 1080
            };
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
        for (const m of r) {
            x0 = Math.min(x0, m.x);
            y0 = Math.min(y0, m.y);
            x1 = Math.max(x1, m.x + m.w);
            y1 = Math.max(y1, m.y + m.h);
        }
        return {
            x: x0,
            y: y0,
            w: x1 - x0,
            h: y1 - y0
        };
    }

    readonly property var currentActivity: {
        const ws = root.activeDesktop;
        return root.mappedActivities.find(a => ws >= a.startWs && ws <= a.endWs) ?? root.mappedActivities[0] ?? null;
    }

    function activityForWs(ws: int): var {
        const d = root.desktopOf(ws);
        return root.mappedActivities.find(a => d >= a.startWs && d <= a.endWs) ?? null;
    }

    // Makes a display the main one: notifications, volume and brightness show there
    function setPrimaryDisplay(name: string): void {
        if (root.monitorNames.includes(name))
            GlobalConfig.general.primaryDisplay = name;
    }

    // Every monitor shows the desktop of the one with focus. A monitor is moved by focusing its workspace; the focus
    // goes back to where it was at the end
    function linkDesktops(): void {
        const mons = Hyprland.monitors.values;
        const fm = Hyprland.focusedMonitor;
        if (!root.enabled || mons.length < 2 || !fm)
            return;
        const fws = fm.activeWorkspace?.id ?? 0;
        if (fws <= 0)
            return;
        const d = root.desktopOf(fws);
        const moves = [];
        for (const m of mons) {
            const cur = m.activeWorkspace?.id ?? 0;
            if (m === fm || cur <= 0 || root.desktopOf(cur) === d)
                continue;
            moves.push(root.wsFor(d, m.name));
        }
        if (moves.length === 0)
            return;
        // Focusing another monitor warps the pointer to its centre: off while the focus goes there and back, so the
        // pointer stays where it is (on the bar, when the desktop was picked from it)
        const cmds = ["eval hl.config({ cursor = { no_warps = true } })"];
        for (const ws of moves)
            cmds.push(`dispatch hl.dsp.focus({ workspace = ${ws} })`);
        cmds.push(`dispatch hl.dsp.focus({ workspace = ${fws} })`);
        cmds.push("eval hl.config({ cursor = { no_warps = false } })");
        Quickshell.execDetached(["hyprctl", "--batch", cmds.join(" ; ")]);
    }

    Timer {
        id: linkTimer

        interval: 60
        onTriggered: root.linkDesktops()
    }

    readonly property int currentActivityIndex: root.currentActivity?.index ?? 0

    readonly property string principalId: "principal"
    property string lastStyleActivityId: ""
    property string lastAppliedStyleKey: ""
    // Key of the style the last spawned apply targeted (even if it failed) +
    // how many times the verify timer re-kicked a non-converged mode, so a
    // bad persisted scheme cannot respawn the python apply forever.
    property string lastAttemptStyleKey: ""
    property int styleRetries: 0
    // Bumped when any activity look field changes so UI bindings refresh
    property int styleRevision: 0
    // Serial style apply: wallpaper then scheme set must not race (wallpaper
    // --no-smart keeps the previous mode and can overwrite a concurrent setMode).
    property int styleApplyGen: 0
    property int pendingLightApps: -1
    property int pendingTransparency: -1
    property string pendingVerifyMode: ""
    // On openwindow, only follow this address home — never every pinned app
    property string enforceFollowAddress: ""
    readonly property string styleCli: Quickshell.shellPath("scripts/apply-activity-style.py")
    // Quick toggle "Dark mode": a session override over every activity's look (dark scheme, no light apps). It lives
    // in the state dir, never in the activities, so turning it off brings each look back as configured
    property bool forceDark

    function setForceDark(on: bool): void {
        if (root.forceDark === on)
            return;
        root.forceDark = on;
        darkModeFile.setText(JSON.stringify({
                forceDark: on
            }, null, 4) + "\n");
        root.refreshLiveStyle();
    }

    function bumpStyleRevision(): void {
        root.styleRevision++;
    }

    function activityById(id: string): var {
        return root.mappedActivities.find(a => a.id === id) ?? null;
    }

    function activityEntry(id: string): var {
        const values = GlobalConfig.activities.activities.values;
        for (let i = 0; i < values.length; i++) {
            if ((values[i].id || "") === id)
                return values[i];
        }
        return null;
    }

    function principalEntry(): var {
        return root.activityEntry(root.principalId);
    }

    function pickStr(primary: string, fallback: string, lastResort: string): string {
        if (primary)
            return primary;
        if (fallback)
            return fallback;
        return lastResort || "";
    }

    function pickTri(primary: int, fallback: int, lastResort: int): int {
        if (primary >= 0)
            return primary;
        if (fallback >= 0)
            return fallback;
        return lastResort;
    }

    function resolveStyle(activityId: string): var {
        const principal = root.principalEntry();
        const targetId = activityId || root.principalId;
        const entry = root.activityEntry(targetId);
        const p = principal || {};
        const a = entry || {};
        const wallFallback = Wallpapers.actualCurrent || Wallpapers.fallback || "";
        const modeFallback = Colours.currentLight ? "light" : "dark";
        const style = {
            wallpaper: root.pickStr(a.wallpaper || "", p.wallpaper || "", wallFallback),
            scheme: root.pickStr(a.scheme || "", p.scheme || "", Colours.scheme || "dynamic"),
            flavour: root.pickStr(a.flavour || "", p.flavour || "", Colours.flavour || "default"),
            variant: root.pickStr(a.variant || "", p.variant || "", Colours.variant || ""),
            mode: root.pickStr(a.mode || "", p.mode || "", modeFallback),
            transparency: root.pickTri(a.transparency ?? -1, p.transparency ?? -1, GlobalConfig.appearance.transparency.enabled ? 1 : 0),
            lightApps: root.pickTri(a.lightApps ?? -1, p.lightApps ?? -1, Colours.lightApps ? 1 : 0)
        };
        if (root.forceDark) {
            style.mode = "dark";
            style.lightApps = 0;
        }
        return style;
    }

    // Effects drawn over the wallpaper (modules/background/DesktopEffect.qml): the mode of weather.frag
    readonly property var desktopEffects: ({
            "rain": 1,
            "storm": 2,
            "snow": 3,
            "fog": 4,
            "sun": 5
        })

    // "auto": the weather where you are (services/Weather.qml, Open-Meteo's WMO code), as
    // [effect, intensity, lightning]. A clear sky is sun only by day; cloudy skies have no effect.
    readonly property var weatherEffects: ({
            "0": ["sun", 0.5, 0],
            "1": ["sun", 0.3, 0],
            "2": ["sun", 0.12, 0],
            "45": ["fog", 0.6, 0],
            "48": ["fog", 0.8, 0],
            "51": ["rain", 0.08, 0],
            "53": ["rain", 0.15, 0],
            "55": ["rain", 0.25, 0],
            "56": ["rain", 0.15, 0],
            "57": ["rain", 0.25, 0],
            "61": ["rain", 0.3, 0],
            "63": ["rain", 0.55, 0],
            "65": ["rain", 0.85, 0],
            "66": ["rain", 0.4, 0],
            "67": ["rain", 0.7, 0],
            "71": ["snow", 0.25, 0],
            "73": ["snow", 0.5, 0],
            "75": ["snow", 0.85, 0],
            "77": ["snow", 0.2, 0],
            "80": ["rain", 0.4, 0],
            "81": ["rain", 0.65, 0],
            "82": ["rain", 1, 0],
            "85": ["snow", 0.5, 0],
            "86": ["snow", 0.85, 0],
            "95": ["storm", 0.55, 0.4],
            "96": ["storm", 0.8, 0.6],
            "99": ["storm", 0.8, 0.75]
        })

    function weatherEffect(): var {
        const cc = Weather.cc;
        const w = cc ? root.weatherEffects[String(cc.weatherCode)] : null;
        if (!w || (w[0] === "sun" && !cc.isDay))
            return { effect: "none", intensity: 0.2, lightning: 0.3 };
        return { effect: w[0], intensity: w[1], lightning: w[2] || 0.3 };
    }

    // The desktop effect of an activity, inherited from Principal: { effect, intensity (0..1), lightning
    // (0..1), chosen (what is picked: "auto" or the effect), auto }
    function desktopEffectFor(activityId: string): var {
        const p = root.principalEntry() || {};
        const a = root.activityEntry(activityId || root.principalId) || {};
        const effect = root.pickStr(a.desktopEffect || "", p.desktopEffect || "", "none");
        if (effect === "auto")
            return Object.assign(root.weatherEffect(), { chosen: "auto", auto: true });
        // With the effect of Principal ("Same as Home") the intensity and lightning are Principal's too
        const inherited = a !== p && !a.desktopEffect;
        const own = inherited ? {} : a;
        const intensity = root.pickTri(own.desktopEffectIntensity ?? -1, p.desktopEffectIntensity ?? -1, 20);
        const lightning = root.pickTri(own.desktopEffectLightning ?? -1, p.desktopEffectLightning ?? -1, 30);
        const known = root.desktopEffects[effect] ? effect : "none";
        return {
            effect: known,
            intensity: Math.max(1, Math.min(100, intensity)) / 100,
            lightning: Math.max(1, Math.min(100, lightning)) / 100,
            chosen: known,
            auto: false,
            inherited: inherited
        };
    }

    readonly property var currentDesktopEffect: {
        void root.styleRevision;
        return root.desktopEffectFor(root.currentActivity?.id ?? root.principalId);
    }

    function setDesktopEffect(activityId: string, effect: string): void {
        const entry = root.activityEntry(activityId);
        if (!entry)
            return;
        entry.desktopEffect = effect;
        // Back to the effect of Principal: its intensity and lightning too, not a leftover of its own
        if (!effect) {
            entry.desktopEffectIntensity = -1;
            entry.desktopEffectLightning = -1;
        }
        root.styleRevision++;
    }

    function setDesktopEffectLightning(activityId: string, often: int): void {
        const entry = root.activityEntry(activityId);
        if (!entry)
            return;
        entry.desktopEffectLightning = Math.max(1, Math.min(100, often));
        root.styleRevision++;
    }

    function setDesktopEffectIntensity(activityId: string, intensity: int): void {
        const entry = root.activityEntry(activityId);
        if (!entry)
            return;
        entry.desktopEffectIntensity = Math.max(1, Math.min(100, intensity));
        root.styleRevision++;
    }

    function ensurePrincipalStyle(): void {
        const p = root.principalEntry();
        if (!p)
            return;
        if (!(p.wallpaper || ""))
            p.wallpaper = Wallpapers.actualCurrent || Wallpapers.fallback || "";
        if (!(p.scheme || ""))
            p.scheme = Colours.scheme || "dynamic";
        if (!(p.flavour || ""))
            p.flavour = Colours.flavour || "default";
        if (!(p.variant || "") && (Colours.variant || ""))
            p.variant = Colours.variant;
        // While dark mode is forced the live mode/light apps are not Principal's own: do not save them as its look
        if (!(p.mode || "") && !root.forceDark)
            p.mode = Colours.currentLight ? "light" : "dark";
        if ((p.transparency ?? -1) < 0)
            p.transparency = GlobalConfig.appearance.transparency.enabled ? 1 : 0;
        if ((p.lightApps ?? -1) < 0 && !root.forceDark)
            p.lightApps = Colours.lightApps ? 1 : 0;
    }

    function styleKey(style: var): string {
        return [style.wallpaper, style.scheme, style.flavour, style.variant, style.mode, style.transparency, style.lightApps].join("\x1f");
    }

    function finishPendingStyleExtras(): void {
        if (root.pendingLightApps >= 0) {
            const want = root.pendingLightApps > 0;
            // Scheme already applied with the activity mode — do not re-set mode.
            // Always run setLightApps when enabling so prefer-light / Qt skip apply
            // even if the flag was already true from a previous activity.
            if (want !== Colours.lightApps || !Colours.lightAppsLoaded)
                Colours.setLightApps(want, false);
            else if (want)
                Colours.applyAppTheme();
            root.pendingLightApps = -1;
        }
        if (root.pendingTransparency >= 0) {
            const wantTr = root.pendingTransparency > 0;
            if (wantTr !== GlobalConfig.appearance.transparency.enabled)
                GlobalConfig.appearance.transparency.enabled = wantTr;
            root.pendingTransparency = -1;
        }
    }

    function onStyleApplyFinished(gen: int, exitCode: int): void {
        // Ignore stale exits from a cancelled Process (gen property may already
        // have been bumped for the replacement run).
        if (gen !== root.styleApplyGen || styleApplyProc.running)
            return;
        if (exitCode !== 0) {
            // Failed apply: release the key so a later trigger can retry —
            // lastAppliedStyleKey must only pin looks that actually applied
            // (a stuck key made every retrigger short-circuit silently).
            console.warn("Activities: style apply exited with code", exitCode);
            root.lastAppliedStyleKey = "";
        } else {
            root.lastAppliedStyleKey = root.lastAttemptStyleKey;
        }
        root.finishPendingStyleExtras();
        styleVerifyTimer.restart();
    }

    function applyStyleForActivity(activityId: string): void {
        root.ensurePrincipalStyle();
        const id = root.enabled ? (activityId || root.currentActivity?.id || root.principalId) : root.principalId;
        const style = root.resolveStyle(id);
        const key = root.styleKey(style);
        if (key === root.lastAppliedStyleKey)
            return;
        // A genuinely new style resets the retry budget; a re-kick of the same
        // style (verify retry) keeps counting toward the cap.
        if (key !== root.lastAttemptStyleKey) {
            root.styleRetries = 0;
            root.lastAttemptStyleKey = key;
        }
        root.lastAppliedStyleKey = key;
        root.lastStyleActivityId = id;

        const wallpaperChanged = !!(style.wallpaper && style.wallpaper !== Wallpapers.actualCurrent);
        const schemeNow = `${Colours.scheme} ${Colours.flavour}`;
        const schemeWant = `${style.scheme} ${style.flavour}`;
        const modeMismatch = !!(style.mode && (style.mode === "light") !== Colours.currentLight);
        const variantMismatch = !!(style.variant && style.variant !== Colours.variant);
        const schemeMismatch = !!(style.scheme && schemeWant !== schemeNow);
        // Light apps change GTK CSS, the Qt palette and the icons: that goes in the same apply, so the apps switch
        // together with the shell (afterwards they waited for the next apply)
        const appsMismatch = Colours.lightAppsLoaded && (style.lightApps > 0) !== Colours.lightApps;
        // Wallpaper file change must regenerate dynamic colours with the activity mode.
        const needScheme = wallpaperChanged || schemeMismatch || variantMismatch || modeMismatch || appsMismatch;

        root.pendingLightApps = style.lightApps;
        root.pendingTransparency = style.transparency;
        root.pendingVerifyMode = style.mode || "";

        if (!wallpaperChanged && !needScheme) {
            root.finishPendingStyleExtras();
            return;
        }

        root.styleApplyGen++;
        const gen = root.styleApplyGen;
        // Single Python process: wallpaper files (no colour apply) + one scheme apply.
        const cmd = ["python3", root.styleCli];
        // Dynamic colours are scored from the wallpaper thumbnail. If we only
        // change scheme/variant/mode, the previous activity's thumb would win —
        // always sync this activity's wallpaper when regenerating a dynamic look.
        const dynamicTarget = (style.scheme || "") === "dynamic";
        const syncWallpaper = !!(style.wallpaper && (wallpaperChanged
            || (needScheme && dynamicTarget)));
        if (syncWallpaper) {
            Wallpapers.actualCurrent = style.wallpaper;
            cmd.push("--wallpaper", style.wallpaper);
        }
        if (needScheme || wallpaperChanged || syncWallpaper) {
            if (style.scheme)
                cmd.push("--name", style.scheme);
            if (style.flavour)
                cmd.push("--flavour", style.flavour);
            if (style.mode)
                cmd.push("--mode", style.mode);
            if (style.variant)
                cmd.push("--variant", style.variant);
        }
        if (appsMismatch)
            cmd.push("--light-apps", style.lightApps > 0 ? "on" : "off");

        if (styleApplyProc.running)
            styleApplyProc.running = false;
        styleApplyProc.gen = gen;
        styleApplyProc.command = cmd;
        styleApplyProc.running = true;
    }

    function applyCurrentStyleSoon(): void {
        styleApplyTimer.restart();
    }

    function styleTargetId(): string {
        return root.enabled ? (root.currentActivity?.id || root.principalId) : root.principalId;
    }

    // Re-resolve and apply the focused activity's look (covers Principal edits
    // that activities inherit without switching workspace).
    function refreshLiveStyle(): void {
        root.bumpStyleRevision();
        root.lastAppliedStyleKey = "";
        root.applyStyleForActivity(root.styleTargetId());
    }

    function setActivityWallpaper(activityId: string, path: string): void {
        const entry = root.activityEntry(activityId);
        if (!entry || !path)
            return;
        entry.wallpaper = path;
        root.refreshLiveStyle();
    }

    function setActivityScheme(activityId: string, name: string, flavour: string): void {
        const entry = root.activityEntry(activityId);
        if (!entry || !name)
            return;
        entry.scheme = name;
        entry.flavour = flavour || "default";
        root.refreshLiveStyle();
    }

    function setActivityVariant(activityId: string, variant: string): void {
        const entry = root.activityEntry(activityId);
        if (!entry)
            return;
        entry.variant = variant || "";
        root.refreshLiveStyle();
    }

    function setActivityMode(activityId: string, mode: string): void {
        const entry = root.activityEntry(activityId);
        if (!entry)
            return;
        entry.mode = mode === "light" ? "light" : "dark";
        root.refreshLiveStyle();
    }

    function setActivityLightApps(activityId: string, enabled: bool): void {
        const entry = root.activityEntry(activityId);
        if (!entry)
            return;
        entry.lightApps = enabled ? 1 : 0;
        root.refreshLiveStyle();
    }

    function setActivityTransparency(activityId: string, enabled: bool): void {
        const entry = root.activityEntry(activityId);
        if (!entry)
            return;
        entry.transparency = enabled ? 1 : 0;
        root.refreshLiveStyle();
    }

    function clearActivityStyle(activityId: string): void {
        if (!activityId || activityId === root.principalId)
            return;
        const entry = root.activityEntry(activityId);
        if (!entry)
            return;
        entry.wallpaper = "";
        entry.scheme = "";
        entry.flavour = "";
        entry.variant = "";
        entry.mode = "";
        entry.transparency = -1;
        entry.lightApps = -1;
        entry.desktopEffect = "";
        entry.desktopEffectIntensity = -1;
        entry.desktopEffectLightning = -1;
        root.refreshLiveStyle();
    }

    function activityHasStyleOverride(activityId: string): bool {
        if (!activityId || activityId === root.principalId)
            return false;
        const a = root.activityEntry(activityId);
        if (!a)
            return false;
        return !!(a.wallpaper || a.scheme || a.flavour || a.variant || a.mode || (a.transparency ?? -1) >= 0 || (a.lightApps ?? -1) >= 0
                  || a.desktopEffect || (a.desktopEffectIntensity ?? -1) >= 0 || (a.desktopEffectLightning ?? -1) >= 0);
    }

    // A rule pins an app to one desktop (workspaceIndex 0…) or to its activity (-1: any of its desktops)
    function isActivityRule(rule: var): bool {
        return (rule?.workspaceIndex ?? 0) < 0;
    }

    // The desktop a rule's app goes to: its desktop, or the first one of its activity
    function workspaceForRule(rule: var): int {
        const act = root.activityById(rule.activityId);
        if (!act)
            return 1;
        if (root.isActivityRule(rule))
            return act.startWs;
        const idx = Math.max(0, Math.min(act.workspaceCount - 1, rule.workspaceIndex || 0));
        return act.workspaceIds[idx];
    }

    function classMatches(cls: string, match: string): bool {
        const m = (match || "").trim();
        if (!m || !cls)
            return false;
        if (m.startsWith("^")) {
            try {
                return new RegExp(m, "i").test(cls);
            } catch (e) {
                return false;
            }
        }
        return cls.toLowerCase() === m.toLowerCase();
    }

    // A desktop rule wins over an activity rule for the same app
    function ruleForWindowClass(cls: string): var {
        const rules = GlobalConfig.activities.appRules.values;
        let activityRule = null;
        for (let i = 0; i < rules.length; i++) {
            const rule = rules[i];
            if (!root.classMatches(cls, rule.classMatch || ""))
                continue;
            if (!root.isActivityRule(rule))
                return rule;
            activityRule = activityRule ?? rule;
        }
        return activityRule;
    }

    // Pinned to one desktop: it never moves (an app pinned to an activity moves within it)
    function isWindowPinned(toplevel: var): bool {
        const rule = root.ruleForWindowClass(toplevel?.lastIpcObject?.class ?? "");
        return !!rule && !root.isActivityRule(rule);
    }

    // Whether the window may go to that workspace: anywhere without a rule, nowhere when pinned to a desktop, and
    // only to a desktop of its activity when pinned to one
    function canMoveWindowTo(toplevel: var, ws: int): bool {
        const rule = root.ruleForWindowClass(toplevel?.lastIpcObject?.class ?? "");
        if (!rule)
            return true;
        if (!root.isActivityRule(rule))
            return false;
        return root.activityForWs(ws)?.id === rule.activityId;
    }

    function normalizeAddress(addr: string): string {
        let s = String(addr || "");
        if (s.startsWith("0x") || s.startsWith("0X"))
            s = s.slice(2);
        return s.toLowerCase();
    }

    // `exact`: ws is the very workspace wanted (a monitor included), not a desktop
    function moveWindowToWorkspace(toplevel: var, ws: int, force = false, follow = false, exact = false): void {
        if (!toplevel || !ws)
            return;
        // Overview drag must not move pins (out of their activity, for an activity pin); rule enforcement may force
        // them home
        if (!force && !root.canMoveWindowTo(toplevel, ws))
            return;
        const cur = toplevel.workspace?.id ?? -1;
        // A window on the second monitor stays on it when it changes desktop
        if (!exact && ws > 0 && ws < root.slotStep && cur >= root.slotStep)
            ws = Math.floor(cur / root.slotStep) * root.slotStep + ws;
        // Already home: never steal focus (opening Steam used to yank back to Cursor)
        if (cur === ws)
            return;
        const addr = toplevel.address;
        if (!addr)
            return;
        Hyprland.dispatch(`hl.dsp.window.move({ window = "address:0x${addr}", workspace = "${ws}", follow = ${follow} })`);
        if (follow)
            Qt.callLater(() => root.focusWorkspace(ws));
    }

    // The active window to a desktop, on the monitor it is on
    function moveActiveWindowToDesktop(desktop: int): void {
        const t = Hypr.activeToplevel;
        const addr = root.normalizeAddress(t?.address);
        if (!addr)
            return;
        const cur = t.workspace?.id ?? -1;
        const real = cur > 0 ? Math.floor(cur / root.slotStep) * root.slotStep + desktop : desktop;
        Hyprland.dispatch(`hl.dsp.window.move({ window = "address:0x${addr}", workspace = "${real}", follow = true })`);
    }

    // The active window to the display next to its own in that direction, on the same desktop
    function moveActiveWindowToMonitor(direction: string): void {
        const t = Hypr.activeToplevel;
        const addr = root.normalizeAddress(t?.address);
        const cur = t?.workspace?.id ?? -1;
        if (!addr || cur <= 0)
            return;
        const rects = root.monitorRects;
        const from = rects.find(r => r.name === t.workspace.monitor?.name);
        if (!from || rects.length < 2)
            return;
        const cx = from.x + from.w / 2, cy = from.y + from.h / 2;
        const vx = direction === "left" ? -1 : (direction === "right" ? 1 : 0);
        const vy = direction === "up" ? -1 : (direction === "down" ? 1 : 0);
        let best = null, bestScore = Infinity;
        for (const r of rects) {
            if (r === from)
                continue;
            const dx = r.x + r.w / 2 - cx, dy = r.y + r.h / 2 - cy;
            const along = dx * vx + dy * vy;
            if (along <= 0)
                continue;
            // The nearest in that direction, the straightest first
            const score = along + Math.abs(dx * vy + dy * vx) * 2;
            if (score < bestScore) {
                bestScore = score;
                best = r;
            }
        }
        if (!best)
            return;
        const real = root.wsFor(root.desktopOf(cur), best.name);
        Hyprland.dispatch(`hl.dsp.window.move({ window = "address:0x${addr}", workspace = "${real}", follow = true })`);
    }

    function moveOpenWindowsForRule(rule: var, followAddress = ""): void {
        if (!root.enabled || !rule)
            return;
        const match = (rule.classMatch || "").trim();
        if (!match)
            return;
        const ws = root.workspaceForRule(rule);
        const followNorm = root.normalizeAddress(followAddress);
        const tops = Hyprland.toplevels.values;
        for (let i = 0; i < tops.length; i++) {
            const t = tops[i];
            const cls = t.lastIpcObject?.class ?? "";
            if (!root.classMatches(cls, match))
                continue;
            // Another rule (a desktop one) has this window
            if (root.ruleForWindowClass(cls) !== rule)
                continue;
            // Pinned to its activity: only brought back when it is out of it
            if (root.isActivityRule(rule) && root.activityForWs(t.workspace?.id ?? -1)?.id === rule.activityId)
                continue;
            const follow = followNorm.length > 0 && root.normalizeAddress(t.address) === followNorm;
            root.moveWindowToWorkspace(t, ws, true, follow);
        }
    }

    function enforceOpenWindows(followAddress = ""): void {
        if (!root.enabled)
            return;
        const rules = GlobalConfig.activities.appRules.values;
        for (let i = 0; i < rules.length; i++)
            root.moveOpenWindowsForRule(rules[i], followAddress);
    }

    function focusActivityByOffset(offset: int): void {
        if (!root.enabled || root.mappedActivities.length === 0)
            return;
        const n = root.mappedActivities.length;
        let idx = root.currentActivityIndex + offset;
        idx = ((idx % n) + n) % n;
        root.focusActivity(root.mappedActivities[idx].id);
    }

    function focusActivityByIndex(index: int): void {
        const act = root.mappedActivities[index];
        if (root.enabled && act)
            root.focusActivity(act.id);
    }

    // Send the focused window to the first desktop of the next/previous activity and follow it
    function moveActiveWindowToActivityOffset(offset: int): void {
        if (!root.enabled || root.mappedActivities.length === 0)
            return;
        const toplevel = Hyprland.activeToplevel;
        if (!toplevel)
            return;
        const n = root.mappedActivities.length;
        const idx = (((root.currentActivityIndex + offset) % n) + n) % n;
        root.moveWindowToWorkspace(toplevel, root.mappedActivities[idx].startWs, true, true);
    }

    function focusWorkspace(ws: int): void {
        // Another activity: its own transition animation (Nexus → Activities)
        const target = root.activityForWs(ws);
        if (root.enabled && Hypr.usingLua && Hypr.activityAnimationDiffers && target && root.currentActivity && target.id !== root.currentActivity.id) {
            Hypr.focusWorkspaceInOtherActivity(ws);
            return;
        }
        // The workspace of that desktop on the monitor with focus (the others follow: linkDesktops)
        const mon = Hyprland.focusedMonitor?.name ?? "";
        const real = ws > 0 && ws < root.slotStep ? root.wsFor(ws, mon) : ws;
        // Hyprland-lua expects dsp expressions; classic syntax still works for non-lua
        Hyprland.dispatch(`hl.dsp.focus({ workspace = ${real} })`);
    }

    function focusActivity(activityId: string): void {
        const act = root.activityById(activityId);
        if (!act)
            return;
        root.focusWorkspace(act.startWs);
    }

    // Graceful close of every mapped window on this activity's desktops.
    function closeWindowsInActivity(activityId: string): void {
        const act = root.activityById(activityId);
        if (!act)
            return;
        const ignored = GlobalConfig.bar.workspaces.ignoredTags;
        const tops = Hyprland.toplevels.values;
        for (let i = 0; i < tops.length; i++) {
            const t = tops[i];
            const ws = root.desktopOf(t.workspace?.id ?? -1);
            if (ws < act.startWs || ws > act.endWs)
                continue;
            if (Hypr.isToplevelIgnored(t, ignored))
                continue;
            const addr = root.normalizeAddress(t.address);
            if (!addr)
                continue;
            if (Hypr.usingLua)
                Hypr.dispatch(`hl.dsp.window.close({ window = "address:0x${addr}" })`);
            else
                Hypr.dispatch(`closewindow address:0x${addr}`);
        }
    }

    function focusNextInActivity(delta: int): void {
        if (!root.enabled || !root.currentActivity)
            return;
        const act = root.currentActivity;
        const local = root.activeDesktop - act.startWs;
        const next = local + delta;
        if (next >= 0 && next < act.workspaceCount) {
            root.focusWorkspace(act.workspaceIds[next]);
            return;
        }
        // At activity edge: stay put unless cross-activity workspace cycling is enabled
        if (!GlobalConfig.activities.crossActivityWorkspaces)
            return;
        const acts = root.mappedActivities;
        const idx = root.currentActivityIndex;
        if (delta > 0) {
            if (idx + 1 < acts.length)
                root.focusWorkspace(acts[idx + 1].workspaceIds[0]);
        } else if (idx > 0) {
            const prev = acts[idx - 1];
            root.focusWorkspace(prev.workspaceIds[prev.workspaceCount - 1]);
        }
    }

    function focusWorkspaceByOffset(delta: int): void {
        if (root.enabled)
            root.focusNextInActivity(delta);
        else
            Hyprland.dispatch(`hl.dsp.focus({ workspace = "e${delta > 0 ? "+" : "-"}${Math.abs(delta)}" })`);
    }

    // ---- Desktops of an activity, from the overview ----------------------------------------------------
    // Hyprland numbers the desktops of every activity one after another, so adding or removing one renumbers all
    // the ones after it. Their windows are moved along: otherwise they would end up on another activity's desktop.
    readonly property int maxDesktops: 10
    // The desktop just added from the overview: its card grows in (reset after a moment, so a later opening does not)
    property int addedWs: -1

    // The windows on desktops from `ws` on (special workspaces have negative ids and stay), farthest desktop first
    function windowsFrom(ws: int): var {
        return Hyprland.toplevels.values.filter(t => t.address && root.desktopOf(t.workspace?.id ?? -1) >= ws && (t.workspace?.id ?? -1) > 0).map(t => ({
                    address: t.address,
                    ws: t.workspace.id
                })).sort((a, b) => root.desktopOf(b.ws) - root.desktopOf(a.ws));
    }

    // Moves the windows `delta` desktops. Going up, the farthest first so none lands on a desktop still occupied;
    // going down, the nearest first
    function moveShifted(wins: var, delta: int): void {
        const ordered = delta > 0 ? wins : wins.slice().reverse();
        for (const w of ordered)
            Hyprland.dispatch(`hl.dsp.window.move({ window = "address:0x${w.address}", workspace = "${w.ws + delta}", follow = false })`);
    }

    // Some app is pinned to this desktop (a rule of Settings → Activities), open or not
    function wsHasRule(ws: int): bool {
        const rules = GlobalConfig.activities.appRules.values;
        for (let i = 0; i < rules.length; i++) {
            if ((rules[i].classMatch || "").trim() && !root.isActivityRule(rules[i]) && root.workspaceForRule(rules[i]) === ws)
                return true;
        }
        return false;
    }

    // One more desktop at the end of the activity
    function addDesktop(activityId: string): void {
        const act = root.activityById(activityId);
        const entry = root.activityEntry(activityId);
        if (!act || !entry || act.workspaceCount >= root.maxDesktops)
            return;
        const at = act.endWs + 1;
        const active = root.activeDesktop;
        const wins = root.windowsFrom(at);
        root.addedWs = at;
        addedTimer.restart();
        entry.workspaceCount = act.workspaceCount + 1;
        root.moveShifted(wins, 1);
        root.syncSoon();
        // Stay on the same desktop, which now has another number
        if (active >= at)
            root.focusWorkspace(active + 1);
    }

    // Removes an empty desktop of the activity (never the last one, nor one an app is pinned to). False when it is
    // not possible
    function removeDesktop(activityId: string, ws: int): bool {
        const act = root.activityById(activityId);
        const entry = root.activityEntry(activityId);
        if (!act || !entry || act.workspaceCount <= 1)
            return false;
        const pos = act.workspaceIds.indexOf(ws);
        if (pos < 0 || root.wsHasRule(ws) || Hyprland.toplevels.values.some(t => root.desktopOf(t.workspace?.id ?? -1) === ws))
            return false;
        const active = root.activeDesktop;
        const wins = root.windowsFrom(ws + 1);
        // An app pinned to a later desktop of this activity keeps its desktop, one position lower
        const rules = GlobalConfig.activities.appRules.values;
        for (let i = 0; i < rules.length; i++) {
            if (rules[i].activityId === activityId && (rules[i].workspaceIndex || 0) > pos)
                rules[i].workspaceIndex = rules[i].workspaceIndex - 1;
        }
        entry.workspaceCount = act.workspaceCount - 1;
        root.moveShifted(wins, -1);
        root.syncSoon();
        if (active === ws)
            root.focusWorkspace(pos > 0 ? ws - 1 : ws);
        else if (active > ws)
            root.focusWorkspace(active - 1);
        return true;
    }

    function toggleOverview(): void {
        if (!root.enabled)
            return;
        root.overviewOpen = !root.overviewOpen;
    }

    function closeOverview(): void {
        root.overviewOpen = false;
    }

    function selectWorkspace(ws: int): void {
        root.focusWorkspace(ws);
        root.closeOverview();
    }

    function suspendFullscreenForOverview(): void {
        const tops = Hypr.focusedWorkspace?.toplevels?.values ?? [];
        for (let i = 0; i < tops.length; i++) {
            const t = tops[i];
            const mode = t.lastIpcObject?.fullscreen ?? 0;
            if (mode <= 1)
                continue;
            let raw = String(t.address ?? "");
            if (!raw)
                continue;
            const addr = raw.startsWith("0x") ? raw : `0x${raw}`;
            root.overviewFsPending = false;
            root.overviewFsAddr = addr;
            root.overviewFsMode = mode;
            root.overviewFsWs = t.workspace?.id ?? Hypr.activeWsId;
            root.setFullscreenState(addr, 0);
            return;
        }
    }

    // Hyprland 0.57 with a Lua config rejects the old "focuswindow/fullscreenstate" syntax
    function setFullscreenState(addr: string, mode: int): void {
        if (Hypr.usingLua)
            Hyprland.dispatch(`hl.dsp.window.fullscreen_state({ internal = ${mode}, client = ${mode}, window = "address:${addr}" })`);
        else {
            Hyprland.dispatch(`focuswindow address:${addr}`);
            Hyprland.dispatch(`fullscreenstate ${mode} ${mode}`);
        }
    }

    function restoreFullscreenAfterOverview(): void {
        const addr = root.overviewFsAddr;
        const mode = root.overviewFsMode;
        const ws = root.overviewFsWs;
        if (!addr || mode <= 1)
            return;
        // fullscreenstate acts on the focused window: wait until the user is back there.
        if (Hypr.activeWsId !== ws) {
            root.overviewFsPending = true;
            return;
        }
        root.overviewFsPending = false;
        root.overviewFsAddr = "";
        root.overviewFsMode = 0;
        root.overviewFsWs = -1;
        const still = Hypr.toplevels.values.some(t => {
            const raw = String(t.address ?? "");
            const a = raw.startsWith("0x") ? raw : `0x${raw}`;
            return a === addr;
        });
        if (!still)
            return;
        root.setFullscreenState(addr, mode);
    }

    function registerOverviewCard(card: var): void {
        if (!card || root.overviewCards.includes(card))
            return;
        root.overviewCards = [...root.overviewCards, card];
    }

    function unregisterOverviewCard(card: var): void {
        root.overviewCards = root.overviewCards.filter(c => c !== card);
    }

    function hitTestOverviewWorkspace(globalPos: point): int {
        const cards = root.overviewCards;
        for (let i = 0; i < cards.length; i++) {
            const card = cards[i];
            if (!card)
                continue;
            try {
                if (card.containsDragPoint && card.containsDragPoint(globalPos))
                    return card.wsId;
            } catch (e) {}
        }
        return -1;
    }

    function finishWindowDrag(toplevel: var): void {
        const target = root.overviewDropTargetWs;
        root.overviewDropTargetWs = -1;
        if (!toplevel || target < 1)
            return;
        if (!root.canMoveWindowTo(toplevel, target))
            return;
        root.moveWindowToWorkspace(toplevel, target, false, false, true);
        // A game the overview took out of fullscreen gets it back where it is dropped, not on the desktop it left
        // (it stayed tiled and resized there, and WoW drew black), and keeps the focus instead of the window
        // already on that desktop
        const addr = root.normalizeAddress(toplevel.address);
        const wasFullscreen = addr !== "" && addr === root.normalizeAddress(root.overviewFsAddr);
        if (wasFullscreen)
            root.overviewFsWs = target;
        // Defer focus so Hyprland can apply the move first
        Qt.callLater(() => {
            root.selectWorkspace(root.desktopOf(target));
            if (wasFullscreen)
                Hyprland.dispatch(`hl.dsp.focus({ window = "address:0x${addr}" })`);
        });
    }

    onOverviewOpenChanged: {
        // While it is open, the close-window keys close the hovered thumbnail instead of the hidden active window
        // (Keybinds points them at sylenara:overviewCloseWindow and puts them back on close)
        root.overviewHoveredAddress = "";
        if (root.overviewOpen) {
            Keybinds.bindTemporarily("closeWindow", 'hl.dsp.global("sylenara:overviewCloseWindow")');
            root.suspendFullscreenForOverview();
            return;
        }
        Keybinds.restoreBind("closeWindow");
        root.overviewDropTargetWs = -1;
        root.overviewDragToplevel = null;
        root.overviewCards = [];
        root.restoreFullscreenAfterOverview();
    }

    function escapeClassRegex(s: string): string {
        // Hyprland window_rule class match is RE2 regex (not Lua patterns).
        // Literals become (?i)^…$ so Cursor/cursor both match; user ^regex is kept as-is.
        const raw = s || "";
        if (raw.startsWith("^"))
            return Strings.luaString(raw);
        const escaped = raw.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
        return Strings.luaString(`(?i)^${escaped}$`);
    }

    function generateRulesLua(): string {
        let out = "-- Auto-generated by Sylenara Activities. Do not edit.\n\n";

        const total = Math.max(1, root.totalWorkspaces);
        // One workspace per desktop and monitor, each tied to its monitor
        const names = root.monitorNames.length > 0 ? root.monitorNames : [""];
        for (let m = 0; m < names.length; m++) {
            for (let i = 1; i <= total; i++) {
                const mon = names[m] ? `, monitor = \"${Strings.luaString(names[m])}\"` : "";
                out += `hl.workspace_rule({ workspace = "${m * root.slotStep + i}"${mon}, persistent = true })\n`;
            }
        }

        out += "\n";

        const rules = GlobalConfig.activities.appRules.values;
        for (let i = 0; i < rules.length; i++) {
            const rule = rules[i];
            const cls = (rule.classMatch || "").trim();
            // Pinned to an activity: no Hyprland rule, it opens where you are and is brought into its activity
            // when it opens out of it (enforceOpenWindows)
            if (!cls || root.isActivityRule(rule))
                continue;
            const ws = root.workspaceForRule(rule);
            const name = `sylenara-activity-${i}-${Strings.luaString(cls).replace(/[^a-zA-Z0-9_-]/g, "_")}`;
            // No "silent": opening a pinned app also focuses its workspace
            out += `hl.window_rule({\n`;
            out += `    name = "${name}",\n`;
            out += `    match = { class = "${root.escapeClassRegex(cls)}" },\n`;
            out += `    workspace = "${ws}",\n`;
            out += `})\n`;
        }

        return out;
    }

    function applyRules(): void {
        if (!root.enabled) {
            rulesFile.setText("-- Auto-generated by Sylenara Activities (disabled).\n");
            Quickshell.execDetached(["hyprctl", "reload"]);
            return;
        }
        rulesFile.setText(root.generateRulesLua());
        Quickshell.execDetached(["hyprctl", "reload"]);
        enforceTimer.restart();
    }

    function syncSoon(): void {
        syncTimer.restart();
    }

    function ensurePrincipal(): void {
        const list = GlobalConfig.activities.activities;
        const values = list.values;
        for (let i = 0; i < values.length; i++) {
            if ((values[i].id || "") === "principal")
                return;
        }
        list.insert(0, {
            id: "principal",
            name: "Home",
            icon: "home",
            workspaceCount: 2
        });
    }

    Timer {
        id: addedTimer

        interval: 1000
        onTriggered: root.addedWs = -1
    }

    Timer {
        id: syncTimer

        interval: 300
        onTriggered: root.applyRules()
    }

    Timer {
        id: enforceTimer

        interval: 250
        onTriggered: {
            const addr = root.enforceFollowAddress;
            root.enforceFollowAddress = "";
            root.enforceOpenWindows(addr);
        }
    }

    // Apps often set class after map; a short retry catches late titles/classes
    Timer {
        id: enforceRetryTimer

        interval: 700
        onTriggered: root.enforceOpenWindows("")
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (!root.enabled)
                return;
            const n = event.name || "";
            if (n.endsWith("v2"))
                return;
            if (n === "openwindow") {
                // openwindow>>ADDRESS,workspace,class,title — follow only this window
                const addr = String(event.data || "").split(",")[0] || "";
                root.enforceFollowAddress = addr;
                enforceTimer.restart();
                enforceRetryTimer.restart();
            } else if (n === "movewindow") {
                enforceTimer.restart();
                enforceRetryTimer.restart();
            } else if (n === "workspace" || n === "focusedmon") {
                linkTimer.restart();
            } else if (n === "monitoradded" || n === "monitorremoved") {
                // A monitor more or less: its workspaces and rules change
                root.syncSoon();
                linkTimer.restart();
            }
        }
    }

    Timer {
        id: styleApplyTimer

        interval: 40
        onTriggered: root.applyStyleForActivity(root.styleTargetId())
    }

    Timer {
        id: styleVerifyTimer

        interval: 200
        onTriggered: {
            const want = root.pendingVerifyMode;
            if (!want)
                return;
            const wantLight = want === "light";
            if (wantLight === Colours.currentLight)
                return;
            // Give up instead of respawning the apply python forever: a bad
            // persisted scheme will never converge and silently burn CPU.
            if (root.styleRetries >= 3) {
                root.styleRetries = 0;
                root.pendingVerifyMode = "";
                console.warn("Activities: style mode did not converge after retries; verify aborted");
                return;
            }
            root.styleRetries++;
            // scheme.json lost a race or FileView lagged — force another apply
            root.lastAppliedStyleKey = "";
            root.applyStyleForActivity(root.styleTargetId());
        }
    }

    Process {
        id: styleApplyProc

        property int gen: 0
        // Drain stdout; the result comes from the exit code (Process has no exitCode property —
        // reading one gave undefined, so every apply counted as failed and was never deduplicated)
        stdout: StdioCollector {}
        // A run cancelled for a newer one ends by SIGTERM: not a failure, the newer run decides
        onExited: (code, status) => {
            if (status === 1 && code === 15)
                return;
            root.onStyleApplyFinished(styleApplyProc.gen, code);
        }
    }

    Connections {
        target: GlobalConfig.activities

        function onEnabledChanged(): void {
            root.syncSoon();
            root.lastAppliedStyleKey = "";
            root.applyCurrentStyleSoon();
        }
    }

    Connections {
        target: root

        function onActiveWsIdChanged(): void {
            if (root.overviewFsPending && !root.overviewOpen && Hypr.activeWsId === root.overviewFsWs)
                root.restoreFullscreenAfterOverview();
            const id = root.styleTargetId();
            if (id === root.lastStyleActivityId)
                return;
            root.applyCurrentStyleSoon();
        }
    }

    Connections {
        target: GlobalConfig.activities.activities

        function onCountChanged(): void {
            root.ensurePrincipal();
            root.syncSoon();
        }
    }

    Connections {
        target: GlobalConfig.activities.appRules

        function onCountChanged(): void {
            root.syncSoon();
        }
    }

    // Read before the first style apply (blockLoading), so a forced dark mode does not flash the light look at startup
    FileView {
        id: darkModeFile

        path: `${Paths.state}/dark-mode.json`
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                root.forceDark = !!JSON.parse(text()).forceDark;
            } catch (e) {
                root.forceDark = false;
            }
        }
    }

    IpcHandler {
        function toggle(): string {
            root.setForceDark(!root.forceDark);
            return root.forceDark ? "on" : "off";
        }

        function enable(): string {
            root.setForceDark(true);
            return "on";
        }

        function disable(): string {
            root.setForceDark(false);
            return "off";
        }

        function status(): string {
            return root.forceDark ? "on" : "off";
        }

        target: "darkMode"
    }

    FileView {
        id: rulesFile

        printErrors: false
        path: root.rulesPath
    }

    Component.onCompleted: Qt.callLater(() => {
        if (!GlobalConfig.activities.enabled)
            GlobalConfig.activities.enabled = true;
        root.ensurePrincipal();
        root.applyRules();
        root.ensurePrincipalStyle();
        root.applyCurrentStyleSoon();
    })
}
