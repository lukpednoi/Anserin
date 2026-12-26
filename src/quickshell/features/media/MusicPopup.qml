import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../../"
import "../../ui"
import "../../ui/media"
import "smart"
import "minimal"
import "."

Item {
    id: root
    visible: false
    focus: true

    property bool previewMode: false
    property bool frameless: false
    property string previewAppearance: "original"
    property string previewCover: ""
    // Music's settings (panel.music, set in Edit module)
    readonly property var appearanceSettings: PanelLayout.music
    // the section a style opens on (0 Equalizer, 1 Lyrics), chosen per style in Edit module
    function firstSection() { return PanelLayout.firstPage(appearance) === "eq" ? 0 : 1; }
    readonly property string appearance: previewMode ? previewAppearance : (["original", "m3", "m5", "minimal"].indexOf(appearanceSettings.style) >= 0 ? appearanceSettings.style : "original")
    // the lyrics' look for this style: "classic" (LyricsView), "code" (CodeLyricsView) or "words" (WordLyricsView),
    // panel.music.<style>Lyrics;
    // lyricsLookOverride forces one (previews)
    property string lyricsLookOverride: ""
    readonly property string lyricsLook: lyricsLookOverride !== "" ? lyricsLookOverride
                                       : (["code", "words"].indexOf(appearanceSettings[appearance + "Lyrics"]) >= 0
                                          ? appearanceSettings[appearance + "Lyrics"] : "classic")
    readonly property bool originalM3Background: appearance === "m3" && appearanceSettings.m3Background === "original"
    readonly property string coverMode: {
        if (appearance === "m5" || appearance === "minimal") return "image";
        let value = previewMode && previewCover ? previewCover : appearanceSettings[appearance + "Cover"];
        return ["original", "record", "image"].indexOf(value) >= 0 ? value : (appearance === "m3" ? "image" : "original");
    }
    readonly property bool active: root.visible && !root.previewMode
    // Smart ("m5") and Minimal ("minimal") manage their own spectrum/EQ visuals
    readonly property bool coverVisualizerEnabled: appearance !== "m5" && appearance !== "minimal" && appearanceSettings.cavaEnabled === true
    onAppearanceChanged: if (active) resetAndPlayIntro()
    onCoverVisualizerEnabledChanged: {
        if (active && coverVisualizerEnabled) registerCava();
        else unregisterCava();
    }

    function finishPreview() {
        introMain = introCover = introText = introControls = introSeparator = 1;
        introEqHeader = introEqSliders = introPresets = 1;
        maskRectOuter.drawProgress = maskRectOuter.perimeter;
    }

    property bool cavaRegistered: false

    function registerCava() {
        if (!root.active || !root.coverVisualizerEnabled) return;
        if (!cavaRegistered) {
            cavaRegistered = true;
            Cava.registerConsumer();
        }
    }

    function unregisterCava() {
        if (cavaRegistered) {
            cavaRegistered = false;
            Cava.unregisterConsumer();
        }
    }

    // sizeFactor shrinks the whole player when it is hosted in a smaller panel
    property real sizeFactor: 1

    function s(val) {
        return Scaler.s(val) * sizeFactor;
    }

    function formatTime(sec) {
        sec = Math.floor(sec || 0);
        let m = Math.floor(sec / 60), s = sec % 60;
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s;
    }

    property var exitCallback: null

    function startExit(onFinished) {
        introAnim.stop();
        chargeAnim.stop();
        exitCallback = onFinished;
        exitAnim.restart();
    }

    // false: show the player straight away, for hosts that animate it themselves
    property bool playIntro: true

    function resetAndPlayIntro() {
        exitAnim.stop();
        if (!playIntro) { finishPreview(); return; }
        introMain = 0;
        introCover = 0;
        introText = 0;
        introControls = 0;
        introSeparator = 0;
        introEqHeader = 0;
        introEqSliders = 0;
        introPresets = 0;
        maskRectOuter.drawProgress = 0;
        introAnim.restart();
        chargeAnim.restart();
    }

    property bool lyricsSubscribed: false

    // the Equalizer / Lyrics / Audio section (0 / 1 / 2), and the actions the custom stages share with the other styles
    property alias sectionIndex: bottomSectionSwitch.currentIndex
    function seekTo(val) {
        if (!root.targetPlayer || !root.targetPlayer.canSeek) return;
        if (Lyrics.player === root.targetPlayer) Lyrics.noteSeek(val);
        root.targetPlayer.position = val;
    }
    function setEqBand(band, db) {
        if (!root.manualEqEnabled) return;
        AudioProcessor.initialize();
        var temp = Object.assign({}, root.eqData);
        temp["b" + band] = db;
        temp.preset = "Custom";
        temp.pending = true;
        root.eqData = temp;
        root.lastEqUpdate = Date.now();
        root.execCmd(Caching.qsDir + `/features/media/equalizer.sh set_band ${band} ${db}`);
    }
    function openLyricsPicker() {
        lyricsPickerPopup.targetScreen = (root.Window && root.Window.window) ? root.Window.window.screen : null;
        lyricsPickerPopup.openPicker();
    }
    function applyPendingEq() {
        if (!root.eqData || !root.eqData.pending) return;
        var temp = Object.assign({}, root.eqData);
        temp.pending = false;
        root.eqData = temp;
        root.savedEqData = Object.assign({}, temp);
        root.lastEqUpdate = Date.now();
        root.triggerEqLightning();
        AudioProcessor.initialize();
        root.execCmd(Caching.qsDir + "/features/media/equalizer.sh apply");
    }

    function updateLyricsSubscription() {
        let shouldSub = root.active && (bottomSectionSwitch.currentIndex === 1);
        if (shouldSub && !lyricsSubscribed) {
            lyricsSubscribed = true;
            Lyrics.customPlayer = root.targetPlayer;
            Lyrics.subscribe();
        } else if (!shouldSub && lyricsSubscribed) {
            lyricsSubscribed = false;
            Lyrics.customPlayer = null;
            Lyrics.unsubscribe();
        } else if (shouldSub && lyricsSubscribed) {
            Lyrics.customPlayer = root.targetPlayer;
        }
    }

    // Tab / Shift+Tab step through the sections in the order the style shows them (Smart has no Audio section;
    // Minimal's tabs read Lyrics, Equalizer, Audio)
    function stepSection(dir) {
        const order = root.appearance === "m5" ? [0, 1] : (root.appearance === "minimal" ? [1, 0, 2] : [0, 1, 2]);
        const at = Math.max(0, order.indexOf(bottomSectionSwitch.currentIndex));
        bottomSectionSwitch.currentIndex = order[(at + dir + order.length) % order.length];
        root.updateLyricsSubscription();
    }

    Shortcut {
        sequence: "Tab"
        enabled: root.active
        onActivated: root.stepSection(1)
    }

    Shortcut {
        sequence: "Backtab"
        enabled: root.active
        onActivated: root.stepSection(-1)
    }

    onActiveChanged: {
        if (active) bottomSectionSwitch.currentIndex = root.firstSection();
        updateLyricsSubscription();
        if (active) {
            forceActiveFocus();
            resetAndPlayIntro();
            registerCava();
            triggerLocalArtFetch();
            metadataColumn.startMarqueeIfNeeded();
        } else {
            exitAnim.stop();
            unregisterCava();
            metadataColumn.stopMarquee();
            if (lyricsPickerPopup.visible || lyricsPickerPopup.opened) {
                lyricsPickerPopup.closePicker();
            }
            if (!root.previewMode && root.eqData && root.eqData.pending) {
                root.restoreLastSavedEqualizer();
            }
        }
    }

    Component.onCompleted: {
        if (previewMode) finishPreview();
        if (root.eqData) {
            root.savedEqData = Object.assign({}, root.eqData);
        }
        if (active) {
            forceActiveFocus();
            resetAndPlayIntro();
            registerCava();
            triggerLocalArtFetch();
            updateLyricsSubscription();
        }
    }

    Component.onDestruction: {
        unregisterCava();
        if (lyricsSubscribed) {
            lyricsSubscribed = false;
            Lyrics.unsubscribe();
        }
    }

    Text {
        id: eqMeasureText
        visible: false
        text: root.eqData && root.eqData.pending ? (typeof I18n !== "undefined" ? I18n.t("music.eq.apply") : "Apply") : (typeof I18n !== "undefined" ? I18n.t("music.eq.saved") : "Saved")
        font.family: ThemeBackend.fontFamily
        font.pixelSize: root.s(11.5)
        font.bold: true
    }

    Text {
        id: lyricsMeasureText
        visible: false
        text: root.appearance === "m3" ? "Select" : (typeof I18n !== "undefined" ? I18n.t("music.select_local_file", "Select file") : "Select file")
        font.family: ThemeBackend.fontFamily
        font.pixelSize: root.s(11.5)
        font.bold: true
    }

    property real actionBtnMorph: 0.0
    property real presetSlideProgress: 0.0

    readonly property real eqActionBtnWidth: Math.max(root.s(68), eqMeasureText.implicitWidth + root.s(26))
    readonly property real lyricsActionBtnWidth: Math.max(root.s(root.appearance === "m3" ? 68 : 116), lyricsMeasureText.implicitWidth + root.s(44))
    readonly property real actionBtnCurrentWidth: eqActionBtnWidth + (lyricsActionBtnWidth - eqActionBtnWidth) * actionBtnMorph

    ParallelAnimation {
        id: toLyricsAnim
        running: false
        NumberAnimation {
            target: root
            property: "actionBtnMorph"
            to: 1.0
            duration: 420
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "presetSlideProgress"
            to: 1.0
            duration: 400
            easing.type: Easing.OutCubic
        }
    }

    ParallelAnimation {
        id: toEqAnim
        running: false
        NumberAnimation {
            target: root
            property: "actionBtnMorph"
            to: 0.0
            duration: 420
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "presetSlideProgress"
            to: 0.0
            duration: 400
            easing.type: Easing.OutCubic
        }
    }

    property int barCount: 60
    property var rawBarLevels: []

    Binding {
        target: root
        property: "rawBarLevels"
        value: Cava.barLevels
        when: root.cavaRegistered && root.coverMode !== "image"
    }

    // Sub-bass and kick strength for the glow and the disc bounce
    property var beat: {
        let source = rawBarLevels;
        if (!source || source.length === 0) return { bass: 0.0, kick: 0.0 };

        let subBass = (source[0] || 0.0) * 0.50 + (source[1] || 0.0) * 0.35 + (source[2] || 0.0) * 0.15;
        let kickPunch = (source[1] || 0.0) * 0.30 + (source[2] || 0.0) * 0.45 + (source[3] || 0.0) * 0.25;
        let rawKick = Math.max(subBass, kickPunch);

        let kick = rawKick > 0.10 ? Math.min(1.0, Math.pow((rawKick - 0.10) / 0.90, 1.8) * 1.4) : 0.0;
        let bass = Math.max(0.0, Math.min(1.0, subBass * 0.6 + kickPunch * 0.4));

        return { bass: bass, kick: kick };
    }

    property real bassLevel: beat.bass
    property real kickLevel: beat.kick

    property var playerList: {
        if (!Mpris.players || !Mpris.players.values) return [];
        let list = [];
        let vals = Mpris.players.values;
        for (let i = 0; i < vals.length; i++) {
            if (vals[i]) list.push(vals[i]);
        }
        return list;
    }

    property var manualPlayer: null

    property var targetPlayer: {
        if (manualPlayer) {
            for (let i = 0; i < playerList.length; i++) {
                if (playerList[i] === manualPlayer) return MprisController.resolvePlayer(manualPlayer);
            }
        }
        return MprisController.activePlayer;
    }

    property bool hasTargetPlayer: targetPlayer !== null

    property var playerOptions: {
        let list = playerList;
        let names = [];
        let counts = {};
        for (let i = 0; i < list.length; i++) {
            let base = list[i].identity || list[i].desktopEntry || ("Player " + (i + 1));
            counts[base] = (counts[base] || 0) + 1;
        }
        for (let i = 0; i < list.length; i++) {
            let p = list[i];
            let base = p.identity || p.desktopEntry || ("Player " + (i + 1));
            if (counts[base] > 1 && p.trackTitle) {
                names.push(base + " (" + p.trackTitle + ")");
            } else {
                names.push(base);
            }
        }
        return names;
    }

    property int currentPlayerIndex: {
        if (!targetPlayer) return 0;
        for (let i = 0; i < playerList.length; i++) {
            if (playerList[i] === targetPlayer) return i;
        }
        return 0;
    }

    function selectPlayerByIndex(idx) {
        if (idx >= 0 && idx < playerList.length) {
            manualPlayer = MprisController.resolvePlayer(playerList[idx]);
            triggerLocalArtFetch();
        }
    }

    property real currentLivePosition: targetPlayer ? targetPlayer.position : 0

    Connections {
        target: root.targetPlayer
        function onPositionChanged() {
            if (!root.active) return;
            if (root.targetPlayer) root.currentLivePosition = root.targetPlayer.position;
        }
        function onPostTrackChanged() {
            if (!root.active) return;
            if (root.targetPlayer) root.currentLivePosition = root.targetPlayer.position;
            root.triggerLocalArtFetch();
        }
        function onTrackArtUrlChanged() {
            if (!root.active) return;
            root.triggerLocalArtFetch();
        }
        function onTrackTitleChanged() {
            if (!root.active) return;
            root.triggerLocalArtFetch();
        }
    }

    onTargetPlayerChanged: {
        if (targetPlayer) currentLivePosition = targetPlayer.position;
        triggerLocalArtFetch();
        updateLyricsSubscription();
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.active && root.hasTargetPlayer && root.targetPlayer.isPlaying
        onTriggered: {
            if (root.targetPlayer) {
                if (typeof root.targetPlayer.positionChanged === "function") {
                    root.targetPlayer.positionChanged();
                }
                root.currentLivePosition = root.targetPlayer.position;
            }
        }
    }

    property string localArtUrl: ""
    property string localBlur: ""
    property string localGrad: ""
    property string localTextColor: ""
    property string localDeviceIcon: "󰓃"
    property string localDeviceName: "Speaker"

    Process {
        id: customArtFetchProc
        command: [
            "bash",
            Caching.qsDir + "/features/media/art_fetch.sh",
            root.targetPlayer ? (root.targetPlayer.trackArtUrl || "") : "",
            root.targetPlayer ? (root.targetPlayer.trackTitle || "") : "",
            root.targetPlayer ? (root.targetPlayer.trackArtist || "") : ""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let txt = this.text.trim();
                if (txt !== "") {
                    try {
                        let d = JSON.parse(txt);
                        root.localArtUrl = d.artUrl || "";
                        root.localBlur = d.blur || "";
                        root.localGrad = d.grad || "";
                        root.localTextColor = d.textColor || "#cdd6f4";
                        root.localDeviceIcon = d.deviceIcon || "󰓃";
                        root.localDeviceName = d.deviceName || "Speaker";
                    } catch(e) {}
                }
            }
        }
    }

    function triggerLocalArtFetch() {
        if (root.previewMode) return;
        if (root.targetPlayer && root.targetPlayer !== MprisController.activePlayer) {
            customArtFetchProc.running = false;
            customArtFetchProc.running = true;
        } else if (root.targetPlayer && root.targetPlayer === MprisController.activePlayer) {
            if (!MprisController.artUrl) {
                MprisController.queueFetch();
            }
        }
    }

    property string activeArtUrl: (targetPlayer && targetPlayer === MprisController.activePlayer) ? MprisController.artUrl : localArtUrl
    property string activeBlur: (targetPlayer && targetPlayer === MprisController.activePlayer) ? MprisController.blur : localBlur
    property string activeGrad: (targetPlayer && targetPlayer === MprisController.activePlayer) ? MprisController.grad : localGrad
    property string activeTextColor: (targetPlayer && targetPlayer === MprisController.activePlayer) ? MprisController.textColor : (localTextColor || "#cdd6f4")
    property string activeDeviceIcon: (targetPlayer && targetPlayer === MprisController.activePlayer) ? MprisController.deviceIcon : localDeviceIcon
    property string activeDeviceName: (targetPlayer && targetPlayer === MprisController.activePlayer) ? MprisController.deviceName : localDeviceName

    readonly property bool manualEqEnabled: !(root.eqData && root.eqData.dyneq)

    property var eqData: {
        "b1": 0, "b2": 0, "b3": 0, "b4": 0, "b5": 0,
        "b6": 0, "b7": 0, "b8": 0, "b9": 0, "b10": 0,
        "preset": "Flat", "pending": false
    }

    property var savedEqData: ({
        "b1": 0, "b2": 0, "b3": 0, "b4": 0, "b5": 0,
        "b6": 0, "b7": 0, "b8": 0, "b9": 0, "b10": 0,
        "preset": "Flat", "pending": false
    })

    function restoreLastSavedEqualizer() {
        if (!manualEqEnabled) return;
        if (!root.savedEqData) return;
        var wasPending = root.eqData && root.eqData.pending;
        var needsRestore = wasPending;
        if (!needsRestore && root.eqData) {
            for (var i = 1; i <= 10; i++) {
                if (root.eqData["b" + i] !== root.savedEqData["b" + i]) {
                    needsRestore = true;
                    break;
                }
            }
        }
        var restored = Object.assign({}, root.savedEqData);
        restored.pending = false;
        root.eqData = restored;
        if (needsRestore) {
            root.lastEqUpdate = Date.now();
            if (root.savedEqData.preset && root.savedEqData.preset !== "Custom") {
                root.execCmd(Caching.qsDir + `/features/media/equalizer.sh preset ${root.savedEqData.preset}`);
            } else {
                for (var b = 1; b <= 10; b++) {
                    if (root.savedEqData["b" + b] !== undefined) {
                        root.execCmd(Caching.qsDir + `/features/media/equalizer.sh set_band ${b} ${root.savedEqData["b" + b]}`);
                    }
                }
            }
        }
    }

    property color eqAccentColor: ThemeBackend.mauve || "#cba6f7"
    property string accumulatedEqOut: ""
    property real lastEqUpdate: 0

    property real globalOrbitAngle: 0
    NumberAnimation on globalOrbitAngle {
        from: 0; to: Math.PI * 2
        duration: 90000
        loops: Animation.Infinite
        running: root.active && root.appearance !== "m5" && root.appearance !== "minimal"
    }

    property real eqLightningProgress: 0.0
    property real eqLightningFade: 1.0

    SequentialAnimation {
        id: eqLightningAnim
        running: false
        ScriptAction { script: { root.eqLightningFade = 0.0; root.eqLightningProgress = 0.0; } }
        NumberAnimation {
            target: root; property: "eqLightningProgress";
            from: 0.0; to: 10.0;
            duration: 650;
            easing.type: Easing.OutSine
        }
        PauseAnimation { duration: 150 }
        NumberAnimation {
            target: root; property: "eqLightningFade";
            from: 0.0; to: 1.0;
            duration: 800;
            easing.type: Easing.OutQuad
        }
        ScriptAction { script: { root.eqLightningProgress = 0.0; } }
    }

    function triggerEqLightning() {
        if (root.appearance !== "m5" && root.appearance !== "minimal") Sounds.playSfx("musicpopup/swoosh.wav", 0.75);
        eqLightningAnim.restart();
    }

    property real introMain: 0
    property real introCover: 0
    property real introText: 0
    property real introControls: 0
    property real introSeparator: 0
    property real introEqHeader: 0
    property real introEqSliders: 0
    property real introPresets: 0

    ParallelAnimation {
        id: introAnim
        running: false

        NumberAnimation { target: root; property: "introMain"; from: 0; to: 1.0; duration: 760; easing.type: Easing.OutQuart }

        SequentialAnimation {
            PauseAnimation { duration: 70 }
            NumberAnimation { target: root; property: "introCover"; from: 0; to: 1.0; duration: 810; easing.type: Easing.OutBack; easing.overshoot: 1.0 }
        }

        SequentialAnimation {
            PauseAnimation { duration: 150 }
            NumberAnimation { target: root; property: "introText"; from: 0; to: 1.0; duration: 760; easing.type: Easing.OutQuart }
        }

        SequentialAnimation {
            PauseAnimation { duration: 230 }
            NumberAnimation { target: root; property: "introControls"; from: 0; to: 1.0; duration: 760; easing.type: Easing.OutBack; easing.overshoot: 0.8 }
        }

        SequentialAnimation {
            PauseAnimation { duration: 310 }
            NumberAnimation { target: root; property: "introSeparator"; from: 0; to: 1.0; duration: 660; easing.type: Easing.OutQuart }
        }

        SequentialAnimation {
            PauseAnimation { duration: 370 }
            NumberAnimation { target: root; property: "introEqHeader"; from: 0; to: 1.0; duration: 710; easing.type: Easing.OutQuart }
        }

        SequentialAnimation {
            PauseAnimation { duration: 430 }
            NumberAnimation { target: root; property: "introEqSliders"; from: 0; to: 1.0; duration: 860; easing.type: Easing.OutExpo }
        }

        SequentialAnimation {
            PauseAnimation { duration: 550 }
            NumberAnimation { target: root; property: "introPresets"; from: 0; to: 1.0; duration: 810; easing.type: Easing.OutBack; easing.overshoot: 0.8 }
        }
    }

    SequentialAnimation {
        id: exitAnim
        running: false
        ParallelAnimation {
            NumberAnimation { target: root; property: "introPresets"; to: 0.0; duration: 130; easing.type: Easing.InBack }
            NumberAnimation { target: root; property: "introEqSliders"; to: 0.0; duration: 140; easing.type: Easing.InExpo }
            SequentialAnimation {
                PauseAnimation { duration: 30 }
                NumberAnimation { target: root; property: "introEqHeader"; to: 0.0; duration: 130; easing.type: Easing.InCubic }
                NumberAnimation { target: root; property: "introSeparator"; to: 0.0; duration: 130; easing.type: Easing.InCubic }
            }
            SequentialAnimation {
                PauseAnimation { duration: 50 }
                NumberAnimation { target: root; property: "introControls"; to: 0.0; duration: 140; easing.type: Easing.InBack }
                NumberAnimation { target: root; property: "introText"; to: 0.0; duration: 140; easing.type: Easing.InCubic }
                NumberAnimation { target: root; property: "introCover"; to: 0.0; duration: 150; easing.type: Easing.InBack }
            }
            SequentialAnimation {
                PauseAnimation { duration: 70 }
                NumberAnimation { target: root; property: "introMain"; to: 0.0; duration: 170; easing.type: Easing.InQuart }
            }
        }
        ScriptAction {
            script: {
                if (root.exitCallback) {
                    let cb = root.exitCallback;
                    root.exitCallback = null;
                    cb();
                }
            }
        }
    }

    property var borderColors: {
        var defaultColors = [ThemeBackend.mauve || "#cba6f7", ThemeBackend.blue || "#89b4fa", ThemeBackend.red || "#f38ba8", ThemeBackend.mauve || "#cba6f7"];
        var gradSource = root.activeGrad || (typeof MprisController !== "undefined" ? MprisController.grad : "");
        if (!gradSource) return defaultColors;

        var hexRegex = /#[0-9a-fA-F]{6}/g;
        var matches = gradSource.match(hexRegex);

        if (matches && matches.length >= 3) {
            return [matches[0], matches[1], matches[2], matches[0]];
        }
        return defaultColors;
    }

    property color bc1: borderColors[0] || ThemeBackend.mauve || "#cba6f7"
    property color bc2: borderColors[1] || ThemeBackend.blue || "#89b4fa"
    property color bc3: borderColors[2] || ThemeBackend.red || "#f38ba8"
    property color bc4: borderColors[3] || ThemeBackend.mauve || "#cba6f7"

    property color dynamicTextColor: {
        var rawCol = root.activeTextColor || (typeof MprisController !== "undefined" ? MprisController.textColor : "");
        if (rawCol) {
            var c = String(rawCol).trim();
            var match = c.match(/^(#[0-9a-fA-F]{6})/);
            if (match) return match[1];
        }
        return ThemeBackend.text || "#cdd6f4";
    }

    function execCmd(cmdStr) {
        var safeCmd = cmdStr.replace(/`/g, "\\`");
        var p = Qt.createQmlObject(`
            import Quickshell.Io
            Process {
                command: ["bash", "-c", \`${safeCmd}\`]
                running: true
                onExited: (exitCode) => destroy()
            }
        `, root);
    }

    function applyPresetOptimistically(presetName) {
        if (!manualEqEnabled) return;
        var presets = {
            "Flat": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
            "Bass": [5, 7, 5, 2, 1, 0, 0, 0, 1, 2],
            "Treble": [-2, -1, 0, 1, 2, 3, 4, 5, 6, 6],
            "Vocal": [-2, -1, 1, 3, 5, 5, 4, 2, 1, 0],
            "Pop": [2, 4, 2, 0, 1, 2, 4, 2, 1, 2],
            "Rock": [5, 4, 2, -1, -2, -1, 2, 4, 5, 6],
            "Jazz": [3, 3, 1, 1, 1, 1, 2, 1, 2, 3],
            "Classic": [0, 1, 2, 2, 2, 2, 1, 2, 3, 4]
        };
        if (presets[presetName]) {
            var temp = Object.assign({}, root.eqData);
            for (var i = 0; i < 10; i++) {
                temp["b" + (i + 1)] = presets[presetName][i];
            }
            temp.preset = presetName;
            temp.pending = false;
            root.eqData = temp;
            root.savedEqData = Object.assign({}, temp);

            root.lastEqUpdate = Date.now();

            root.triggerEqLightning();
            AudioProcessor.initialize();
            execCmd(Caching.qsDir + `/features/media/equalizer.sh preset ${presetName}`);
        }
    }

    property bool eqInitDone: false

    function applyEqState(text) {
        var outStr = text ? text.trim() : "";
        if (outStr.length === 0) return;

        // Our own writes land here too; skip them for a moment and re-read once they settle.
        var sinceLocal = Date.now() - root.lastEqUpdate;
        if (sinceLocal < 2000) {
            eqResyncTimer.interval = 2000 - sinceLocal;
            eqResyncTimer.restart();
            return;
        }

        try {
            var parsed = JSON.parse(outStr);
            root.eqData = parsed;
            if (!parsed.pending) {
                root.savedEqData = Object.assign({}, parsed);
            } else if (parsed.applied) {
                root.savedEqData = Object.assign({}, parsed, parsed.applied, { pending: false });
            }
        } catch(e) {}
    }

    // equalizer.sh keeps its state in this file; watch it instead of polling the script.
    FileView {
        id: eqStateFile
        path: Caching.runDir + "/music/eq_state.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.applyEqState(text())
        // The script creates the file with defaults on first use.
        onLoadFailed: {
            if (!root.previewMode && !root.eqInitDone && !eqInitProc.running) {
                root.eqInitDone = true;
                eqInitProc.running = true;
            }
        }
    }

    Timer {
        id: eqResyncTimer
        repeat: false
        onTriggered: eqStateFile.reload()
    }

    Process {
        id: eqInitProc
        running: false
        command: ["bash", "-c", Caching.qsDir + "/features/media/equalizer.sh get"]
        onExited: eqStateFile.reload()
    }

    LyricsPicker {
        id: lyricsPickerPopup
        targetScreen: (root.Window && root.Window.window) ? root.Window.window.screen : null
        onLyricsSelected: function(filePath, fileName) {
            Lyrics.loadLocalLyricsFile(filePath);
        }
    }

    Item {
        id: mainWrapper
        anchors.fill: parent

        scale: 0.92 + (0.08 * root.introMain)
        opacity: root.introMain
        transform: Translate { y: root.s(12) * (1 - root.introMain) }

        Item {
            anchors.fill: parent
            visible: !root.frameless

            Shape {
                id: maskRectOuter
                anchors.fill: parent
                visible: false
                layer.enabled: true
                preferredRendererType: Shape.GeometryRenderer

                property real sw: root.s(6)
                property real inset: (sw / 2) + root.s(0.5)
                property real w: width
                property real h: height
                property real r: ThemeBackend.borderRadius - inset

                property real straightLines: 2 * (w - 2 * inset - 2 * r) + 2 * (h - 2 * inset - 2 * r)
                property real arcLines: 2 * Math.PI * r
                property real perimeter: straightLines + arcLines

                property real drawProgress: 0

                NumberAnimation on drawProgress {
                    id: chargeAnim
                    from: 0
                    to: maskRectOuter.perimeter
                    duration: 1200
                    easing.type: Easing.OutCubic
                    running: false
                }

                ShapePath {
                    strokeWidth: maskRectOuter.sw
                    strokeColor: "black"
                    fillColor: "transparent"
                    capStyle: ShapePath.FlatCap

                    dashPattern: [maskRectOuter.perimeter / maskRectOuter.sw, maskRectOuter.perimeter / maskRectOuter.sw]
                    dashOffset: (maskRectOuter.perimeter - maskRectOuter.drawProgress) / maskRectOuter.sw

                    startX: maskRectOuter.inset
                    startY: maskRectOuter.h - maskRectOuter.inset - maskRectOuter.r

                    PathLine { x: maskRectOuter.inset; y: maskRectOuter.inset + maskRectOuter.r }
                    PathArc {
                        x: maskRectOuter.inset + maskRectOuter.r; y: maskRectOuter.inset
                        radiusX: maskRectOuter.r; radiusY: maskRectOuter.r; direction: PathArc.Clockwise
                    }
                    PathLine { x: maskRectOuter.w - maskRectOuter.inset - maskRectOuter.r; y: maskRectOuter.inset }
                    PathArc {
                        x: maskRectOuter.w - maskRectOuter.inset; y: maskRectOuter.inset + maskRectOuter.r
                        radiusX: maskRectOuter.r; radiusY: maskRectOuter.r; direction: PathArc.Clockwise
                    }
                    PathLine { x: maskRectOuter.w - maskRectOuter.inset; y: maskRectOuter.h - maskRectOuter.inset - maskRectOuter.r }
                    PathArc {
                        x: maskRectOuter.w - maskRectOuter.inset - maskRectOuter.r; y: maskRectOuter.h - maskRectOuter.inset
                        radiusX: maskRectOuter.r; radiusY: maskRectOuter.r; direction: PathArc.Clockwise
                    }
                    PathLine { x: maskRectOuter.inset + maskRectOuter.r; y: maskRectOuter.h - maskRectOuter.inset }
                    PathArc {
                        x: maskRectOuter.inset; y: maskRectOuter.h - maskRectOuter.inset - maskRectOuter.r
                        radiusX: maskRectOuter.r; radiusY: maskRectOuter.r; direction: PathArc.Clockwise
                    }
                }
            }

            Item {
                id: gradContainer
                anchors.fill: parent
                visible: false
                clip: true

                Rectangle {
                    width: Math.max(parent.width, parent.height) * 2
                    height: width
                    anchors.centerIn: parent

                    NumberAnimation on rotation {
                        from: 0; to: 360; duration: 5000
                        loops: Animation.Infinite
                        running: root.active && !root.frameless
                    }

                    gradient: Gradient {
                        GradientStop { position: 0.0; color: root.bc1; Behavior on color { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } } }
                        GradientStop { position: 0.33; color: root.bc2; Behavior on color { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } } }
                        GradientStop { position: 0.66; color: root.bc3; Behavior on color { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } } }
                        GradientStop { position: 1.0; color: root.bc4; Behavior on color { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } } }
                    }
                }
            }

            MultiEffect {
                source: gradContainer
                anchors.fill: parent
                maskEnabled: true
                maskSource: maskRectOuter
            }
        }

        Rectangle {
            id: innerBg
            anchors.fill: parent
            anchors.margins: root.frameless ? 0 : root.s(3)
            color: root.frameless ? "transparent" : (materialGlass.active ? "transparent" : ThemeBackend.base)
            WallpaperBlur {
                id: materialGlass
                anchors.fill: parent
                visible: !root.frameless
                radius: parent.radius
            }
                        radius: root.frameless ? 0 : ThemeBackend.borderRadius

            Rectangle {
                id: innerBgMask
                anchors.fill: parent
                radius: ThemeBackend.borderRadius
                visible: false
                layer.enabled: !root.frameless
            }

            Item {
                id: bgEffectsLayer
                anchors.fill: parent
                visible: !root.frameless

                layer.enabled: !root.frameless
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: innerBgMask
                }

                Item {
                    id: blurCrossfader
                    anchors.fill: parent
                    property string blurUrl: root.activeBlur ? (root.activeBlur.startsWith("file://") || root.activeBlur.startsWith("http") ? root.activeBlur : "file://" + root.activeBlur) : ""
                    property bool showingA: true

                    Image {
                        id: blurA
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        opacity: blurCrossfader.showingA && status === Image.Ready && root.hasTargetPlayer ? 0.9 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 800; easing.type: Easing.InOutQuad } }
                    }

                    Image {
                        id: blurB
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        opacity: !blurCrossfader.showingA && status === Image.Ready && root.hasTargetPlayer ? 0.9 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 800; easing.type: Easing.InOutQuad } }
                    }

                    Rectangle {
                        anchors.fill: parent
                        opacity: (root.hasTargetPlayer && root.activeBlur) ? 1.0 : 0.0
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.alpha(ThemeBackend.base, 0.55); Behavior on color { ColorAnimation { duration: 600 } } }
                            GradientStop { position: 0.5; color: Qt.alpha(ThemeBackend.base, 0.72); Behavior on color { ColorAnimation { duration: 600 } } }
                            GradientStop { position: 1.0; color: Qt.alpha(ThemeBackend.base, 0.90); Behavior on color { ColorAnimation { duration: 600 } } }
                        }
                        Behavior on opacity { NumberAnimation { duration: 800; easing.type: Easing.InOutQuad } }
                    }

                    onBlurUrlChanged: {
                        if (!blurUrl) {
                            blurA.source = "";
                            blurB.source = "";
                            return;
                        }
                        if (showingA) {
                            blurB.source = blurUrl;
                            showingA = false;
                        } else {
                            blurA.source = blurUrl;
                            showingA = true;
                        }
                    }

                    Component.onCompleted: {
                        if (blurUrl) {
                            blurA.source = blurUrl;
                            showingA = true;
                        }
                    }
                }

                Rectangle {
                    width: parent.width * 0.8; height: width; radius: width / 2
                    x: (parent.width / 2 - width / 2) + Math.cos(root.globalOrbitAngle * 2) * root.s(150)
                    y: (parent.height / 2 - height / 2) + Math.sin(root.globalOrbitAngle * 2) * root.s(100)

                    opacity: (root.targetPlayer && root.targetPlayer.isPlaying) ? 0.025 : (root.hasTargetPlayer ? 0.01 : 0.0)
                    color: (root.targetPlayer && root.targetPlayer.isPlaying) ? (ThemeBackend.mauve || "#cba6f7") : (ThemeBackend.surface2 || "#585b70")
                    Behavior on color { ColorAnimation { duration: 1000 } }
                    Behavior on opacity { NumberAnimation { duration: 1000 } }
                }

                Rectangle {
                    width: parent.width * 0.9; height: width; radius: width / 2
                    x: (parent.width / 2 - width / 2) + Math.sin(root.globalOrbitAngle * 1.5) * root.s(-150)
                    y: (parent.height / 2 - height / 2) + Math.cos(root.globalOrbitAngle * 1.5) * root.s(-100)

                    opacity: (root.targetPlayer && root.targetPlayer.isPlaying) ? 0.025 : (root.hasTargetPlayer ? 0.01 : 0.0)
                    color: (root.targetPlayer && root.targetPlayer.isPlaying) ? (ThemeBackend.blue || "#89b4fa") : (ThemeBackend.surface1 || "#45475a")
                    Behavior on color { ColorAnimation { duration: 1000 } }
                    Behavior on opacity { NumberAnimation { duration: 1000 } }
                }
            }

            Item {
                id: designSurface
                anchors.fill: parent
                anchors.margins: root.s(16)
                visible: root.appearance === "m3"
                Rectangle {
                    objectName: "music-m3-cover-panel"
                    visible: root.appearance === "m3" && !root.originalM3Background
                    width: coverSlot.width + root.s(24); height: parent.height
                    radius: ThemeBackend.borderRadius; color: Qt.alpha(ThemeBackend.mantle, .9)
                }
                Rectangle {
                    objectName: "music-m3-content-panel"
                    visible: root.appearance === "m3" && !root.originalM3Background
                    x: panelSlot.x - root.s(12); width: panelSlot.width + root.s(24); height: parent.height
                    radius: ThemeBackend.borderRadius; color: Qt.alpha(ThemeBackend.mantle, .9)
                }
                Item { id: coverSlot; x: root.s(12); y: root.s(12); width: (parent.width-root.s(16))*.47-root.s(24); height: width }
                ColumnLayout { id: metaSlot; spacing: 0; x: coverSlot.x; y: coverSlot.y+coverSlot.height+root.s(16); width: coverSlot.width; height: parent.height-y-root.s(12) }
                ColumnLayout {
                    id: panelSlot
                    spacing: 0
                    x: (parent.width-root.s(16))*.47+root.s(28)
                    y: root.s(12)
                    width: parent.width-x-root.s(12)
                    height: parent.height-root.s(24)
                }
            }

            ColumnLayout {
                id: originalLayout
                visible: root.appearance === "original"
                anchors.fill: parent
                anchors.margins: root.s(18)
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.s(224)
                    spacing: root.s(16)

                    Item {
                        id: coverHost
                        Layout.preferredWidth: root.s(224)
                        Layout.preferredHeight: root.s(224)
                        Layout.alignment: Qt.AlignVCenter

                        opacity: root.coverMode === "image" ? 1 : root.introCover
                        transform: Translate { x: root.coverMode === "image" ? 0 : root.s(-35) * (1 - root.introCover); y: root.coverMode === "image" ? 0 : root.s(9) * (1 - root.introCover) }

                        MusicCoverVisual {
                            id: coverVisual
                            anchors.fill: parent
                            hostRoot: root
                        }
                    }
                    MusicMetadataColumn {
                        id: metadataColumn
                        hostRoot: root
                        Layout.minimumWidth: root.appearance === "original" ? -1 : 0
                        Layout.maximumWidth: root.appearance === "m3" ? metaSlot.width : Infinity
                        Layout.fillHeight: root.appearance === "m3"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        Layout.topMargin: -root.s(14)
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.s(2)
                    Layout.topMargin: root.s(16)
                    Layout.bottomMargin: root.s(16)
                    color: "#1AFFFFFF"
                    radius: root.s(1)

                    opacity: root.introSeparator
                    transform: Translate { y: root.s(12) * (1 - root.introSeparator) }
                }

                ColumnLayout {
                    id: bottomPanel
                    Layout.minimumWidth: root.appearance === "original" ? -1 : 0
                    Layout.maximumWidth: root.appearance === "original" ? Infinity : panelSlot.width
                    Layout.fillHeight: root.appearance !== "original"
                    Layout.fillWidth: true
                    spacing: root.s(12)

                    RowLayout {
                        Layout.fillWidth: true
                        opacity: root.introEqHeader
                        transform: Translate { y: root.s(12) * (1 - root.introEqHeader) }

                        Switch {
                            id: bottomSectionSwitch
                            objectName: "music-bottom-section"
                            Layout.preferredHeight: root.s(26)
                            Layout.preferredWidth: root.s(root.appearance === "m3" ? 220 : 260)
                            implicitHeight: root.s(26)
                            implicitWidth: root.s(root.appearance === "m3" ? 220 : 260)
                            options: [
                                typeof I18n !== "undefined" ? I18n.t("music.equalizer", "Equalizer") : "Equalizer",
                                typeof I18n !== "undefined" ? I18n.t("music.lyrics", "Lyrics") : "Lyrics",
                                typeof I18n !== "undefined" ? I18n.t("music.audio", "Audio") : "Audio"
                            ]
                            // the style's first page (firstSection), set again on each opening in the Anserin interface
                            currentIndex: root.firstSection()
                            accentColor: ThemeBackend.mauve || "#cba6f7"
                            baseColor: ThemeBackend.surface0 || "#313244"
                            textColor: ThemeBackend.subtext0 || "#a6adc8"
                            activeTextColor: ThemeBackend.base || "#1e1e2e"
                            cornerRadius: ThemeBackend.borderRadius
                            fontPixelSize: root.s(11.5)
                            onCurrentIndexChanged: {
                                root.updateLyricsSubscription();
                                if (currentIndex === 1) {
                                    toEqAnim.stop();
                                    toLyricsAnim.restart();
                                    root.restoreLastSavedEqualizer();
                                } else {
                                    toLyricsAnim.stop();
                                    root.restoreLastSavedEqualizer();
                                    toEqAnim.restart();
                                }
                            }
                            onValueChanged: (index, val) => {
                                currentIndex = index;
                            }
                        }

                        Item { Layout.fillWidth: true }

                        ClickButton {
                            id: actionBtn
                            objectName: "music-action"
                            visible: bottomSectionSwitch.currentIndex !== 2
                            Layout.preferredHeight: root.s(26)
                            Layout.preferredWidth: root.actionBtnCurrentWidth
                            implicitWidth: root.actionBtnCurrentWidth
                            cornerRadius: ThemeBackend.borderRadius
                            horizontalPadding: root.s(12)
                            buttonIcon: bottomSectionSwitch.currentIndex === 1 && root.actionBtnMorph > 0.45 ? "󰈔" : ""
                            buttonText: {
                                if (bottomSectionSwitch.currentIndex === 1 && root.actionBtnMorph > 0.35) {
                                    return root.appearance === "m3" ? "Select" : (typeof I18n !== "undefined" ? I18n.t("music.select_local_file", "Select file") : "Select file");
                                }
                                return root.eqData && root.eqData.pending ? I18n.t("music.eq.apply") : I18n.t("music.eq.saved");
                            }
                            textFontSize: root.s(11.5)
                            iconFontSize: root.s(13)
                            accentColor: {
                                if (root.actionBtnMorph >= 0.5) {
                                    return ThemeBackend.surface0 || "#313244";
                                }
                                return root.eqData && root.eqData.pending ? (ThemeBackend.mauve || "#cba6f7") : (ThemeBackend.surface0 || "#313244");
                            }
                            textColor: {
                                if (root.actionBtnMorph >= 0.5) {
                                    return ThemeBackend.text || "#cdd6f4";
                                }
                                return root.eqData && root.eqData.pending ? (ThemeBackend.base || "#1e1e2e") : (ThemeBackend.text || "#cdd6f4");
                            }
                            enabled: bottomSectionSwitch.currentIndex === 1 ? (root.hasTargetPlayer && !Lyrics.loading) : root.manualEqEnabled
                            opacity: bottomSectionSwitch.currentIndex === 1 ? (root.hasTargetPlayer && !Lyrics.loading ? 1.0 : 0.45) : 1.0
                            Behavior on opacity { NumberAnimation { duration: 300 } }
                            Behavior on accentColor { ColorAnimation { duration: 320 } }
                            Behavior on textColor { ColorAnimation { duration: 320 } }
                            onClicked: {
                                if (bottomSectionSwitch.currentIndex === 1) root.openLyricsPicker();
                                else root.applyPendingEq();
                            }
                        }

                        Item {
                            id: presetTextContainer
                            Layout.preferredHeight: root.s(26)
                            Layout.preferredWidth: (presetLabelText.implicitWidth + root.s(12)) * Math.max(0.0, 1.0 - root.presetSlideProgress)
                            implicitWidth: Layout.preferredWidth
                            visible: root.presetSlideProgress < 0.99 && bottomSectionSwitch.currentIndex !== 2
                            opacity: Math.max(0.0, 1.0 - root.presetSlideProgress)
                            clip: true

                            Text {
                                id: presetLabelText
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.s(12) + (root.s(24) * root.presetSlideProgress)
                                text: root.eqData && root.eqData.preset ? I18n.t("music.presets." + root.eqData.preset.toLowerCase()) : I18n.t("music.presets.flat")
                                color: ThemeBackend.subtext0 || "#a6adc8"
                                font.family: ThemeBackend.fontFamily
                                font.pixelSize: root.s(13)
                                font.bold: true
                            }
                        }
                    }

                    Item {
                        id: bottomViewsContainer
                        objectName: "music-content-viewport"
                        clip: root.appearance === "m3"
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.s(235)
                        Layout.fillHeight: root.appearance !== "original"

                        MusicEqPanel {
                            id: eqView
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.width
                            hostRoot: root
                            sectionIndex: bottomSectionSwitch.currentIndex
                            containerHeight: bottomViewsContainer.height
                        }

                        MusicLyricsPanel {
                            id: lyricsView
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.width
                            hostRoot: root
                            sectionIndex: bottomSectionSwitch.currentIndex
                        }

                        MusicAudioPanel {
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.width
                            hostRoot: root
                            sectionIndex: bottomSectionSwitch.currentIndex
                        }
                    }
                }
            }
            // Smart ("m5") & Minimal ("minimal"): full custom stages at 625 x 565, scaled to page
            Item {
                id: ambientHost
                anchors.fill: parent
                visible: root.appearance === "m5" || root.appearance === "minimal"
                layer.enabled: visible && !root.frameless
                // drawn at the screen's scale, else the layer is 1x and stretched (blurry text at scale 1.2)
                layer.textureSize: Qt.size(Math.ceil(width * (Screen.devicePixelRatio || 1)),
                                           Math.ceil(height * (Screen.devicePixelRatio || 1)))
                layer.effect: MultiEffect { maskEnabled: true; maskSource: innerBgMask }
                Loader {
                    active: root.appearance === "m5"
                    sourceComponent: SmartMusicStage {
                        host: root
                        renderScale: ambientHost.width / 625 * (Screen.devicePixelRatio || 1)
                        pageScale: ambientHost.width / 625
                        transform: Scale { xScale: ambientHost.width / 625; yScale: ambientHost.height / 565 }
                    }
                }
                Loader {
                    active: root.appearance === "minimal"
                    sourceComponent: MinimalMusicStage {
                        host: root
                        renderScale: ambientHost.width / 625 * (Screen.devicePixelRatio || 1)
                        pageScale: ambientHost.width / 625
                        transform: Scale { xScale: ambientHost.width / 625; yScale: ambientHost.height / 565 }
                    }
                }
            }
        }
    }

    Binding { target: coverVisual.vinylBase; property: "rotation"; value: 0; when: root.coverMode === "image"; restoreMode: Binding.RestoreBindingOrValue }
    Rectangle {
        parent: coverVisual.vinylBase
        visible: root.coverMode === "record"
        anchors.centerIn: parent
        width: parent.width * .044; height: width; radius: width/2
        color: ThemeBackend.crust
    }
    states: [
        State {
            name: "m3"; when: root.appearance === "m3"
            ParentChange { target: coverHost; parent: coverSlot; x: 0; y: 0; width: coverSlot.width; height: coverSlot.height }
            ParentChange { target: metadataColumn; parent: metaSlot }
            ParentChange { target: bottomPanel; parent: panelSlot }
            ParentChange { target: presetTextContainer; parent: eqView.presetChoices }
        }
    ]

}
