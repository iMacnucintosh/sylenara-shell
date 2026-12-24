pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Sylenara
import Sylenara.Config
import Sylenara.I18n
import qs.utils

// Connecting a Bluetooth device from a single button. A device that was never paired (a new mouse, headset…)
// cannot just connect: it is paired first, then trusted (so it reconnects by itself next time) and connected.
// scripts/bluetooth-pair.py does it: BlueZ only pairs with an agent that answers its questions, and the helper is
// that agent for the length of the pairing (for that device only), with the adapter pairable meanwhile.
// A keyboard is given a code to type on it: the helper prints it and it is shown here (pairingCode, and a toast
// that stays until the pairing ends).
Singleton {
    id: root

    // The device being paired, by its D-Bus path ("" = none)
    property string pairingPath: ""
    property string pairingName: ""
    // The code to type on the keyboard being paired ("" = none asked)
    property string pairingCode: ""
    property Toast codeToast: null

    function toggle(device: BluetoothDevice): void {
        if (!device)
            return;
        if (device.connected) {
            device.connected = false;
            return;
        }
        if (device.paired) {
            device.connected = true;
            return;
        }
        if (root.pairingPath !== "" || device.pairing)
            return;
        root.pairingPath = device.dbusPath;
        root.pairingName = device.name || device.address;
        pairProc.command = ["python3", "-I", Quickshell.shellPath("scripts/bluetooth-pair.py"), device.dbusPath];
        pairProc.running = true;
    }

    // A toast when a device has just connected (Settings → Notifications → Toasts). Only on the change: the devices
    // already connected when the shell starts do not announce themselves
    function announce(device: BluetoothDevice): void {
        if (!device?.connected || !GlobalConfig.utilities.toasts.bluetoothConnected)
            return;
        const name = device.name || device.address;
        const body = device.batteryAvailable ? Tr.tr("%1 · %2% battery").arg(name).arg(Math.round(device.battery * 100)) : name;
        Toaster.toast(Tr.tr("Bluetooth device connected"), body, Icons.getBluetoothIcon(device.icon));
    }

    Instantiator {
        model: Bluetooth.devices

        delegate: Connections {
            required property BluetoothDevice modelData

            target: modelData

            function onConnectedChanged(): void {
                root.announce(modelData);
            }
        }
    }

    // A device being paired from here (the button shows it as busy)
    function isPairing(device: BluetoothDevice): bool {
        return !!device && (device.pairing || device.dbusPath === root.pairingPath);
    }

    Process {
        id: pairProc

        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/^code (\d+)$/);
                if (!m || m[1] === root.pairingCode)
                    return;
                root.pairingCode = m[1];
                root.codeToast?.close();
                root.codeToast = Toaster.toast(Tr.tr("Type %1 on %2").arg(m[1]).arg(root.pairingName), Tr.tr("Then press Enter on that keyboard."), "keyboard", Toast.Info, 60000);
                root.codeToast.lock(root);
            }
        }
        stderr: StdioCollector {
            id: pairErr
        }
        onExited: code => {
            root.codeToast?.unlock(root);
            root.codeToast?.close();
            root.codeToast = null;
            root.pairingCode = "";
            if (code !== 0)
                Toaster.toast(Tr.tr("Could not connect %1").arg(root.pairingName), Tr.tr("Put it in pairing mode and try again. A keyboard asks you to type a code on it: type it and press Enter."), "bluetooth_disabled", Toast.Warning);
            if (code !== 0 && pairErr.text.trim() !== "")
                console.warn(`BluetoothConnect: ${root.pairingName}: ${pairErr.text.trim()}`);
            root.pairingPath = "";
            root.pairingName = "";
        }
    }
}
