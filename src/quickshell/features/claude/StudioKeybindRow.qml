pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "StudioTheme.js" as Th
import "../controlcenter/smart/pages/keybind/KeyNames.js" as KN

// Global Hyprland shortcut for toggling the Agents panel ("ai-panel" in user-keybinds.py / hypr-keybinds.py).
// Click to record new keys (pauses Hyprland binds via submap "anserin-keybind" with a 20 s watchdog);
// Esc, clicking again, losing focus, switching tabs, or 10 s without a key cancels cleanly.
ColumnLayout {
    id: row
    property string agent: "claude"
    required property var store
    property bool active: true

    readonly property string script: (store && store.srcDir ? store.srcDir : "") + "/scripts/user-keybinds.py"
    property string keys: ""
    property bool changed: false
    property bool loaded: false
    property bool saving: false
    property bool listening: false
    property bool suspended: false
    property var held: []
    property string statusText: ""
    property bool statusError: false

    signal recordingChanged(bool recording)

    spacing: 6

    onListeningChanged: recordingChanged(listening)
    onActiveChanged: {
        if (!active && listening) stop();
        else if (active) refresh();
    }

    function refresh() {
        if (!script || script === "/scripts/user-keybinds.py") return;
        if (!listProc.running) listProc.running = true;
        else refreshAgain.restart();
    }

    function arm() {
        if (saving || !active) return;
        held = [];
        statusText = "";
        statusError = false;
        listening = true;
        suspendHypr();
        keyCatcher.forceActiveFocus();
        giveUp.restart();
    }

    function stop() {
        giveUp.stop();
        held = [];
        if (listening) listening = false;
        resumeHypr();
    }

    function commit(combo) {
        stop();
        if (!combo || saving) return;
        saving = true;
        statusText = "";
        statusError = false;
        saveProc.command = ["python3", script, "set-anserin", "ai-panel", combo];
        saveProc.running = true;
    }

    function clearKeys() {
        stop();
        if (saving) return;
        saving = true;
        statusText = "";
        statusError = false;
        saveProc.command = ["python3", script, "reset-anserin", "ai-panel"];
        saveProc.running = true;
    }

    function suspendHypr() {
        if (suspended) return;
        suspended = true;
        Hyprland.dispatch('hl.dsp.submap("anserin-keybind")');
        Quickshell.execDetached(["sh", "-c", "sleep 20; [ \"$(hyprctl submap 2>/dev/null)\" = anserin-keybind ] && hyprctl dispatch 'hl.dsp.submap(\"reset\")' >/dev/null"]);
    }

    function resumeHypr() {
        if (!suspended) return;
        suspended = false;
        Hyprland.dispatch('hl.dsp.submap("reset")');
    }

    Timer { id: giveUp; interval: 10000; onTriggered: row.stop() }
    Timer { id: refreshAgain; interval: 250; onTriggered: row.refresh() }
    Timer { id: reloadDebounce; interval: 600; onTriggered: row.refresh() }
    Timer { id: statusClear; interval: 4200; onTriggered: { row.statusText = ""; row.statusError = false; } }

    Connections {
        target: Hyprland
        function onRawEvent(event) { if (event.name === "configreloaded" && row.active) reloadDebounce.restart(); }
    }

    Process {
        id: listProc
        command: ["python3", row.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    const list = d.anserin || [];
                    const found = list.find(x => x.id === "ai-panel");
                    row.keys = found ? (found.keys || "") : "";
                    row.changed = Boolean(found && found.changed);
                } catch (e) {}
                row.loaded = true;
            }
        }
    }

    Process {
        id: saveProc
        stdout: StdioCollector { id: saveOut }
        stderr: StdioCollector { id: saveErr }
        onExited: (code) => {
            row.saving = false;
            if (code === 0) {
                const next = saveOut.text.trim();
                row.keys = next;
                row.changed = next !== "";
                row.statusError = false;
                row.statusText = next !== "" ? "Saved: " + next : "Shortcut cleared";
            } else {
                const msg = saveErr.text.trim().split("\n").pop() || "Could not save keys.";
                row.statusError = true;
                row.statusText = msg;
            }
            statusClear.restart();
            row.refresh();
        }
    }

    Item {
        id: keyCatcher
        focus: row.listening
        onActiveFocusChanged: if (!activeFocus && row.listening) row.stop()
        Keys.onShortcutOverride: (ev) => { if (row.listening) ev.accepted = true; }
        Keys.onPressed: (ev) => {
            if (!row.listening) return;
            ev.accepted = true;
            if (ev.isAutoRepeat) return;
            const mods = KN.mods(ev.modifiers);
            const modKey = KN.modifierName(ev.key);
            if (modKey !== "") {
                if (mods.indexOf(modKey) < 0) mods.push(modKey);
                row.held = mods;
                giveUp.restart();
                return;
            }
            if (ev.key === Qt.Key_Escape && mods.length === 0) { row.stop(); return; }
            const name = KN.keyName(ev.key, ev.nativeScanCode);
            if (name === "") return;
            row.commit(mods.concat([name]).join(" + "));
        }
        Keys.onReleased: (ev) => {
            if (!row.listening) return;
            ev.accepted = true;
            const modKey = KN.modifierName(ev.key);
            row.held = KN.mods(ev.modifiers).filter(m => m !== modKey);
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: keyCol.implicitHeight + 16
        radius: 9
        color: row.listening ? Th.c(row.agent, "#1AE2774A")
             : (rowMa.containsMouse ? Th.c(row.agent, "#16FFFFFF") : Th.c(row.agent, "#0DFFFFFF"))
        border.width: 1
        border.color: row.listening ? Th.c(row.agent, "#B0E2774A")
                    : (row.keys !== "" ? Th.c(row.agent, "#38E2774A") : Th.c(row.agent, "#18FFFFFF"))

        MouseArea {
            id: rowMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.listening ? row.stop() : row.arm()
        }

        ColumnLayout {
            id: keyCol
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 10; rightMargin: 10 }
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "󰌌"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13
                    color: row.listening || row.keys !== "" ? Th.c(row.agent, "#FFAA7A") : Th.c(row.agent, "#8E8379")
                }

                Text {
                    Layout.fillWidth: true
                    text: "Toggle AI Panel"
                    font.family: "Google Sans"
                    font.pixelSize: 12
                    color: Th.c(row.agent, "#F4EDE5")
                    elide: Text.ElideRight
                }

                Rectangle {
                    visible: row.keys !== "" && !row.listening && !row.saving
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    radius: 6
                    color: clearMa.containsMouse ? Th.c(row.agent, "#28FF6B5E") : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        font.family: "Google Sans"
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: clearMa.containsMouse ? Th.c(row.agent, "#FF8A7E") : Th.c(row.agent, "#8E8379")
                    }
                    MouseArea {
                        id: clearMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: row.clearKeys()
                    }
                }
            }

            // Key chips or listening/empty hint
            Flow {
                Layout.fillWidth: true
                spacing: 4
                visible: (!row.listening && row.keys !== "") || (row.listening && row.held.length > 0)
                Repeater {
                    model: row.listening ? row.held : KN.parts(row.keys)
                    delegate: Row {
                        required property var modelData
                        required property int index
                        spacing: 4
                        Text {
                            visible: index > 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "+"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 9
                            color: Th.c(row.agent, "#8E8379")
                        }
                        Rectangle {
                            height: 20
                            width: Math.max(20, chipTxt.implicitWidth + 10)
                            radius: 5
                            color: row.listening ? Th.c(row.agent, "#E2774A") : Th.c(row.agent, "#1CFFFFFF")
                            border.width: 1
                            border.color: row.listening ? Th.c(row.agent, "#FFAA7A") : Th.c(row.agent, "#38E2774A")
                            Text {
                                id: chipTxt
                                anchors.centerIn: parent
                                text: modelData
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: row.listening ? Th.c(row.agent, "#150D09") : Th.c(row.agent, "#F4EDE5")
                            }
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: row.saving || (row.listening && row.held.length === 0) || (!row.listening && row.keys === "")
                text: row.saving ? "Saving…"
                    : (row.listening ? "Press keys… (Esc cancels)" : "Click to set shortcut")
                font.family: "Google Sans"
                font.pixelSize: 10
                font.italic: row.listening
                color: row.listening ? Th.c(row.agent, "#FFAA7A") : Th.c(row.agent, "#7E746B")
                elide: Text.ElideRight
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: row.statusText !== ""
        text: row.statusText
        font.family: "Google Sans"
        font.pixelSize: 10
        color: row.statusError ? "#FF7E70" : "#92CF94"
        wrapMode: Text.WordWrap
    }

    Component.onCompleted: if (active) refresh()
    Component.onDestruction: stop()
}
