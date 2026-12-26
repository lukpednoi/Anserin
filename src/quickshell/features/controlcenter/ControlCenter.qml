import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../../"
import "../../ui"
import "."
import "../night" as NightLooks

// Control Center: right-edge panel opened by hovering the middle of the right screen edge.
// Independent of the bar; same size as the System panel. Overview = sliders, quick toggles and notifications, Control = settings.
Item {
    id: root
    // what the GlassFill tiles inside refract: the panel's own glass (EdgeBackground), as the bar does
    readonly property Item glassBackdropItem: look.item && !root.night ? (look.item.glassBackdrop || null) : null
    // the look it wears (Edit panel); it changes once Edit panel is done
    property string worn: ""
    readonly property bool night: worn !== "" && worn !== "default"
    function wear() { if (!Night.editing) worn = Night.control; }
    Connections {
        target: Night
        function onControlChanged() { root.wear(); }
        function onEditingChanged() { root.wear(); }
    }
    readonly property bool pointerIn: night ? Boolean(look.item && look.item.hovered) : panelHover.hovered
    HoverHandler { id: panelHover }
    visible: false
    focus: true
    enabled: visible

    function s(val) {
        return Scaler.s(val);
    }

    property string page: "overview"
    // a Settings page asked for in the Anserin interface (Main.qml pendingControl): opened in the Control tab
    property string requestedSettings: ""
    function applyPendingControl() {
        if (typeof masterWindow === "undefined" || masterWindow.pendingControl === null || masterWindow.pendingControl === undefined) return;
        const k = String(masterWindow.pendingControl);
        masterWindow.pendingControl = null;
        root.page = "control";
        root.requestedSettings = "";
        root.requestedSettings = k;
    }
    // Edit panel (the whole panel's look); the panel comes back after it
    function editLooks() {
        const name = masterWindow.screen ? masterWindow.screen.name : "";
        masterWindow.switchWidget("hidden", "");
        Night.startEdit("control", name);
    }
    readonly property bool levelsActive: root.visible && root.page === "overview"

    readonly property real slideDistance: root.width > 0 ? root.width : root.s(420)
    readonly property real rowSlideDistance: root.s(36)
    readonly property real boxRadius: Math.min(ThemeBackend.borderRadius, root.s(20))
    readonly property real cardRadius: Math.min(ThemeBackend.borderRadius, root.s(14))

    readonly property color briColor: Qt.lighter(ThemeBackend.mauve, 1.1)
    readonly property color micColor: Qt.lighter(ThemeBackend.teal, 1.3)
    readonly property color volColor: Qt.lighter(ThemeBackend.sapphire, 1.5)

    readonly property real sysVolume: Audio.defaultSink && Audio.defaultSink.audio ? Math.round(Audio.defaultSink.audio.volume * 100) : 0
    readonly property bool sysMuted: Audio.defaultSink && Audio.defaultSink.audio ? Audio.defaultSink.audio.muted : false

    property real sysBrightness: OsdController.brightnessInitialized ? OsdController.sysBrightness : 0
    Connections {
        target: OsdController
        function onSysBrightnessChanged() {
            if (!root.usesDdcBrightness) root.sysBrightness = OsdController.sysBrightness;
        }
    }

    property bool wifiRadioEnabled: Networking.wifiEnabled
    property bool btRadioEnabled: Boolean(Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled)

    Connections {
        target: Bluetooth
        ignoreUnknownSignals: true
        function onDefaultAdapterChanged() {
            root.btRadioEnabled = Boolean(Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled);
        }
    }

    Connections {
        target: Bluetooth.defaultAdapter || null
        ignoreUnknownSignals: true
        function onEnabledChanged() {
            root.btRadioEnabled = Boolean(Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled);
        }
    }

    property bool isDraggingVol: false
    property bool isDraggingBri: false
    property bool usesDdcBrightness: false

    property bool btStateBeforeAirplane: false
    property bool wifiStateBeforeAirplane: true

    // Microphone (default input)
    readonly property real sysMicVolume: Audio.defaultSource && Audio.defaultSource.audio ? Math.round(Audio.defaultSource.audio.volume * 100) : 0
    readonly property bool sysMicMuted: Audio.defaultSource && Audio.defaultSource.audio ? Audio.defaultSource.audio.muted : false
    property bool isDraggingMic: false

    // The dial's 0% is the dimmest level that is still lit (never a black screen).
    readonly property real briFloor: 5
    function briFromActual(a) { return Math.max(0, Math.min(100, (a - briFloor) / (100 - briFloor) * 100)); }
    function briToActual(p) { return Math.round(briFloor + Math.max(0, Math.min(100, p)) * (100 - briFloor) / 100); }

    // Levels shown on the wave dials. They follow the system unless the user is changing them.
    property real volLevel: sysVolume
    property real briLevel: briFromActual(sysBrightness)
    property real micLevel: sysMicVolume

    onSysVolumeChanged: { if (!root.isDraggingVol) root.volLevel = sysVolume; }
    onSysBrightnessChanged: { if (!root.isDraggingBri) root.briLevel = briFromActual(sysBrightness); }
    onSysMicVolumeChanged: { if (!root.isDraggingMic) root.micLevel = sysMicVolume; }

    // Airplane mode is its own switch: turning Wi-Fi off does not turn it on.
    // It turns itself off if a radio is switched back on by hand.
    property bool airplaneOn: false
    onWifiRadioEnabledChanged: { if (airplaneOn && (wifiRadioEnabled || btRadioEnabled)) airplaneOn = false; }
    onBtRadioEnabledChanged: { if (airplaneOn && (wifiRadioEnabled || btRadioEnabled)) airplaneOn = false; }

    function applyMic(pct) {
        pct = Math.max(0, Math.min(100, Math.round(pct)));
        root.micLevel = pct;
        root.isDraggingMic = true;
        micSyncDelay.restart();
        micCmdThrottle.targetPct = pct;
        if (!micCmdThrottle.running) micCmdThrottle.start();
    }

    function applyVolume(pct) {
        pct = Math.max(0, Math.min(100, Math.round(pct)));
        root.volLevel = pct;
        root.isDraggingVol = true;
        volSyncDelay.restart();
        volCmdThrottle.targetPct = pct;
        if (!volCmdThrottle.running) volCmdThrottle.start();
    }

    function applyBrightness(pct) {
        pct = Math.max(0, Math.min(100, Math.round(pct)));
        root.briLevel = pct;
        root.isDraggingBri = true;
        briSyncDelay.restart();
        briCmdThrottle.targetPct = root.briToActual(pct);
        if (!briCmdThrottle.running) briCmdThrottle.start();
    }

    // Screen recording state (same files the Bar's recording indicator reads).
    readonly property string recDir: Caching.cacheDir ? Caching.getCacheDir("recording") : ""
    property bool isRecording: false
    property real recStartEpoch: 0
    property int recSeconds: 0
    readonly property string recTimeText: String(Math.floor(recSeconds / 60)).padStart(2, "0") + ":" + String(recSeconds % 60).padStart(2, "0")

    // Auto-hide: close the panel once the pointer has been away from it for a moment.
    // settings.json -> controlcenter.autohide (default on), controlcenter.autohideDelay in ms (default 1200).
    readonly property var ccSettings: Config.getSetting("controlcenter", {})
    readonly property bool autoHideEnabled: !ccSettings || ccSettings.autohide !== false
    readonly property int autoHideDelay: (ccSettings && !isNaN(parseInt(ccSettings.autohideDelay))) ? Math.max(300, parseInt(ccSettings.autohideDelay)) : 1200
    property bool hoverSeen: false
    // also while the lock screen's Select is up beside the panel (Main.qml's lock picker), and after it goes (a pick or
    // a cancel) until the pointer has come back into the panel: the panel is not put away with it
    property bool waitForPointer: false
    Connections {
        target: Wallpaper
        function onLockPickInlineChanged() { if (!Wallpaper.lockPickInline && root.visible) root.waitForPointer = true; }
    }
    Connections {
        target: StageDockManager
        function onLiveWarningPendingChanged() { if (!StageDockManager.liveWarningPending && root.visible) root.waitForPointer = true; }
    }
    readonly property bool shortcutListening: root.visible && Boolean(look.item && look.item.shortcutListening)
    onShortcutListeningChanged: if (typeof masterWindow !== "undefined" && masterWindow && masterWindow.shortcutListening !== undefined) masterWindow.shortcutListening = shortcutListening
    readonly property bool holdOpen: isDraggingVol || isDraggingBri || isDraggingMic || Wallpaper.lockPickInline || StageDockManager.liveWarningPending || waitForPointer || shortcutListening || (typeof masterWindow !== "undefined" && (masterWindow.openModalCount > 0 || Boolean(masterWindow.pinnedByKey)))

    function popupOpen() {
        const ov = Overlay.overlay;
        if (!ov) return false;
        for (let i = 0; i < ov.children.length; i++) if (ov.children[i].visible) return true;
        return false;
    }

    onPointerInChanged: if (pointerIn) { hoverSeen = true; waitForPointer = false; }
    Timer {
        id: autoHideTimer
        // a little longer when the pointer never came into the panel (opened from the edge or by keyboard)
        interval: root.hoverSeen ? root.autoHideDelay : root.autoHideDelay + 2500
        running: root.visible && root.autoHideEnabled && !root.pointerIn && !root.holdOpen && !closeSequence.running
        onTriggered: {
            // a dropdown list that spills outside the panel still counts as the panel
            if (root.popupOpen()) { restart(); return; }
            if (typeof masterWindow === "undefined" || !masterWindow.switchWidget) { closeSequence.restart(); return; }
            masterWindow.checkPointerOnEdge("right", onEdge => {
                if (root.pointerIn || !root.visible) return;
                if (onEdge) autoHideTimer.restart(); else masterWindow.switchWidget("hidden", "");
            });
        }
    }

    // Photo: freeze the frame at the press (the panel is still on screen), then close the panel as usual and open
    // the capture mode on that frame, so a playing video is exactly where it was when the button was pressed.
    // Video: the overlay shows the live screen, so close first as before.
    property string captureMode: "photo"
    property string captureStill: ""
    function launchCapture(mode) {
        if (mode === "photo") {
            if (freezeProcess.running) return;
            root.captureMode = mode;
            root.captureStill = Caching.getRunDir("screenshot") + "/freeze_" + Date.now() + ".png";
            freezeProcess.running = true;
            return;
        }
        root.captureMode = mode;
        root.captureStill = "";
        root.startExit(root.afterCapturePanelClosed);
    }

    function afterCapturePanelClosed() {
        const mon = (typeof masterWindow !== "undefined" && masterWindow.screen) ? (masterWindow.screen.name || "") : "";
        Quickshell.execDetached(["bash", "-c",
            'bash "$1/scripts/qs_manager.sh" close; sleep 0.4; exec bash "$1/scripts/screenshot.sh" --mode "$2" --monitor "$3" --freeze-file "$4"',
            "_", Caching.anserinDir, root.captureMode, mon, root.captureStill]);
    }

    // taken with the panel still up, before the close animation starts; an empty still falls back to a live grab
    Process {
        id: freezeProcess
        running: false
        command: {
            const mon = (typeof masterWindow !== "undefined" && masterWindow.screen) ? (masterWindow.screen.name || "") : "";
            const dir = Caching.getRunDir("screenshot");
            return mon !== ""
                ? ["bash", "-c", 'mkdir -p "$1" && grim -o "$2" -l 0 "$3"', "_", dir, mon, root.captureStill]
                : ["bash", "-c", 'mkdir -p "$1" && grim -l 0 "$2"', "_", dir, root.captureStill];
        }
        onExited: (exitCode) => {
            if (exitCode !== 0) root.captureStill = "";
            root.startExit(root.afterCapturePanelClosed);
        }
    }

    property real introContent: 1.0
    property real introStar: 0.0         // opens as a star (Horizon and Default)
    property real introTop: 1.0
    property real introSliders: 1.0
    property real introQuickActions: 1.0
    property real introNotifs: 1.0
    property real pageFade: 1.0

    onPageChanged: {
        pageFadeAnim.restart();
        if (page === "overview") {
            if (!isDraggingVol) root.volLevel = sysVolume;
            if (!isDraggingBri) root.briLevel = briFromActual(sysBrightness);
            if (!isDraggingMic) root.micLevel = sysMicVolume;
            tileActions.refresh();
        }
    }

    NumberAnimation {
        id: pageFadeAnim
        target: root; property: "pageFade"; from: 0.0; to: 1.0; duration: 220; easing.type: Easing.OutCubic
    }

    function resetAndPlayIntro() {
        introContent = 1.0;
        introStar = 0.0;
        introTop = 1.0;
        introSliders = 1.0;
        introQuickActions = 1.0;
        introNotifs = 1.0;
        closeSequence.stop();
        startupSequence.restart();
    }

    // Every time the panel is opened it starts on Overview, collapsed, with the Control tab back on its first page.
    Connections {
        target: typeof masterWindow !== "undefined" ? masterWindow : null
        ignoreUnknownSignals: true
        function onTargetActiveChanged() {
            if (masterWindow.targetActive === "controlcenter") {
                root.page = "overview";
                if (root.visible) Qt.callLater(root.applyPendingControl);
            }
        }
    }

    onVisibleChanged: {
        if (!visible) waitForPointer = false;
        if (visible) {
            forceActiveFocus();
            page = "overview";
            hoverSeen = root.pointerIn;
            resetAndPlayIntro();
            Qt.callLater(root.applyPendingControl);
        } else {
            startupSequence.stop();
            closeSequence.stop();
        }
    }

    onLevelsActiveChanged: {
        if (levelsActive) {
            if (!usesDdcBrightness && OsdController.brightnessInitialized) {
                root.sysBrightness = OsdController.sysBrightness;
                briPollerTimer.stop();
            } else {
                briPollerTimer.interval = 150;
                briPollerTimer.restart();
            }
        } else {
            briPollerTimer.stop();
            briPoller.running = false;
        }
    }

    Component.onCompleted: {
        wear();
        if (visible) {
            resetAndPlayIntro();
            forceActiveFocus();
        }
    }

    Component.onDestruction: briPollerTimer.stop()

    Timer {
        id: volCmdThrottle
        interval: 50
        property int targetPct: -1
        onTriggered: {
            if (targetPct >= 0) {
                if (targetPct > 0 && root.sysMuted) {
                    if (Audio.defaultSink && Audio.defaultSink.audio && Audio.defaultSink.audio.muted) {
                        Audio.toggleMute(Audio.defaultSink);
                    }
                }
                if (Audio.defaultSink) {
                    Audio.setVolume(Audio.defaultSink, targetPct);
                }
                targetPct = -1;
            }
        }
    }

    Timer {
        id: briCmdThrottle
        interval: root.usesDdcBrightness ? 400 : 120
        property int targetPct: -1
        onTriggered: {
            if (targetPct >= 0) {
                Quickshell.execDetached(["bash", Caching.qsDir + "/../scripts/brightness.sh", "set", targetPct.toString()]);
                targetPct = -1;
            }
        }
    }

    // Recording state is only checked while the panel is open.
    Timer {
        id: recPoll
        interval: 2000
        repeat: true
        running: root.visible
        triggeredOnStart: true
        onTriggered: { if (root.recDir !== "") recCheck.running = true; }
    }
    Timer {
        id: recTick
        interval: 1000
        repeat: true
        running: root.visible && root.isRecording
        onTriggered: root.recSeconds = Math.max(0, Math.floor(Date.now() / 1000 - root.recStartEpoch))
    }
    Process {
        id: recCheck
        command: root.recDir ? [
            "bash", "-c",
            "d='" + root.recDir + "'; if [ -f \"$d/rec_pid\" ] && [ -f \"$d/rec_start_epoch\" ]; then p=$(cat \"$d/rec_pid\" 2>/dev/null); if [ -n \"$p\" ] && kill -0 \"$p\" 2>/dev/null; then cat \"$d/rec_start_epoch\" 2>/dev/null; else echo 'NONE'; fi; else echo 'NONE'; fi"
        ] : []
        stdout: StdioCollector {
            onStreamFinished: {
                let epoch = parseInt(this.text.trim());
                if (!isNaN(epoch) && epoch > 0) {
                    root.recStartEpoch = epoch;
                    root.recSeconds = Math.max(0, Math.floor(Date.now() / 1000 - epoch));
                    root.isRecording = true;
                } else {
                    root.isRecording = false;
                    root.recSeconds = 0;
                }
            }
        }
    }

    Timer {
        id: micSyncDelay
        interval: 800
        repeat: false
        onTriggered: root.isDraggingMic = false
    }

    Timer {
        id: micCmdThrottle
        interval: 50
        property int targetPct: -1
        onTriggered: {
            if (targetPct >= 0) {
                if (targetPct > 0 && root.sysMicMuted && Audio.defaultSource && Audio.defaultSource.audio) {
                    Audio.toggleMute(Audio.defaultSource);
                }
                if (Audio.defaultSource) Audio.setVolume(Audio.defaultSource, targetPct);
                targetPct = -1;
            }
        }
    }

    Timer {
        id: volSyncDelay
        interval: 800
        repeat: false
        onTriggered: root.isDraggingVol = false
    }

    Timer {
        id: briSyncDelay
        interval: 800
        repeat: false
        onTriggered: root.isDraggingBri = false
    }

    Timer {
        id: briPollerTimer
        interval: root.usesDdcBrightness ? 10000 : 1500
        repeat: false
        onTriggered: {
            if (root.levelsActive) {
                briPoller.running = true;
                interval = root.usesDdcBrightness ? 10000 : 1500;
            }
        }
    }

    Process {
        id: briBackend
        command: ["bash", Caching.qsDir + "/../scripts/brightness.sh", "backend"]
        running: root.levelsActive
        stdout: StdioCollector {
            onStreamFinished: {
                root.usesDdcBrightness = this.text.trim() === "ddc";
                if (root.levelsActive && root.usesDdcBrightness && !briPollerTimer.running && !briPoller.running) {
                    briPollerTimer.interval = 150;
                    briPollerTimer.restart();
                }
            }
        }
    }

    Process {
        id: briPoller
        command: ["bash", Caching.qsDir + "/../scripts/brightness.sh", "get"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                let out = this.text.trim();
                if (out !== "" && !root.isDraggingBri) {
                    root.sysBrightness = parseInt(out) || 0;
                }
                if (root.levelsActive && (root.usesDdcBrightness || !OsdController.brightnessInitialized)) briPollerTimer.start();
            }
        }
    }

    ParallelAnimation {
        id: startupSequence
        NumberAnimation { target: root; property: "introStar"; to: 1.0; duration: root.night ? Night.opening(root.worn) : Night.opening("horizon"); easing.type: Easing.OutQuart }
    }

    property var exitCallback: null

    function startExit(onFinished) {
        startupSequence.stop();
        exitCallback = onFinished;
        closeSequence.restart();
    }

    SequentialAnimation {
        id: closeSequence
        NumberAnimation { target: root; property: "introStar"; to: 0.0; duration: 340; easing.type: Easing.OutQuad }
        ScriptAction {
            script: {
                if (root.exitCallback) {
                    let cb = root.exitCallback;
                    root.exitCallback = null;
                    cb();
                } else {
                    Quickshell.execDetached(["bash", Caching.anserinDir + "/scripts/qs_manager.sh", "close"]);
                }
            }
        }
    }

    Keys.onEscapePressed: (event) => {
        if (typeof masterWindow !== "undefined" && masterWindow.switchWidget) {
            masterWindow.switchWidget("hidden", "");
        } else {
            closeSequence.restart();
        }
        event.accepted = true;
    }

    readonly property bool darkMode: (0.2126 * ThemeBackend.base.r + 0.7152 * ThemeBackend.base.g + 0.0722 * ThemeBackend.base.b) < 0.5
    readonly property color cAccent: ThemeBackend.mauve
    readonly property color cAccent2: ThemeBackend.peach
    readonly property color cOnAccent: {
        const lum = 0.2126 * cAccent.r + 0.7152 * cAccent.g + 0.0722 * cAccent.b;
        return lum > 0.52 ? "#0b0e14" : "#ffffff";
    }

    // ---------- what it looks like (Edit panel): its own look, or a night one (features/night) ----------
    ControlActions {
        id: tileActions
        ctrl: root
        closeSeq: closeSequence
        briSync: briSyncDelay
        volSync: volSyncDelay
        micSync: micSyncDelay
        briThrottle: briCmdThrottle
        recCheckProc: recCheck
    }
    Loader {
        id: look
        anchors.fill: parent
        sourceComponent: ({ default: defaultLook, horizon: horizonLook, fox: foxLook, moon: moonLook })[root.worn] || null
    }
    Component { id: defaultLook; ControlDefaultView { ctrl: root; closeSeq: closeSequence; actions: tileActions } }
    Component { id: horizonLook; NightLooks.ControlHorizon { ctrl: root; closeSeq: closeSequence; actions: tileActions } }
    Component { id: foxLook; NightLooks.ControlFox { ctrl: root; closeSeq: closeSequence; actions: tileActions } }
    Component { id: moonLook; NightLooks.ControlMoon { ctrl: root; closeSeq: closeSequence; actions: tileActions } }
}
