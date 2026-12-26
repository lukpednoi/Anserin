pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../controllers"
import "../../"

Item {
    id: root
    readonly property var defaults: ({ background: "clear", blurSize: 8, prompt: "hex", border: "white", workspace: "horizontal",
        // pan / move / resize: "anserin" ways are fixed, "custom" uses the keys (defaults as in the original repo)
        infiniteDesktop: { enabled: true, toggleShortcut: "SUPER + CTRL", cliToys: ["shell"], panMode: "anserin", panKeys: "SUPER + ALT",
                           navigateMode: "anserin", navigateKeys: "SUPER", moveMode: "anserin", moveKeys: "SUPER + SHIFT",
                           resizeMode: "anserin", resizeKeys: "SUPER + CTRL", cellScale: 100 },
        scrollableTiling: { windowLayout: "hyprland", appsScrollable: false } })
    readonly property var settings: {
        let current = Config.getSetting("terminal", defaults);
        if (["up", "down"].indexOf(current.workspace) >= 0) current.workspace = "vertical";
        else if (["left", "right"].indexOf(current.workspace) >= 0) current.workspace = "horizontal";
        return current;
    }
    readonly property string payload: JSON.stringify({
        settings: settings,
        palette: { accent: ThemeBackend.mauve.toString(), text: ThemeBackend.text.toString(), base: ThemeBackend.base.toString() }
    })
    readonly property var infiniteSettings: Object.assign({}, defaults.infiniteDesktop, settings.infiniteDesktop || {})
    readonly property var scrollableSettings: {
        const stored = settings.scrollableTiling || {};
        const result = Object.assign({}, defaults.scrollableTiling, stored);
        // Window layout was called terminalMode before
        if (stored.windowLayout === undefined && stored.terminalMode !== undefined) result.windowLayout = stored.terminalMode;
        delete result.terminalMode;
        return result;
    }
    readonly property bool scrollableEnabled: scrollableSettings.windowLayout !== "hyprland" || scrollableSettings.appsScrollable
    property string error: ""
    property string lastPayload: ""
    property bool infiniteActive: false
    property bool infGuardChecked: false
    property bool infMaintenance: false
    property string infMaintenanceReason: ""
    property string infRunningVersion: ""
    property string infInstalledVersion: ""
    property var infSupportedVersions: []
    readonly property bool infiniteEnabled: !infMaintenance && infiniteSettings.enabled !== false
    readonly property string infMaintenanceDetail: {
        if (!infMaintenance) return "";
        const supported = (infSupportedVersions && infSupportedVersions.length) ? infSupportedVersions.join(", ") : "0.57.2";
        const detected = infInstalledVersion || infRunningVersion || "unknown";
        if (infMaintenanceReason === "abi_mismatch")
            return "Hyprland " + detected + " ABI changed (supported: " + supported + "). Infinite Desktop and its shortcuts are disabled until updated.";
        if (infMaintenanceReason === "plugin_missing")
            return "Native plugin unavailable for Hyprland " + detected + ". Infinite Desktop and its shortcuts are disabled.";
        if (infMaintenanceReason === "hyprland_unknown")
            return "Cannot verify Hyprland version. Infinite Desktop and its shortcuts are disabled for safety.";
        return "Hyprland " + detected + " detected (supported: " + supported + "). Infinite Desktop and its shortcuts are disabled until updated.";
    }
    property string shortcutError: ""
    // the last refusal for each inf desktop action's keys (panKeys, navigateKeys, moveKeys, resizeKeys)
    property var keysError: ({})
    readonly property string fastfetchDir: Caching.home + "/.config/anserin/fastfetch"
    readonly property var fastfetchDefaults: ({ mode: "ascii", ascii: "berserk.txt", pic: "Mark.png", random: true, randomMode: "ascii", auto: true, hideLogo: false })
    readonly property var fastfetchSettings: Object.assign({}, fastfetchDefaults, Config.getSetting("fastfetch", fastfetchDefaults))
    property string fastfetchError: ""

    onInfiniteEnabledChanged: {
        if (!infiniteEnabled) {
            infiniteActive = false;
            panGrabbed = false;
        }
    }

    function applyInfGuardJson(raw) {
        if (!raw || !raw.trim()) return;
        try {
            const d = JSON.parse(raw);
            if (!d || typeof d !== "object") return;
            root.infGuardChecked = true;
            root.infMaintenance = d.maintenance === true || d.compatible !== true;
            root.infMaintenanceReason = String(d.reason || "");
            root.infRunningVersion = String(d.runningVersion || "");
            root.infInstalledVersion = String(d.installedVersion || "");
            root.infSupportedVersions = (d.supportedVersions && d.supportedVersions.length !== undefined) ? d.supportedVersions : [];
            if (root.infMaintenance) {
                root.infiniteActive = false;
                root.panGrabbed = false;
            }
        } catch (e) {}
    }

    function checkInfDesktopGuard(applyAction, ensureBuilt) {
        if (infGuardProcess.running) {
            infGuardProcess.pendingApply = infGuardProcess.pendingApply || !!applyAction;
            infGuardProcess.pendingEnsure = infGuardProcess.pendingEnsure || !!ensureBuilt;
            infGuardProcess.pendingRerun = true;
            return;
        }
        const cmd = ["python3", Caching.anserinDir + "/scripts/inf-desktop-guard.py", "--status"];
        if (ensureBuilt) cmd.push("--ensure-built");
        if (applyAction) cmd.push("--apply");
        infGuardProcess.command = cmd;
        infGuardProcess.running = true;
    }

    FileView {
        path: Caching.stateDir + "/inf-desktop-guard.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.applyInfGuardJson(text())
    }

    // Detect Arch package upgrades (pacman -Syu) immediately without polling or reading the log into RAM.
    FileView {
        path: "/var/log/pacman.log"
        watchChanges: true
        preload: false
        printErrors: false
        onFileChanged: infGuardUpdateDebounce.restart()
    }
    Timer {
        id: infGuardUpdateDebounce
        interval: 1500
        onTriggered: root.checkInfDesktopGuard(true, false)
    }
    Timer {
        id: infGuardReloadDebounce
        interval: 500
        onTriggered: root.checkInfDesktopGuard(false, false)
    }
    Process {
        id: infGuardProcess
        property bool pendingRerun: false
        property bool pendingApply: false
        property bool pendingEnsure: false
        stdout: StdioCollector { id: infGuardOut }
        stderr: StdioCollector { onStreamFinished: { if (text.trim()) console.warn(text.trim()); } }
        onExited: function(code) {
            if (code === 0) root.applyInfGuardJson(infGuardOut.text);
            if (pendingRerun) {
                const a = pendingApply;
                const e = pendingEnsure;
                pendingRerun = false;
                pendingApply = false;
                pendingEnsure = false;
                root.checkInfDesktopGuard(a, e);
            }
        }
    }

    FileView {
        path: Caching.stateDir + "/infinite-desktop-v2.lua"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let match = /\bactive=(true|false)/.exec(text());
            root.infiniteActive = root.infiniteEnabled && (match ? match[1] === "true" : false);
        }
    }

    function initialize() {
        debounce.restart();
        if (!fastfetchSync.running) fastfetchSync.running = true;
        keybindsDebounce.restart();
        checkInfDesktopGuard(true, true);
    }

    // Anserin's shortcuts take only keys the user's own Hyprland binds leave free (src/scripts/hypr-keybinds.py): made
    // at start and again after every Hyprland config reload (its own reload changes nothing, so it settles).
    Process {
        id: keybindsSync
        command: ["python3", Caching.anserinDir + "/scripts/hypr-keybinds.py"]
        stderr: StdioCollector { onStreamFinished: { if (text.trim()) console.warn(text.trim()); } }
    }
    Timer { id: keybindsDebounce; interval: 400; onTriggered: { if (!keybindsSync.running) keybindsSync.running = true; else restart(); } }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!event) return;
            if (event.name === "configreloaded") {
                keybindsDebounce.restart();
                infGuardReloadDebounce.restart();
            } else if (event.name === "anserin_inf_rclick") {
                const parts = String(event.data || "").split(",");
                if (parts.length >= 3) {
                    const monName = parts[0];
                    const lx = Number(parts[1]);
                    const ly = Number(parts[2]);
                    let scr = null;
                    for (let i = 0; i < Quickshell.screens.length; i++) {
                        if (Quickshell.screens[i].name === monName) { scr = Quickshell.screens[i]; break; }
                    }
                    if (scr && isFinite(lx) && isFinite(ly)) DesktopMenuController.toggle(scr, lx, ly, "desktop");
                }
            } else if (event.name === "anserin_inf_menu_hide") {
                DesktopMenuController.hide();
            } else if (event.name === "anserin_inf_spawn") {
                const parts = String(event.data || "").split(",");
                if (parts.length >= 4) {
                    const x = Number(parts[0]), y = Number(parts[1]), w = Number(parts[2]), h = Number(parts[3]);
                    if (isFinite(x) && isFinite(y) && isFinite(w) && isFinite(h)) root.spawnTerminal(x, y, w, h);
                }
            }
        }
    }

    function setFastfetchOption(key, value) {
        let current = Object.assign({}, fastfetchSettings);
        current[key] = value;
        Config.setSetting("fastfetch", current);
    }

    Process {
        id: fastfetchSync
        command: ["python3", Caching.anserinDir + "/scripts/fastfetch.py", "--sync"]
        stderr: StdioCollector { id: fastfetchSyncErrors }
        onExited: function(code) {
            root.fastfetchError = code === 0 ? "" : fastfetchSyncErrors.text.trim();
        }
    }

    function setOption(key, value) {
        let current = Config.getSetting("terminal", defaults);
        current[key] = value;
        Config.setSetting("terminal", current);
    }

    function setInfiniteOption(key, value) {
        if (infMaintenance) return;
        let current = Config.getSetting("terminal", defaults);
        current.infiniteDesktop = Object.assign({}, defaults.infiniteDesktop, current.infiniteDesktop || {});
        current.infiniteDesktop[key] = value;
        Config.setSetting("terminal", current);
    }

    function setScrollableOption(key, value) {
        let current = Config.getSetting("terminal", defaults);
        current.scrollableTiling = Object.assign({}, scrollableSettings);
        current.scrollableTiling[key] = value;
        Config.setSetting("terminal", current);
    }

    function scrollPage(direction, screen) {
        if (!scrollableEnabled || infiniteActive || scrollProcess.running) return;
        scrollProcess.command = ["hyprctl", "eval", "if AnserinScrollable then AnserinScrollable.step(" + direction + "," + JSON.stringify(screen) + ") end"];
        scrollProcess.running = true;
    }

    Process {
        id: scrollProcess
        stderr: StdioCollector { id: scrollErrors }
        onExited: function(code) {
            if (code !== 0) root.error = scrollErrors.text.trim() || "Scrollable Tiling failed";
        }
    }

    // Dragging the empty desktop: inf desktop's Lua pans the canvas itself with the cursor hidden and held in place, so
    // the drag is not stopped by the screen's edges. The shell only says when it starts, that it goes on, and when it ends.
    property bool panGrabbed: false
    function panBegin(screen) {
        if (!infiniteEnabled || !infiniteActive || panGrabbed) return;
        panGrabbed = true;
        Quickshell.execDetached(["hyprctl", "eval", "MoInfiniteDesktop.pan_begin(" + JSON.stringify(screen) + ")"]);
    }
    function panEnd() {
        if (!panGrabbed) return;
        panGrabbed = false;
        Quickshell.execDetached(["hyprctl", "eval", "MoInfiniteDesktop.pan_end()"]);
    }
    Timer {
        interval: 500; repeat: true; running: root.panGrabbed
        onTriggered: Quickshell.execDetached(["hyprctl", "eval", "MoInfiniteDesktop.pan_alive()"])
    }

    // A box drawn with the right button on inf desktop opens a plain Kitty terminal at that exact place and size.
    function spawnTerminal(x, y, w, h) {
        if (!infiniteEnabled || !infiniteActive) return;
        const command = "kitty --class anserin-infterm";
        Quickshell.execDetached(["hyprctl", "eval", "MoInfiniteDesktop.spawn_terminal(" + [Math.round(x), Math.round(y), Math.round(w), Math.round(h)].join(",") + "," + JSON.stringify(command) + ")"]);
    }

    function saveToggleShortcut(value) {
        if (infMaintenance || shortcutCheck.running) return;
        shortcutError = "";
        shortcutCheck.command = ["python3", Caching.anserinDir + "/scripts/terminal-appearance.py", "--check-shortcut", value];
        shortcutCheck.running = true;
    }

    function saveInfiniteKeys(kind, value) {
        if (infMaintenance || keysCheck.running) return;
        const errors = Object.assign({}, keysError); delete errors[kind]; keysError = errors;
        keysCheck.kind = kind;
        keysCheck.command = ["python3", Caching.anserinDir + "/scripts/terminal-appearance.py", "--check-keys", kind, value, JSON.stringify(infiniteSettings)];
        keysCheck.running = true;
    }

    Process {
        id: keysCheck
        property string kind: ""
        stdout: StdioCollector { id: keysOutput }
        stderr: StdioCollector { id: keysErrors }
        onExited: function(code) {
            const errors = Object.assign({}, root.keysError);
            if (code === 0) { delete errors[kind]; root.setInfiniteOption(kind, keysOutput.text.trim()); }
            else errors[kind] = (keysErrors.text.trim().split("\n").pop() || "Cannot use these keys").replace(/^Terminal appearance: /, "");
            root.keysError = errors;
        }
    }

    Process {
        id: shortcutCheck
        stdout: StdioCollector { id: shortcutOutput }
        stderr: StdioCollector { id: shortcutErrors }
        onExited: function(code) {
            root.shortcutError = code === 0 ? "" : shortcutErrors.text.trim();
            if (code === 0) root.setInfiniteOption("toggleShortcut", shortcutOutput.text.trim());
        }
    }

    onPayloadChanged: debounce.restart()
    Connections {
        target: Config
        function onDataReadyChanged() { root.initialize(); }
    }

    Timer {
        id: debounce
        interval: 250
        onTriggered: {
            if (!Config.dataReady) return;
            if (writer.running) { restart(); return; }
            if (root.payload === root.lastPayload) return;
            writer.command = ["python3", Caching.anserinDir + "/scripts/terminal-appearance.py", root.payload, "--apply"];
            writer.requestPayload = root.payload;
            writer.running = true;
        }
    }

    Process {
        id: writer
        property string requestPayload: ""
        stderr: StdioCollector { id: errorOutput }
        onExited: function(exitCode) {
            root.error = exitCode === 0 ? "" : errorOutput.text.trim();
            if (exitCode === 0) root.lastPayload = requestPayload;
            if (root.payload !== requestPayload) debounce.restart();
        }
    }
}
