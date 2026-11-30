pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The colours of each activity's look, for the previews of Settings → Activities. The current activity's are
// the live ones (Colours); the others do not exist until you switch to them, so they are worked out without
// applying anything (scripts/preview-activity-colours.py), only while something wants them (`users` > 0)
// and again when an activity's look changes.
Singleton {
    id: root

    // How many previews are showing (each adds one while visible)
    property int users: 0
    // id → { mode, colours: { primary: "rrggbb", … }, key }
    property var looks: ({})
    property bool pending: false

    // The palette of an activity: { light, colour(name) → color }; null while it is being worked out
    function paletteFor(id: string): var {
        if (id === (Activities.currentActivity?.id ?? "") && !Colours.showPreview)
            return { light: Colours.light, colour: name => Colours.palette[`m3${name}`] };
        const look = root.looks[id];
        if (!look)
            return null;
        return { light: look.mode === "light", colour: name => `#${look.colours[name] ?? "000000"}` };
    }

    function lookOf(id: string): var {
        const s = Activities.resolveStyle(id);
        return { id: id, wallpaper: s.wallpaper, name: s.scheme, flavour: s.flavour, mode: s.mode, variant: s.variant };
    }

    function refresh(): void {
        if (root.users <= 0)
            return;
        const todo = [];
        for (const a of Activities.mappedActivities) {
            const look = root.lookOf(a.id);
            const key = [look.wallpaper, look.name, look.flavour, look.mode, look.variant].join("\x1f");
            if (root.looks[a.id]?.key !== key)
                todo.push(Object.assign(look, { key: key }));
        }
        if (!todo.length)
            return;
        if (proc.running) {
            root.pending = true;
            return;
        }
        proc.todo = todo;
        proc.command = ["python3", Quickshell.shellPath("scripts/preview-activity-colours.py"), JSON.stringify(todo)];
        proc.running = true;
    }

    onUsersChanged: refresh()

    Connections {
        function onStyleRevisionChanged(): void {
            debounce.restart();
        }

        function onMappedActivitiesChanged(): void {
            debounce.restart();
        }

        target: Activities
    }

    Connections {
        function onLightChanged(): void {
            debounce.restart();
        }

        target: Colours
    }

    Timer {
        id: debounce

        interval: 300
        onTriggered: root.refresh()
    }

    Process {
        id: proc

        property var todo: []

        stdinEnabled: false
        stdout: StdioCollector {
            onStreamFinished: {
                let out = {};
                try {
                    out = JSON.parse(text || "{}");
                } catch (e) {
                    console.warn("ActivityLooks: bad output:", e);
                }
                const looks = Object.assign({}, root.looks);
                for (const t of proc.todo) {
                    if (out[t.id])
                        looks[t.id] = Object.assign(out[t.id], { key: t.key });
                }
                root.looks = looks;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    console.warn("ActivityLooks:", text.trim());
            }
        }
        onExited: {
            if (root.pending) {
                root.pending = false;
                root.refresh();
            }
        }
    }
}
