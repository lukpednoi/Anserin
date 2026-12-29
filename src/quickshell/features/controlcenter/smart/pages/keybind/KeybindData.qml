import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../../../../../"

// Control -> Keybind's data: the list from src/scripts/user-keybinds.py (read again whenever Hyprland reloads its
// config, whoever reloads it), and saving a new key. While a tile records, Hyprland is put in the empty submap
// "anserin-keybind" (config/terminal/desktop-profile.lua) so the keys pressed reach the tile and run nothing; a
// detached watchdog puts it back after 20 s even if the shell dies meanwhile. Exists only while the page is open.
Item {
    id: data
    readonly property string script: Caching.anserinDir + "/scripts/user-keybinds.py"
    property var binds: []
    property var anserin: []
    property bool readable: true
    property string note: ""
    property bool loaded: false
    property bool saving: false
    property string recordingId: ""     // "<kind>:<id>" of the tile recording now
    property bool suspended: false

    signal refused(string message, bool taken)
    signal saved(string label, string keys)

    function refresh() { if (!listProc.running) listProc.running = true; else refreshAgain.restart(); }
    Timer { id: refreshAgain; interval: 250; onTriggered: data.refresh() }
    Timer { id: reloadDebounce; interval: 600; onTriggered: data.refresh() }

    Process {
        id: listProc
        command: ["python3", data.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    data.binds = d.binds || [];
                    data.anserin = d.anserin || [];
                    data.readable = d.readable !== false;
                    data.note = d.note || "";
                } catch (e) {
                    data.readable = false;
                    data.note = "Could not read the keybinds.";
                }
                data.loaded = true;
            }
        }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) console.warn("Keybind: " + text.trim()) }
    }

    // ---------- saving ----------
    property string pendingLabel: ""
    Process {
        id: saveProc
        stdout: StdioCollector { id: saveOut }
        stderr: StdioCollector { id: saveErr }
        onExited: (code) => {
            data.saving = false;
            const msg = saveErr.text.trim().split("\n").pop() || "";
            if (code === 0) data.saved(data.pendingLabel, saveOut.text.trim());
            else data.refused(msg || "Could not save these keys.", code === 3);
            data.refresh();
        }
    }
    function run(args, label) {
        if (saving) return false;
        saving = true;
        pendingLabel = label || "";
        saveProc.command = ["python3", script].concat(args);
        saveProc.running = true;
        return true;
    }
    function setKeys(kind, id, keys, label) { return run([kind === "anserin" ? "set-anserin" : "set-user", id, keys], label); }
    function clearKeys(kind, id, label) { return run([kind === "anserin" ? "clear-anserin" : "clear-user", id], label); }
    function resetKeys(kind, id, label) { return run([kind === "anserin" ? "reset-anserin" : "reset-user", id], label); }

    // ---------- pausing Hyprland's binds while recording ----------
    function suspend(who) {
        recordingId = who;
        if (suspended) return;
        suspended = true;
        Hyprland.dispatch('hl.dsp.submap("anserin-keybind")');
        Quickshell.execDetached(["sh", "-c", "sleep 20; [ \"$(hyprctl submap 2>/dev/null)\" = anserin-keybind ] && hyprctl dispatch 'hl.dsp.submap(\"reset\")' >/dev/null"]);
    }
    function resume(who) {
        if (who !== undefined && who !== recordingId) return;
        recordingId = "";
        if (!suspended) return;
        suspended = false;
        Hyprland.dispatch('hl.dsp.submap("reset")');
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) { if (event.name === "configreloaded") reloadDebounce.restart(); }
    }

    Component.onCompleted: refresh()
    Component.onDestruction: resume()
}
