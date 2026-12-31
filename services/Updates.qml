pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Sylenara
import Sylenara.Config
import Sylenara.I18n
import Sylenara.Services
Singleton {
    id: root

    readonly property var cfg: GlobalConfig.utilities.updates
    readonly property bool checkArch: cfg.checkArch
    readonly property bool checkAur: cfg.checkAur
    readonly property bool checkFlatpak: cfg.checkFlatpak
    readonly property string aurWrapper: cfg.aurWrapper || "yay"
    readonly property int pollIntervalMinutes: Math.max(1, cfg.pollIntervalMinutes || 30)
    readonly property bool notificationsEnabled: cfg.notifications
    readonly property bool allowSingleModification: cfg.allowSingleModification

    property list<var> packages: []
    property bool busy: false
    property bool installing: false
    property string statusMessage: ""
    // Status glyph above the bar count; refresh action buttons use autorenew
    readonly property string glyph: "refresh"
    property string statusIcon: "refresh"
    property string error: ""
    property string authError: ""
    property real downloadSizeMb: 0
    property bool showSingleWarning: false
    property string pendingNexusPageId: ""
    // Sub page to open inside pendingNexusPageId (-1 = none)
    property int pendingNexusSubPageIdx: -1
    // "background" | "logged" while the password UI is open
    property string pendingMode: ""
    property string installMode: ""
    property list<string> logLines: []
    property bool logVisible: false
    property int lastExitCode: 0
    // Ephemeral; cleared after writing to the update script stdin
    property string _authPw: ""
    // The one entry being updated on its own (null for the whole system), from the password to the end
    property var singleTarget: null

    // Everything that can be updated: the system's packages, then Sylenara's own and its extensions
    readonly property var entries: [...packages, ...SylenaraUpdates.entries]
    readonly property int count: entries.length
    readonly property bool hasUpdates: count > 0
    // When the last check ended (ms since the epoch; 0 = not checked yet)
    property real lastChecked: 0
    readonly property bool anyUpdates: hasUpdates
    // Set while an update that includes the shell runs: it restarts the shell when it ends
    property bool _shellUpdating: false
    readonly property bool awaitingPassword: pendingMode.length > 0
    readonly property string downloadSizeLabel: root.humanize(downloadSizeMb)

    readonly property string scriptPath: `${Quickshell.shellDir}/scripts/check-system-updates.py`
    readonly property string updateScriptPath: `${Quickshell.shellDir}/scripts/run-system-update.sh`

    function humanize(mib: real): string {
        if (!mib || mib <= 0)
            return "";
        const units = ["MiB", "GiB", "TiB"];
        let v = mib;
        let i = 0;
        while (v >= 1024 && i < units.length - 1) {
            v /= 1024;
            i++;
        }
        return `${v.toFixed(2)} ${units[i]}`;
    }

    function refresh(): void {
        if (checkProc.running || root.installing)
            return;
        root.checkReboot(false);
        // Sylenara and its extensions, on the same refresh as the packages
        SylenaraUpdates.check();
        root.busy = true;
        root.error = "";
        root.statusMessage = Tr.tr("Checking for updates…");
        root.statusIcon = "refresh";
        // The list stays until the new one arrives (emptying it here made it vanish for the whole check)

        const args = ["python3", root.scriptPath];
        if (root.checkArch)
            args.push("--arch");
        if (root.checkAur)
            args.push("--aur", root.aurWrapper);
        if (root.checkFlatpak)
            args.push("--flatpak");
        if (!root.checkArch && !root.checkAur && !root.checkFlatpak) {
            root.busy = false;
            root.statusMessage = Tr.tr("No update sources enabled");
            root.statusIcon = "info";
            return;
        }
        checkProc.command = args;
        checkTimeout.restart();
        checkProc.running = true;
    }

    function stop(): void {
        checkTimeout.stop();
        if (checkProc.running)
            checkProc.running = false;
        root.busy = false;
        root.statusMessage = root.hasUpdates ? root.summaryText() : "";
        root.statusIcon = root.hasUpdates ? root.glyph : "check_circle";
        poll.restart();
    }

    function summaryText(): string {
        if (!root.hasUpdates)
            return Tr.tr("System is up to date");
        if (root.downloadSizeLabel)
            return Tr.trN("%n update available (%1)", "%n updates available (%1)", root.count).arg(root.downloadSizeLabel);
        return Tr.trN("%n update available", "%n updates available", root.count);
    }

    // shellCmd refers to its values as "$1", "$2"…: they go as arguments, never inside the script (JSON.stringify
    // is JavaScript quoting, not the shell's: "$(…)" in a value would run)
    function runInTerminal(shellCmd: string, message: string, values: var): void {
        root.statusMessage = message;
        root.statusIcon = "terminal";
        Quickshell.execDetached([...GlobalConfig.general.apps.terminal, "bash", "-c", root._terminalScript(shellCmd), "bash", ...(values ?? [])]);
        // Re-check after a delay so the list refreshes once the user closes the terminal
        Qt.callLater(() => poll.restart());
        refreshTimer.restart();
    }

    function _terminalScript(shellCmd: string): string {
        // Our own texts, in single quotes (nothing expands inside them)
        const banner = Tr.tr("##### Sylenara updates #####").replace(/'/g, "'\\''");
        const close = Tr.tr("Press any key to close…").replace(/'/g, "'\\''");
        return `printf '%s\\n' '${banner}'; ${shellCmd}; echo; read -n 1 -p '${close}'`;
    }

    function buildUpdateArgs(): var {
        const args = [root.updateScriptPath];
        if (root.checkAur) {
            args.push("--aur", root.aurWrapper);
            const flags = `${root.cfg.aurFlags || ""}`.trim().split(/\s+/).filter(f => f.length);
            for (let i = 0; i < flags.length; i++)
                args.push("--aur-flag", flags[i]);
        } else if (root.checkArch) {
            args.push("--arch");
        }
        if (root.checkFlatpak) {
            args.push("--flatpak");
            const flags = `${root.cfg.flatpakFlags || ""}`.trim().split(/\s+/).filter(f => f.length);
            for (let i = 0; i < flags.length; i++)
                args.push("--flatpak-flag", flags[i]);
        }
        if (!root.checkAur && !root.checkArch && !root.checkFlatpak)
            args.push("--arch");
        // Sylenara and its extensions, after the system. Its packages may also be among the system's (from its
        // package repository): the installer then finishes what comes after them (the login screen, its setup)
        const family = root.packages.filter(p => SylenaraUpdates.familyPackages.includes(p.name));
        if (SylenaraUpdates.updates.length || family.length)
            args.push("--sylenara");
        for (const e of SylenaraUpdates.extensions)
            args.push("--extension", e.id);
        root._shellUpdating = !!SylenaraUpdates.shell || family.some(p => p.name === "sylenara-shell-git");
        return args;
    }

    function appendLog(line: string): void {
        if (!line.length)
            return;
        const next = root.logLines.slice();
        next.push(line);
        while (next.length > 500)
            next.shift();
        root.logLines = next;
    }

    function requestUpdateSystem(mode: string): void {
        if (root.busy || root.installing || root.awaitingPassword)
            return;
        if (mode !== "background" && mode !== "logged")
            return;
        root.singleTarget = null;
        root.authError = "";
        root.pendingMode = mode;
    }

    function cancelPassword(): void {
        root.pendingMode = "";
        root.authError = "";
        if (!root.installing)
            root.singleTarget = null;
    }

    // Whether this entry is being updated now (alone, or with the rest of the system)
    function isUpdating(entry: var): bool {
        if (!root.installing || !entry)
            return false;
        const t = root.singleTarget;
        return !t || (t.name === entry.name && t.source === entry.source);
    }

    // What updates one entry, through run-system-update.sh (the same askpass in memory as the whole system)
    function _singleArgs(pkg: var): var {
        const src = pkg.source || "";
        if (src === "SYLENARA") {
            root._shellUpdating = !!SylenaraUpdates.shell;
            return [root.updateScriptPath, "--sylenara"];
        }
        if (src === "EXTENSION")
            return [root.updateScriptPath, "--extension", pkg.id];
        if (src === "AUR")
            return [root.updateScriptPath, "--aur-package", root.aurWrapper, pkg.name];
        return [root.updateScriptPath, "--package", pkg.name];
    }

    function confirmPassword(password: string): void {
        if (!root.awaitingPassword || root.installing)
            return;
        const pw = password || "";
        if (!pw.length) {
            root.authError = Tr.tr("Password required");
            return;
        }
        root.authError = "";
        root.installMode = root.pendingMode;
        root.installing = true;
        // What this update installs is read from pacman's log from here on (scripts/reboot-advice.py)
        root.installStartedAt = Date.now() / 1000 - 5;
        root.logLines = [];
        root.logVisible = root.installMode === "logged";
        root.lastExitCode = 0;
        root.error = "";
        root.statusMessage = root.singleTarget ? Tr.tr("Updating %1…").arg(root.singleTarget.name) : Tr.tr("Updating system…");
        root.statusIcon = "install_desktop";
        root.appendLog(Tr.tr("Authenticating…"));

        root._authPw = pw;
        // Ensure stdin is open for this attempt (closed after writing so sudo cannot hang)
        authProc.stdinEnabled = true;
        authProc.command = ["sudo", "-S", "-v"];
        authTimeout.restart();
        authProc.running = true;
    }

    function stopInstall(): void {
        authTimeout.stop();
        installTimeout.stop();
        if (authProc.running)
            authProc.running = false;
        if (installProc.running)
            installProc.running = false;
        root._authPw = "";
        root.installing = false;
        root.installMode = "";
        root.pendingMode = "";
        root.singleTarget = null;
        root.statusMessage = root.hasUpdates ? root.summaryText() : "";
        root.statusIcon = root.hasUpdates ? root.glyph : "check_circle";
        root.appendLog(Tr.tr("Update cancelled."));
    }

    function onAuthFinished(code: int): void {
        authTimeout.stop();
        if (code !== 0) {
            root._authPw = "";
            root.installing = false;
            root.installMode = "";
            // What sudo actually said (never contains the password): kept in the update log so a
            // rejection that is not a wrong password can be told apart
            const said = `${authErrCollector.text}`.split("\n").map(l => l.trim()).filter(l => l && !/^\[sudo\]/.test(l));
            for (const l of said)
                root.appendLog(`sudo: ${l}`);
            const low = said.join(" ").toLowerCase();
            const locked = low.includes("locked") || low.includes("bloquead");
            const wrong = /incorrect|try again|lo siento|pruebe|incorrecto|intento/.test(low);
            root.authError = locked
                ? Tr.tr("Too many failed attempts. Wait a minute and try again.")
                : (wrong || said.length === 0) ? Tr.tr("Incorrect password")
                : Tr.tr("Authentication failed: %1").arg(said[said.length - 1]);
            root.statusMessage = root.hasUpdates ? root.summaryText() : "";
            root.statusIcon = root.hasUpdates ? root.glyph : "check_circle";
            Toaster.toast(Tr.tr("Authentication failed"), root.authError, "gpp_bad", Toast.Error);
            // Keep pendingMode so the password UI stays open for retry
            return;
        }
        // Auth OK — hand password to the update script over stdin (in-memory askpass helper)
        root.pendingMode = "";
        root.appendLog(root.singleTarget ? Tr.tr("Updating %1…").arg(root.singleTarget.name) : Tr.tr("Starting system update…"));
        if (root.installMode === "background")
            Toaster.toast(Tr.tr("Updating system"), Tr.tr("Running in the background…"), "install_desktop");
        installProc.stdinEnabled = true;
        installProc.command = root.singleTarget ? root._singleArgs(root.singleTarget) : root.buildUpdateArgs();
        installTimeout.restart();
        installProc.running = true;
    }

    function onInstallFinished(code: int): void {
        installTimeout.stop();
        const wasBackground = root.installMode === "background";
        const single = root.singleTarget;
        root._authPw = "";
        root.lastExitCode = code;
        root.installing = false;
        root.installMode = "";
        root.singleTarget = null;
        if (code === 0 && single) {
            root.appendLog(Tr.tr("Update finished successfully."));
            // Out of the list right away; the check that follows confirms it
            root.packages = root.packages.filter(p => !(p.name === single.name && p.source === single.source));
            Toaster.toast(Tr.tr("%1 updated").arg(single.name), "", "check_circle");
            root.checkReboot(true);
        } else if (code === 0) {
            root.appendLog(Tr.tr("Update finished successfully."));
            // The toast waits for the restart check: one toast, with the restart buttons when it is needed
            root._toastAfterRebootCheck = true;
            root.checkReboot(true);
        } else {
            root.appendLog(Tr.tr("Update failed (exit %1).").arg(code));
            // Background has no Nexus log panel — surface the last stderr lines in the toast
            let detail = Tr.tr("See the log for details.");
            if (wasBackground && root.logLines.length) {
                const tail = root.logLines.slice(-4).join("\n").trim();
                if (tail.length)
                    detail = tail;
            }
            Toaster.toast(Tr.tr("Update failed"), detail, "error", Toast.Error);
        }
        root.statusIcon = root.glyph;
        root.refresh();
        SylenaraUpdates.check();
        // The shell itself was replaced: start the new one (what runs now is the old one)
        if (code === 0 && root._shellUpdating)
            Quickshell.execDetached(["sh", "-c", "sleep 3; PATH=\"$HOME/.local/bin:$PATH\" exec syl shell -r -d"]);
        root._shellUpdating = false;
    }

    // One entry on its own, without a terminal: the password dialog, then the row shows it updating and leaves the
    // list when it is done. A Flatpak needs no password.
    function updatePackage(pkg: var): void {
        if (!pkg || root.busy || root.installing || root.awaitingPassword)
            return;
        const src = pkg.source || "";
        if (src !== "SYLENARA" && src !== "EXTENSION" && !src.startsWith("FLATPAK") && !root.allowSingleModification) {
            root.showSingleWarning = true;
            return;
        }
        root.singleTarget = pkg;
        root.authError = "";
        if (!src.startsWith("FLATPAK")) {
            root.pendingMode = "logged";
            return;
        }
        root.installMode = "logged";
        root.installing = true;
        root.installStartedAt = Date.now() / 1000 - 5;
        root.logLines = [];
        root.logVisible = true;
        root.error = "";
        root.statusMessage = Tr.tr("Updating %1…").arg(pkg.name);
        root.statusIcon = "install_desktop";
        root._authPw = "";
        installProc.stdinEnabled = false;
        installProc.command = ["flatpak", "update", "-y", "--noninteractive", pkg.from || pkg.name];
        installTimeout.restart();
        installProc.running = true;
    }

    function uninstallPackage(pkg: var): void {
        if (!pkg)
            return;
        const src = pkg.source || "";
        const message = Tr.tr("Uninstalling %1…").arg(pkg.name);
        if (src.startsWith("FLATPAK"))
            root.runInTerminal(`flatpak remove "$1"`, message, [pkg.from]);
        else if (src === "AUR")
            root.runInTerminal(`"$1" -R "$2"`, message, [root.aurWrapper, pkg.name]);
        else
            root.runInTerminal(`sudo pacman -R "$1"`, message, [pkg.name]);
    }

    function showPackageInfo(pkg: var): void {
        if (!pkg)
            return;
        if (pkg.source === "SYLENARA" || pkg.source === "EXTENSION") {
            root.openPackageUrl(pkg);
            return;
        }
        const src = pkg.source || "";
        const pause = `read -n 1 -p "$2"`;
        const cmd = src.startsWith("FLATPAK") ? `flatpak info "$1"; ${pause}` : src === "AUR" ? `"$3" -Sii "$1"; ${pause}` : `pacman -Sii "$1"; ${pause}`;
        const what = src.startsWith("FLATPAK") ? pkg.from : pkg.name;
        Quickshell.execDetached([...GlobalConfig.general.apps.terminal, "bash", "-c", cmd, "bash", what, Tr.tr("Press any key to close…"), root.aurWrapper]);
    }

    function openPackageUrl(pkg: var): void {
        if (pkg?.url)
            Quickshell.execDetached(["xdg-open", pkg.url]);
    }

    function cleanupOrphans(): void {
        root.runInTerminal("sudo pacman -Rns $(pacman -Qtdq)", Tr.tr("Cleaning orphans…"), []);
    }

    function prepareNexus(): void {
        // PageRegistry is order-sensitive; pass the page id and let Nexus
        // resolve it (a hardcoded index used to drift and opened Audio after
        // the Display page landed before Updates).
        root.pendingNexusPageId = "updates";
    }

    function maybeNotify(list: list<var>): void {
        if (!root.notificationsEnabled)
            return;
        if (!GlobalConfig.utilities.toasts.updatesAvailable)
            return;
        const next = list.map(p => `${p.name} > ${p.to}`);
        const prev = (root.cfg.lastList || "").split("\n").filter(l => l.length);
        const diff = next.filter(l => !prev.includes(l));
        root.cfg.lastList = next.join("\n");
        if (diff.length <= 0)
            return;
        const body = diff.slice(0, 8).join("\n") + (diff.length > 8 ? "\n…" : "");
        Toaster.toast(Tr.trN("%n new update", "%n new updates", diff.length), body, root.glyph);
    }

    function onCheckFinished(code: int, text: string): void {
        const pkgs = [];
        let size = 0;
        for (const line of text.split("\n")) {
            const t = line.trim();
            if (!t.startsWith("{"))
                continue;
            try {
                const o = JSON.parse(t);
                pkgs.push(o);
                size += Number(o.size) || 0;
            } catch (e) {
                // skip bad lines
            }
        }
        root.packages = pkgs;
        root.downloadSizeMb = size;
        root.lastChecked = Date.now();
        root.busy = false;
        root.statusMessage = root.summaryText();
        root.statusIcon = root.hasUpdates ? root.glyph : "check_circle";
        if (code !== 0 && pkgs.length === 0) {
            root.error = Tr.tr("Update check failed");
            root.statusIcon = "error";
        }
        root.maybeNotify(pkgs);
        poll.restart();
    }

    function ensureStatusIcon(): void {
        const list = GlobalConfig.bar.statusIcons;
        const values = list.values;
        for (let i = 0; i < values.length; i++) {
            if (values[i].id === "updates")
                return;
        }
        // Insert after vpn when present, else append
        let at = values.length;
        for (let i = 0; i < values.length; i++) {
            if (values[i].id === "vpn") {
                at = i + 1;
                break;
            }
        }
        list.insert({
            id: "updates",
            enabled: true
        }, at);
    }

    // For other apps (Things marks the packages with a new version): the same list the bar and Nexus show
    IpcHandler {
        target: "updates"

        // [{ name, from, to, source, pkg?, id? }]: source ARCH | AUR | FLATPAK… | SYLENARA (pkg = its package) |
        // EXTENSION (id = the extension); `checking` while a check runs
        function list(): string {
            return JSON.stringify({
                checking: root.busy,
                installing: root.installing,
                entries: root.entries.map(e => ({ name: e.name, from: e.from ?? "", to: e.to ?? "", source: e.source ?? "", pkg: e.pkg ?? "", id: e.id ?? "" }))
            });
        }

        function refresh(): void {
            root.refresh();
        }
    }

    Component.onCompleted: {
        root.ensureStatusIcon();
        root.refresh();
    }

    // ---- Restart recommended after an update --------------------------------------------------------------------
    // A new kernel (the running one's modules are gone) or system pieces that only take effect after a restart
    // (firmware, microcode, systemd, glibc, the graphics drivers). Remembered until the next boot.
    property bool rebootKernel: false
    property var rebootPackages: []
    readonly property bool rebootRecommended: rebootKernel || rebootPackages.length > 0
    property real installStartedAt: 0
    property bool _toastAfterRebootCheck: false

    function checkReboot(afterUpdate: bool): void {
        if (rebootProc.running)
            return;
        const args = afterUpdate && root.installStartedAt > 0 ? ["record", "--since", String(Math.floor(root.installStartedAt))] : ["check"];
        rebootProc.command = ["python3", "-I", Quickshell.shellPath("scripts/reboot-advice.py")].concat(args);
        rebootProc.running = true;
    }

    function restartNow(): void {
        const command = GlobalConfig.session.commands.reboot;
        if (!SessionManager.exec(command))
            Quickshell.execDetached(command);
    }

    function _finishedToast(): void {
        if (!root.rebootRecommended) {
            Toaster.toast(Tr.tr("System updated"), Tr.tr("All updates were installed."), "check_circle");
            return;
        }
        const message = root.rebootKernel ? Tr.tr("A new kernel was installed, a restart is recommended to use it.") : Tr.tr("%1 were updated, a restart is recommended to use them.").arg(root.rebootPackages.join(", "));
        const toast = Toaster.toast(Tr.tr("System updated"), message, "restart_alt", Toast.Info, 0, "", [Tr.tr("Later"), Tr.tr("Restart now")]);
        toast.actionTriggered.connect(index => {
            if (index === 1)
                root.restartNow();
        });
    }

    Process {
        id: rebootProc

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    root.rebootKernel = !!data.kernel;
                    root.rebootPackages = Array.isArray(data.packages) ? data.packages : [];
                } catch (e) {}
            }
        }
        onExited: {
            if (root._toastAfterRebootCheck) {
                root._toastAfterRebootCheck = false;
                root._finishedToast();
            }
        }
    }

    Timer {
        id: poll
        interval: root.pollIntervalMinutes * 60 * 1000
        repeat: true
        running: root.checkArch || root.checkAur || root.checkFlatpak
        onTriggered: root.refresh()
    }

    Timer {
        id: refreshTimer
        interval: 90 * 1000
        repeat: false
        onTriggered: root.refresh()
    }

    // Safety net if a check hangs (e.g. package helper blocking on stdin)
    Timer {
        id: checkTimeout
        interval: 120 * 1000
        repeat: false
        onTriggered: {
            if (!root.busy)
                return;
            root.stop();
            root.error = Tr.tr("Update check timed out");
            root.statusMessage = root.error;
            root.statusIcon = "error";
        }
    }

    Process {
        id: checkProc
        stdout: StdioCollector {
            onStreamFinished: {
                checkTimeout.stop();
                root.onCheckFinished(checkProc.exitCode ?? 0, text);
            }
        }
        stderr: StdioCollector {}
    }

    Process {
        id: authProc
        stdinEnabled: true
        stdout: StdioCollector {}
        stderr: StdioCollector {
            id: authErrCollector
        }
        onStarted: {
            authProc.write(root._authPw + "\n");
            // Close stdin so sudo -S cannot hang waiting for another password attempt
            authProc.stdinEnabled = false;
        }
        onExited: code => root.onAuthFinished(code)
    }

    Process {
        id: installProc
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => {
                // Heartbeat: the 45-min timer only fires when the install is
                // genuinely hung (no output for 45 min), not for long installs
                // — killing a live pacman mid-transaction could break the system.
                root.appendLog(data);
                installTimeout.restart();
            }
        }
        stderr: SplitParser {
            onRead: data => {
                root.appendLog(data);
                installTimeout.restart();
            }
        }
        onStarted: {
            // A Flatpak runs without a password (and without stdin)
            if (installProc.stdinEnabled)
                installProc.write(root._authPw + "\n");
            root._authPw = "";
            installProc.stdinEnabled = false;
        }
        onExited: code => root.onInstallFinished(code)
    }

    Timer {
        id: authTimeout
        interval: 20000
        repeat: false
        onTriggered: {
            if (!authProc.running)
                return;
            root.appendLog(Tr.tr("Authentication timed out."));
            authProc.running = false;
            root._authPw = "";
            root.installing = false;
            root.installMode = "";
            root.authError = Tr.tr("Authentication timed out. Wait a minute if the account was locked, then try again.");
            root.statusMessage = root.hasUpdates ? root.summaryText() : "";
            root.statusIcon = root.hasUpdates ? root.glyph : "check_circle";
            Toaster.toast(Tr.tr("Authentication failed"), root.authError, "gpp_bad", Toast.Error);
        }
    }

    // Safety net: AUR builds can be long — only kill when the install is
    // genuinely hung (registering no output for 45 min). Killing a live
    // elevated pacman mid-transaction could leave the system broken, so the
    // timer is restarted on every log line (see installProc readers).
    Timer {
        id: installTimeout
        interval: 45 * 60 * 1000
        repeat: false
        onTriggered: {
            if (!root.installing)
                return;
            root.appendLog(Tr.tr("Update timed out."));
            root.stopInstall();
            Toaster.toast(Tr.tr("Update failed"), Tr.tr("Timed out waiting for the package manager."), "error", Toast.Error);
        }
    }
}
