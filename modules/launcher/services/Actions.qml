pragma Singleton

import ".."
import QtQuick
import Quickshell
import Sylenara.Config
import Sylenara.I18n
import Sylenara.Services
import qs.services
import qs.utils
import qs.modules.nexus

Searcher {
    id: root

    function transformSearch(search: string): string {
        return search.slice(GlobalConfig.launcher.actionPrefix.length);
    }

    // For a plain search (no prefix): the commands with a word in their name that starts with what was typed
    // ("bloq" → Lock in Spanish), after the apps. By word, not fuzzy, so a single letter does not fill the list.
    function matchingWords(search: string): var {
        const q = root.fold(search.trim());
        if (q.length < 2)
            return [];
        return variants.instances.filter(a => root.fold(a.name).split(/\s+/).some(w => w.startsWith(q)));
    }

    // Lower case without accents, so "modo oscuro" and "MODO" or "configuración" and "configuracion" meet
    function fold(text: string): string {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    list: variants.instances
    useFuzzy: GlobalConfig.launcher.useFuzzy.actions

    Variants {
        id: variants

        model: {
            const enableDangerous = GlobalConfig.launcher.enableDangerousActions;
            const own = GlobalConfig.launcher.actions.values.filter(a => a.enabled && (enableDangerous || !a.dangerous));
            // Then the actions of the loaded extensions that want to be here (contributes.actions)
            const ext = Extensions.actions.filter(a => a.launcher).map(a => ({
                        name: a.name,
                        description: a.description,
                        icon: a.icon,
                        command: ["extensionAction", a.extId, a.id]
                    }));
            return own.concat(ext);
        }

        Action {}
    }

    component Action: QtObject {
        // Tells a command from an app in a mixed list of results
        readonly property bool isLauncherAction: true
        required property var modelData
        readonly property string name: modelData.name ? Tr.trMarked(modelData.name) : Tr.trCtx("Unnamed", "launcher action with no name")
        readonly property string desc: modelData.description ? Tr.trMarked(modelData.description) : Tr.trCtx("No description", "launcher action with no description")
        readonly property string icon: modelData.icon ?? "help_outline"
        readonly property list<string> command: modelData.command ?? []
        readonly property bool enabled: modelData.enabled ?? true
        readonly property bool dangerous: modelData.dangerous ?? false

        function onClicked(list: AppList): void {
            if (command.length === 0)
                return;

            if (command[0] === "autocomplete" && command.length > 1) {
                list.search.text = `${GlobalConfig.launcher.actionPrefix}${command[1]} `;
            } else if (command[0] === "toggleDarkMode") {
                // The moon of the quick settings: dark in every activity, without changing them
                list.screenState.launcher = false;
                Activities.setForceDark(!Activities.forceDark);
            } else if (command[0] === "restartShell") {
                // From a process of its own, which outlives the shell it restarts; with ~/.local/bin, where the
                // CLI may be and which is not on the shell's PATH
                list.screenState.launcher = false;
                Quickshell.execDetached(["sh", "-c", 'PATH="$HOME/.local/bin:$PATH"; exec syl shell -r -d']);
            } else if (command[0] === "screenshot" && ["open", "openFreeze", "openClip", "openFreezeClip"].includes(command[1])) {
                // The picker's own modes; it waits for the launcher to be gone, so a frozen screen does not catch it
                list.screenState.launcher = false;
                Quickshell.execDetached(["sh", "-c", 'sleep 0.35; exec qs -c sylenara ipc call picker "$1"', "_", command[1]]);
            } else if (command[0] === "extensionAction" && command.length > 2) {
                // Once the launcher is gone, like the picker above: the action may capture the screen
                list.screenState.launcher = false;
                Extensions.runActionLater(command[1], command[2], 350);
            } else if (command[0] === "openSettings") {
                // From the shell itself: the CLI is not always on the shell's PATH (~/.local/bin)
                list.screenState.launcher = false;
                WindowFactory.create();
            } else {
                list.screenState.launcher = false;
                if (!SessionManager.exec(command))
                    Quickshell.execDetached(command);
            }
        }
    }
}
