import QtQuick
import QtTest
import "../../utils/scripts/updategroups.js" as G

// Run with: QT_QPA_PLATFORM=offscreen qmltestrunner -input tests/qml (tests/test_display_layout.py does it)
TestCase {
    name: "UpdateGroups"

    function p(name, from, to, source, size) {
        return { name: name, from: from, to: to, source: source ?? "EXTRA", size: size ?? 0 };
    }

    function test_kind_of_change() {
        compare(G.changeKind(p("a", "1.2.3-1", "2.0.0-1")), "major");
        compare(G.changeKind(p("a", "1.2.3-1", "1.3.0-1")), "minor");
        compare(G.changeKind(p("a", "1.2.3-1", "1.2.4-1")), "patch");
        compare(G.changeKind(p("a", "1.2.3-1", "1.2.3-2")), "rebuild");
        compare(G.changeKind(p("a", "1:1.0-1", "2:0.9-1")), "major");
        compare(G.changeKind(p("fw", "20261224-2", "20261225-1")), "minor"); // a date is a release, not a jump
        compare(G.changeKind(p("glibc", "2.44+r95+gaaa-1", "2.44+r118+gbbb-1")), "patch");
        compare(G.changeKind(p("x-git", "r10.abc-1", "latest commit", "AUR")), "");
        compare(G.changeKind({ name: "Veo", isNew: true, to: "0.2.1", source: "SYLENARA" }), "new");
        compare(G.changeKind(p("org.app", "org.app", "1.0", "FLATPAK (app)")), "");
    }

    function test_categories() {
        compare(G.category(p("bash", "1", "2", "CORE")), "system");
        compare(G.category(p("mesa", "1", "2", "EXTRA")), "system");
        compare(G.category(p("gimp", "1", "2", "EXTRA")), "apps");
        compare(G.category(p("yay", "1", "2", "AUR")), "aur");
        compare(G.category(p("org.app", "", "", "FLATPAK (app)")), "flatpak");
        compare(G.category({ name: "Seeker", source: "SYLENARA" }), "sylenara");
        compare(G.category({ name: "Tareas", source: "EXTENSION" }), "sylenara");
        verify(G.needsRestart(p("linux-firmware-amd", "1", "2", "CORE")));
        verify(!G.needsRestart(p("bash", "1", "2", "CORE")));
    }

    function test_families_fold_into_one_row() {
        const list = [
            p("linux-firmware", "20261224-2", "20261224-3", "CORE", 10),
            p("linux-firmware-amd", "20261224-2", "20261224-3", "CORE", 5),
            p("linux-firmware-intel", "20261224-2", "20261224-3", "CORE", 5),
            p("glibc", "2.44-1", "2.44-2", "CORE"),
            p("lib32-glibc", "2.44-1", "2.44-2", "CORE"),
            p("bash", "5.2-1", "5.3-1", "CORE"),
            p("qt6-base", "6.10.0-1", "6.10.1-1"),
            p("qt6-svg", "6.10.0-1", "6.10.1-1"),
            p("python", "3.13.1-1", "3.13.2-1"),
            p("python-foo", "1.0-1", "1.1-1")
        ];
        const cats = G.categorize(list);
        compare(cats.map(c => c.key), ["system", "apps"]);
        const sys = cats[0];
        compare(sys.count, 6);
        compare(sys.restart, true);
        compare(sys.rows.map(r => r.name), ["glibc", "linux-firmware", "bash"]); // restart first, then by kind
        compare(sys.rows[1].members.length, 3);
        compare(sys.rows[1].size, 20);
        const apps = cats[1];
        compare(apps.rows.map(r => r.name).sort(), ["python", "python-foo", "qt6"]);
    }

    function test_sylenara_rows_are_never_folded() {
        const cats = G.categorize([{ name: "Seeker", from: "0.7", to: "0.8", source: "SYLENARA" }, { name: "Seeker Pro", from: "0.7", to: "0.8", source: "SYLENARA" }]);
        compare(cats[0].rows.length, 2);
    }
}
