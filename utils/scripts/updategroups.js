.pragma library

// How the updates page arranges Updates.entries: by category (Sylenara, the system, apps, the AUR, Flatpak), with
// packages of one family (linux-firmware-*, qt6-*, lib32-*) folded into a single row, and the kind of each change.
// Pure functions without translations: the page turns the keys into text.

// What only takes effect after a restart; the same list as NEEDS_RESTART in scripts/reboot-advice.py (keep both alike)
const NEEDS_RESTART = /^(linux(-lts|-zen|-hardened|-rt|-rt-lts)?|linux-firmware(-[a-z0-9]+)?|amd-ucode|intel-ucode|systemd|systemd-libs|glibc|lib32-glibc|mesa|lib32-mesa|vulkan-radeon|vulkan-intel|nvidia(-[a-z0-9]+)?|dbus|dbus-broker)$/;

const CATEGORIES = ["sylenara", "system", "apps", "aur", "flatpak"];
const KIND_RANK = { major: 0, minor: 1, new: 2, patch: 3, rebuild: 4, "": 5 };

function source(entry) {
    return String(entry?.source ?? "").toUpperCase();
}

function needsRestart(entry) {
    const s = source(entry);
    if (s === "SYLENARA" || s === "EXTENSION" || s.startsWith("FLATPAK"))
        return false;
    return NEEDS_RESTART.test(String(entry?.name ?? ""));
}

function category(entry) {
    const s = source(entry);
    if (s === "SYLENARA" || s === "EXTENSION")
        return "sylenara";
    if (s.startsWith("FLATPAK"))
        return "flatpak";
    if (s === "AUR")
        return "aur";
    if (s === "CORE" || needsRestart(entry))
        return "system";
    return "apps";
}

// [epoch:]pkgver[-pkgrel] → { epoch, ver: [pieces], rel }
function parseVersion(v) {
    let text = String(v ?? "").trim();
    let epoch = "0";
    const colon = text.indexOf(":");
    if (colon > 0 && /^\d+$/.test(text.slice(0, colon))) {
        epoch = text.slice(0, colon);
        text = text.slice(colon + 1);
    }
    let rel = "";
    const dash = text.lastIndexOf("-");
    if (dash > 0) {
        rel = text.slice(dash + 1);
        text = text.slice(0, dash);
    }
    return { epoch, ver: text.split(/[.+_~]/).filter(p => p.length > 0), rel };
}

// major | minor | patch | rebuild | new | "" (unknown: no versions, a commit, a Flatpak)
function changeKind(entry) {
    if (entry?.isNew)
        return "new";
    if (source(entry).startsWith("FLATPAK"))
        return "";
    const from = String(entry?.from ?? "");
    const to = String(entry?.to ?? "");
    if (!from || !to || !/\d/.test(to))
        return "";
    const a = parseVersion(from);
    const b = parseVersion(to);
    if (a.epoch !== b.epoch)
        return "major";
    const same = a.ver.length === b.ver.length && a.ver.every((p, i) => p === b.ver[i]);
    if (same)
        return a.rel !== b.rel ? "rebuild" : "";
    if (a.ver[0] !== b.ver[0]) {
        // A date as the version (firmware: 20261224) is a new release, not a big jump
        return /^\d{6,}$/.test(a.ver[0] ?? "") && /^\d{6,}$/.test(b.ver[0] ?? "") ? "minor" : "major";
    }
    if (a.ver[1] !== b.ver[1])
        return "minor";
    return "patch";
}

function _base(name) {
    return name.startsWith("lib32-") ? name.slice(6) : name;
}

// Family of each entry within one category: packages that go to the same version and share a name (lib32-X and X,
// X-something next to X, or a common first word like qt6-*) become one row
function _families(entries) {
    const keys = entries.map(e => _base(String(e.name ?? "")));
    const out = keys.slice();
    for (let i = 0; i < entries.length; i++) {
        const to = entries[i].to ?? "";
        // A shorter name in the list that this one extends (linux-firmware-amd → linux-firmware)
        let parent = "";
        for (let j = 0; j < entries.length; j++) {
            const k = keys[j];
            if (j !== i && (entries[j].to ?? "") === to && keys[i].startsWith(k + "-") && (!parent || k.length < parent.length))
                parent = k;
        }
        if (parent) {
            out[i] = parent;
            continue;
        }
        // No parent in the list: a first word that another entry with the same version shares (qt6-base, qt6-svg)
        const word = keys[i].split("-")[0];
        const isParent = keys.some((k, j) => j !== i && (entries[j].to ?? "") === to && k.startsWith(keys[i] + "-"));
        if (!isParent && word !== keys[i] && word.length >= 3) {
            const others = entries.some((e, j) => j !== i && (e.to ?? "") === to && keys[j].split("-")[0] === word && keys[j] !== word);
            const taken = keys.some((k, j) => j !== i && k === word); // the word is a package of its own, at another version
            if (others && !taken)
                out[i] = word;
        }
    }
    return out;
}

function _rowOrder(a, b) {
    if (a.restart !== b.restart)
        return a.restart ? -1 : 1;
    if (KIND_RANK[a.kind] !== KIND_RANK[b.kind])
        return KIND_RANK[a.kind] - KIND_RANK[b.kind];
    return a.name.localeCompare(b.name);
}

// [{ key, rows, count, size, restart }] in CATEGORIES order, empty ones left out. A row is
// { key, name, members, from, to, kind, restart, size }: members has one entry, or several for a family.
function categorize(entries) {
    const byCat = {};
    for (const e of entries ?? []) {
        const c = category(e);
        (byCat[c] = byCat[c] ?? []).push(e);
    }
    const out = [];
    for (const c of CATEGORIES) {
        const list = byCat[c];
        if (!list?.length)
            continue;
        const fam = c === "sylenara" || c === "flatpak" ? list.map((e, i) => `${i}`) : _families(list);
        const rows = [];
        const index = {};
        list.forEach((e, i) => {
            const k = fam[i];
            let row = index[k];
            if (!row) {
                row = index[k] = { key: `${c}:${k}`, name: String(e.name ?? ""), members: [], from: e.from ?? "", to: e.to ?? "", kind: "", restart: false, size: 0 };
                rows.push(row);
            }
            row.members.push(e);
            row.size += Number(e.size) || 0;
            row.restart = row.restart || needsRestart(e);
            const kind = changeKind(e);
            if (row.members.length === 1 || KIND_RANK[kind] < KIND_RANK[row.kind])
                row.kind = kind;
        });
        for (const row of rows) {
            if (row.members.length > 1) {
                row.name = fam[list.indexOf(row.members[0])];
                row.members.sort((a, b) => String(a.name).localeCompare(String(b.name)));
            }
        }
        rows.sort(_rowOrder);
        out.push({
            key: c,
            rows,
            count: list.length,
            size: rows.reduce((s, r) => s + r.size, 0),
            restart: rows.some(r => r.restart)
        });
    }
    return out;
}
