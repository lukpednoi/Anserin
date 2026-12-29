import QtQuick
import QtQuick.Layouts
import ".."
import "../../../../"
import "keybind"

// 8. KEYBIND — every shortcut on this machine, read live (src/scripts/user-keybinds.py): Anserin's own, then the
// user's Hyprland binds by kind. Click one to move it to other keys; keys already in use are refused with a Warning
// naming their owner. Binds Anserin replaced (Infinite desktop's arrows, wheel) are not listed (Mo 2026-12-05).
Column {
    id: page
    property var app: null
    spacing: 11

    KeybindData { id: keybindStore }

    readonly property var groups: [
        { id: "apps", title: "Apps", icon: "󰀻" },
        { id: "windows", title: "Windows", icon: "󰖯" },
        { id: "workspaces", title: "Workspaces", icon: "󰕰" },
        { id: "other", title: "Other", icon: "󰘳" }
    ]
    function inGroup(g) { return keybindStore.binds.filter(b => b.group === g); }

    Component.onCompleted: {
        if (typeof TerminalAppearance.checkInfDesktopGuard === "function") TerminalAppearance.checkInfDesktopGuard(false, false);
    }

    readonly property var inf: TerminalAppearance.infiniteSettings
    // Infinite desktop / Scrollable Tiling keys: set in Terminal, shown here as they are
    readonly property var terminalKeys: {
        const out = [];
        if (TerminalAppearance.infMaintenance) {
            out.push({ title: "Infinite desktop", keys: "Under maintenance" });
        } else if (!TerminalAppearance.infiniteEnabled) {
            out.push({ title: "Infinite desktop", keys: "Disabled" });
        } else {
            out.push({ title: "Infinite desktop", keys: (inf.toggleShortcut || "SUPER + CTRL") });
            out.push({ title: "Go to window", keys: (inf.navigateMode === "custom" ? inf.navigateKeys : "SUPER") + " + ARROWS" });
            if (inf.moveMode === "custom") out.push({ title: "Move window", keys: inf.moveKeys + " + ARROWS" });
            if (inf.resizeMode === "custom") out.push({ title: "Resize window", keys: inf.resizeKeys + " + ARROWS" });
            if (inf.panMode === "custom") out.push({ title: "Pan (hold)", keys: inf.panKeys });
        }
        if (TerminalAppearance.scrollableEnabled) out.push({ title: "Scrollable resize", keys: "SUPER + RIGHT DRAG" });
        return out;
    }

    // Control stays open and its arrow keys stay quiet while a tile records
    readonly property bool recording: keybindStore.recordingId !== ""
    onRecordingChanged: if (app) app.shortcutListening = recording
    Component.onDestruction: if (app && recording) app.shortcutListening = false

    property string warnText: ""
    property bool warnOpen: false
    Connections {
        target: keybindStore
        function onRefused(message, taken) {
            if (page.app) page.app.sfx.playClick();
            page.warnText = message + (taken ? "\n\nPick other keys, or move that one first." : "");
            page.warnOpen = true;
        }
        function onSaved(label, keys) {
            if (!page.app) return;
            page.app.sfx.playLock();
            page.app.showToast(keys !== "" ? label + ": " + keys : label + ": cleared");
        }
    }

    SCard {
        app: page.app
        title: "Anserin"; icon: "󰌌"; statusText: keybindStore.saving ? "SAVING…" : "CLICK TO CHANGE"
        TileGrid {
            Repeater {
                model: keybindStore.anserin
                KeybindTile {
                    required property var modelData
                    Layout.fillWidth: true; Layout.preferredWidth: 1
                    app: page.app; store: keybindStore; kind: "anserin"
                    bindId: modelData.id; title: modelData.label; icon: modelData.icon
                    keys: modelData.keys !== "" ? modelData.keys : "None"
                    changed: modelData.changed
                }
            }
        }
        TileGrid {
            Repeater {
                model: page.terminalKeys
                KeybindTile {
                    required property var modelData
                    Layout.fillWidth: true; Layout.preferredWidth: 1
                    app: page.app; store: keybindStore; kind: "info"; editable: false
                    bindId: modelData.title; title: modelData.title; icon: "󰆍"; keys: modelData.keys
                }
            }
        }
        SAction {
            app: page.app
            width: parent.width; icon: "󰆍"; title: "Infinite desktop & Scrollable Tiling keys"; actionText: "Terminal"
            onTriggered: { page.app.sfx.playClick(); page.app.gotoById("Terminal"); }
        }
    }

    // the user's own binds, one card per kind
    Repeater {
        model: page.groups
        SCard {
            required property var modelData
            readonly property var items: page.inGroup(modelData.id)
            visible: items.length > 0
            app: page.app
            title: modelData.title; icon: modelData.icon; statusText: items.length + (items.length === 1 ? " KEY" : " KEYS")
            TileGrid {
                Repeater {
                    model: items
                    KeybindTile {
                        required property var modelData
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        app: page.app; store: keybindStore; kind: "user"
                        bindId: modelData.id; title: modelData.label; icon: modelData.icon
                        keys: modelData.keys !== "" ? modelData.keys : "None"
                        detail: modelData.group === "apps" ? modelData.detail : ""
                        changed: modelData.changed; editable: modelData.editable; why: modelData.why
                    }
                }
            }
        }
    }

    // nothing readable (no hyprland.lua, no lua command) or a part of the config that could not be read
    SCard {
        visible: keybindStore.loaded && (!keybindStore.readable || keybindStore.note !== "")
        app: page.app
        title: keybindStore.readable ? "Note" : "Your binds"; icon: "󰋼"
        Text {
            width: parent.width; wrapMode: Text.Wrap
            text: keybindStore.note
            font.family: page.app ? page.app.uiFont : "Noto Sans"; font.pixelSize: 11
            color: page.app ? page.app.cSub : "#8f98a6"
        }
    }

    Loader {
        active: page.warnOpen
        onActiveChanged: if (page.app) { if (active) page.app.modalOpened(); else page.app.modalClosed(); }
        Component.onDestruction: if (active && page.app) page.app.modalClosed()
        sourceComponent: KeybindWarning {
            text: page.warnText
            onDialogClosed: page.warnOpen = false
        }
    }
}
