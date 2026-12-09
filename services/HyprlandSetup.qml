pragma Singleton

import Quickshell
import Quickshell.Io
import Sylenara
// After an update, brings Sylenara's block in hyprland.lua up to date with what the new version adds (no window
// borders, say): scripts/setup-hyprland.py --refresh, once per version. A configuration without the block (hooked
// up by hand) is left alone. Hyprland reloads the file by itself.
Singleton {
    id: root

    Process {
        running: CUtils.version !== ""
        command: ["python3", Quickshell.shellPath("scripts/setup-hyprland.py"), "--refresh", CUtils.version]
        stdinEnabled: false
    }
}
