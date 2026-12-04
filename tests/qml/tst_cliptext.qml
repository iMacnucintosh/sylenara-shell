import QtQuick
import QtTest
import "../../services/cliptext.js" as ClipText

TestCase {
    name: "ClipText"

    function test_kinds_data() {
        return [
            { tag: "link", text: "https://github.com/iMacnucintosh/sylenara-shell", kind: "link" },
            { tag: "www", text: "www.archlinux.org", kind: "link" },
            { tag: "email", text: "someone@example.com", kind: "email" },
            { tag: "hex", text: "#3a7bd5", kind: "colour" },
            { tag: "rgb", text: "rgb(10, 20, 30)", kind: "colour" },
            { tag: "json object", text: '{"name": "Sylenara", "version": 1}', kind: "json" },
            { tag: "json array", text: "[1, 2, 3]", kind: "json" },
            { tag: "path", text: "/home/user/Desarrollo/veo", kind: "path" },
            { tag: "home path", text: "~/.config/hypr/hyprland.lua", kind: "path" },
            { tag: "file url", text: "file:///tmp/a.png", kind: "path" },
            { tag: "phone", text: "+34 600 123 456", kind: "phone" },
            { tag: "number", text: "143", kind: "number" },
            { tag: "decimal", text: "3,14", kind: "number" },
            { tag: "command", text: "git push origin main", kind: "command" },
            { tag: "code", text: "const x = items.map(i => i.id);", kind: "code" },
            { tag: "text", text: "Gen 3 no permite cabeceras", kind: "text" },
            { tag: "token", text: "d1hctovehff7x9", kind: "text" },
            { tag: "sentence with slash", text: "y/o lo que sea", kind: "text" },
            { tag: "tag", text: "#showtooltip Actitud defensiva", kind: "text" },
            { tag: "empty", text: "", kind: "text" }
        ];
    }

    function test_kinds(data) {
        compare(ClipText.kind(data.text), data.kind);
    }

    function test_icon() {
        compare(ClipText.icon("text"), "match_case");
        compare(ClipText.icon("json"), "data_object");
    }
}
