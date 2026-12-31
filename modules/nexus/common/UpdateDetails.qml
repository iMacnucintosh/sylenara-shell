pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Sylenara.Config
import Sylenara.I18n
import qs.components
import qs.services

// The details of one update in Settings → Updates: its description, a few facts in two columns, what it needs
// (as chips) and what it can use (one per line). Packages without `details` (Flatpak) show their "Tag:value" lines.
ColumnLayout {
    id: root

    required property var entry

    readonly property var details: entry?.details ?? {}
    readonly property bool structured: Object.keys(details).length > 0
    // [[label, value]] for the grid
    readonly property var facts: {
        if (!structured) {
            return String(entry?.desc ?? "").split("\n").map(l => {
                const i = l.indexOf(":");
                return i > 0 ? [l.slice(0, i).trim(), l.slice(i + 1).trim()] : null;
            }).filter(f => f && f[1]);
        }
        const out = [];
        const mib = v => Units.formatBytes((Number(v) || 0) * 1048576);
        if (details.downloadMib > 0)
            out.push([Tr.trCtx("Download", "package detail"), mib(details.downloadMib)]);
        if (details.installedMib > 0)
            out.push([Tr.trCtx("Installed", "package detail"), mib(details.installedMib)]);
        if (details.licenses?.length)
            out.push([Tr.trN("License", "Licenses", details.licenses.length), details.licenses.join(", ")]);
        if (details.packager)
            out.push([Tr.trCtx("Packaged by", "package detail"), details.packager]);
        if (details.arch)
            out.push([Tr.trCtx("Architecture", "package detail"), details.arch]);
        return out;
    }

    spacing: Tokens.spacing.medium

    StyledText {
        Layout.fillWidth: true
        visible: text.length > 0
        text: root.details.description ?? ""
        color: Colours.palette.m3onSurface
        font: Tokens.font.body.small
        wrapMode: Text.WordWrap
    }

    GridLayout {
        Layout.fillWidth: true
        visible: root.facts.length > 0
        columns: 2
        columnSpacing: Tokens.spacing.large
        rowSpacing: Tokens.spacing.extraSmall

        Repeater {
            // label, value, label, value… (no flat() in this JavaScript)
            model: root.facts.reduce((all, f) => all.concat(f), [])

            StyledText {
                id: cell

                required property string modelData
                required property int index

                // Even cells are the labels, odd ones the values
                readonly property bool isLabel: index % 2 === 0

                Layout.fillWidth: !isLabel
                Layout.alignment: Qt.AlignTop
                text: modelData
                color: isLabel ? Colours.palette.m3outline : Colours.palette.m3onSurfaceVariant
                font: Tokens.font.label.small
                wrapMode: isLabel ? Text.NoWrap : Text.WordWrap
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: (root.details.requires ?? []).length > 0
        spacing: Tokens.spacing.small

        StyledText {
            text: Tr.trCtx("Depends on", "package detail")
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
        }

        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

            Repeater {
                model: root.details.requires ?? []

                UpdateChip {
                    required property string modelData

                    text: modelData
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: (root.details.optional ?? []).length > 0
        spacing: Tokens.spacing.small

        StyledText {
            text: Tr.trCtx("Optional", "package detail")
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
        }

        Repeater {
            model: root.details.optional ?? []

            ColumnLayout {
                id: opt

                required property var modelData

                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: opt.modelData.name
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.builders.small.weight(Font.Medium).build()
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: opt.modelData.reason
                    color: Colours.palette.m3outline
                    font: Tokens.font.label.small
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
}
