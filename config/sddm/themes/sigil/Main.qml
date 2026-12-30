import QtQuick

// Anserin Sigil — Minimal Celestial SDDM Theme (Qt6)
// Real-time GLSL nebula & pinpoint Binary Star + 3D parting stardust + curved constellation
// password orbs (with optional character reveal inside spheres & delete implosion) +
// always-on HH:MM:SS Starlight Roll clock + magnetic floating celestial controls.
Rectangle {
    id: root
    width: 1560
    height: 880
    color: "#05060b"
    clip: true

    readonly property real uiScale: Math.max(0.75, Math.min(1.45, height / 880.0))

    // Bundled self-contained fonts (regular files, zero symlinks)
    FontLoader { id: uiFontLoader; source: Qt.resolvedUrl("font/GoogleSansFlex.ttf") }
    FontLoader { id: monoFontLoader; source: Qt.resolvedUrl("font/JetBrainsMono-SemiBold.ttf") }
    readonly property string uiFont: uiFontLoader.status === FontLoader.Ready ? uiFontLoader.name : "sans-serif"
    readonly property string monoFont: monoFontLoader.status === FontLoader.Ready ? monoFontLoader.name : "monospace"

    // SDDM models & state
    property var accountList: ["User"]
    property int accountIdx: 0
    property var sessionList: [{ name: "Hyprland", file: "", modelIndex: 0, isAnserin: false }]
    property int sessionIdx: 0
    property var anserinSession: null
    property var plainHyprSession: null

    readonly property bool isPreviewMode: (typeof sddm === "undefined") || !enabled
    readonly property bool anserinAvailable: isPreviewMode || anserinSession !== null
    property bool anserinOn: (typeof config === "undefined" || config.AutoAnserin !== "no") && anserinAvailable
    property bool showPassword: false
    property string passwordText: ""
    property bool busy: false
    property bool unlocked: false

    readonly property color accentColor: errorMix > 0.2 ? "#f38ba8" : (anserinOn ? "#cba6f7" : "#8dc7f7")
    readonly property color secondaryColor: errorMix > 0.2 ? "#fab387" : (anserinOn ? "#94e2d5" : "#c8defa")

    // Live animation uniforms & springs
    property real animTime: 0.0
    property real mouseX: width * 0.5
    property real mouseY: height * 0.5
    property real _prevMx: width * 0.5
    property real _prevMy: height * 0.5
    property real mouseVx: 0.0
    property real mouseVy: 0.0

    property real anserinMix: anserinOn ? 1.0 : 0.0
    property real eyeVal: 0.0
    property real errorMix: 0.0
    property real unlockMix: 0.0
    property real energy: 0.0
    property real pulse: 1.2
    property real parallaxX: 0.0
    property real parallaxY: 0.0

    property var _spAnserin: null
    property var _spEye: null
    property var _spError: null
    property var _spUnlock: null
    property var _spPx: null
    property var _spPy: null

    function _makeSpring(initial, k, d) {
        return {
            x: initial, target: initial, v: 0, k: k, d: d,
            step: function(dt) {
                const f = -this.k * (this.x - this.target) - this.d * this.v;
                this.v += f * dt;
                this.x += this.v * dt;
                return this.x;
            },
            snap: function(val) { this.x = val; this.target = val; this.v = 0; }
        };
    }

    function loadRealSddmModels() {
        const users = [];
        if (typeof userModel !== "undefined" && userModel && userModel.count > 0) {
            for (let i = 0; i < userModel.count; i++) {
                const idx = userModel.index(i, 0);
                const name = userModel.data(idx, Qt.UserRole + 1) || userModel.data(idx, 0);
                if (name && String(name).length > 0) users.push(String(name));
            }
        }
        accountList = users.length > 0 ? users : ["User"];
        const lastU = (typeof userModel !== "undefined" && userModel && userModel.lastUser) ? String(userModel.lastUser) : "";
        const uPos = accountList.indexOf(lastU);
        accountIdx = uPos >= 0 ? uPos : 0;

        const sess = [];
        let foundAns = null;
        let foundPlain = null;
        if (typeof sessionModel !== "undefined" && sessionModel && sessionModel.count > 0) {
            for (let j = 0; j < sessionModel.count; j++) {
                const sIdx = sessionModel.index(j, 0);
                const sFile = String(sessionModel.data(sIdx, Qt.UserRole + 1) || "");
                const sName = sessionModel.data(sIdx, Qt.UserRole + 4) || sessionModel.data(sIdx, Qt.DisplayRole) || sessionModel.data(sIdx, 0);
                if (sName) {
                    const fLow = sFile.toLowerCase();
                    const nLow = String(sName).toLowerCase();
                    const isAns = fLow.indexOf("anserin-hyprland") !== -1 || nLow.indexOf("anserin") !== -1;
                    const entry = { name: String(sName), file: sFile, modelIndex: j, isAnserin: isAns };
                    if (isAns) {
                        if (!foundAns) foundAns = entry;
                    } else {
                        sess.push(entry);
                        if ((fLow.indexOf("hyprland") !== -1 || nLow.indexOf("hyprland") !== -1) && !foundPlain) {
                            foundPlain = entry;
                        }
                    }
                }
            }
        }
        if (sess.length === 0) sess.push(foundAns ? foundAns : { name: "Hyprland", file: "", modelIndex: 0, isAnserin: false });
        sessionList = sess;
        anserinSession = foundAns;
        plainHyprSession = foundPlain;

        if (foundPlain) {
            sessionIdx = sess.indexOf(foundPlain);
        } else if (typeof sessionModel !== "undefined" && sessionModel && sessionModel.lastIndex >= 0) {
            let match = 0;
            for (let k = 0; k < sess.length; k++) {
                if (sess[k].modelIndex === sessionModel.lastIndex) { match = k; break; }
            }
            sessionIdx = match;
        } else {
            sessionIdx = 0;
        }
        anserinOn = (typeof config === "undefined" || config.AutoAnserin !== "no") && anserinAvailable;
    }

    function resolvedSessionIndex() {
        if (anserinOn && anserinSession) return anserinSession.modelIndex;
        const chosen = sessionList[sessionIdx];
        return chosen ? chosen.modelIndex : 0;
    }

    Component.onCompleted: {
        loadRealSddmModels();
        _spAnserin = _makeSpring(anserinOn ? 1.0 : 0.0, 62, 13);
        _spEye = _makeSpring(0.0, 210, 16);
        _spError = _makeSpring(0.0, 105, 13);
        _spUnlock = _makeSpring(0.0, 42, 11);
        _spPx = _makeSpring(0.0, 50, 12);
        _spPy = _makeSpring(0.0, 50, 12);
        if (!isPreviewMode) keyCatcher.forceActiveFocus();
    }

    onAnserinOnChanged: if (_spAnserin) _spAnserin.target = anserinOn ? 1.0 : 0.0
    onShowPasswordChanged: {
        if (_spEye) _spEye.target = showPassword ? 1.0 : 0.0;
        sigilCanvas.syncReveal(showPassword);
    }

    // ---- Real SDDM Login Signals ----
    Connections {
        target: typeof sddm !== "undefined" ? sddm : null
        ignoreUnknownSignals: true
        function onLoginFailed() {
            root.triggerFail();
        }
        function onLoginSucceeded() {
            root.triggerUnlockVisual();
        }
    }

    function handleChar(ch) {
        if (busy || unlocked || passwordText.length >= 24) return;
        passwordText += ch;
        audio.playKey(passwordText.length);
        sigilCanvas.pushChar(ch);
        energy = Math.min(1.1, energy + 0.5);
        pulse = 0.01;
    }

    function handleBackspace() {
        if (busy || unlocked || passwordText.length === 0) return;
        passwordText = passwordText.slice(0, -1);
        audio.playBackspace();
        sigilCanvas.popChar();
        energy = Math.min(0.9, energy + 0.25);
    }

    function handleClear() {
        if (busy || unlocked || passwordText.length === 0) return;
        passwordText = "";
        audio.playBackspace();
        sigilCanvas.clearAnimated();
    }

    function triggerFail() {
        busy = true;
        unlocked = false;
        audio.playFail();
        if (_spError) _spError.target = 1.0;
        pulse = 0.01;
        sigilCanvas.triggerFailBurst();
        failResetTimer.restart();
    }

    function triggerUnlockVisual() {
        unlocked = true;
        audio.playUnlock();
        if (_spUnlock) _spUnlock.target = 1.0;
        pulse = 0.01;
    }

    function submitLogin() {
        if (busy || unlocked) return;
        if (passwordText.length === 0) {
            triggerFail();
            return;
        }
        busy = true;
        const user = accountList[accountIdx] || "User";
        const sIndex = resolvedSessionIndex();
        if (typeof sddm !== "undefined" && sddm && typeof sddm.login === "function") {
            sddm.login(user, passwordText, sIndex);
        } else {
            triggerUnlockVisual();
        }
    }

    Timer {
        id: failResetTimer
        interval: 920
        onTriggered: {
            if (root._spError) root._spError.target = 0.0;
            sigilCanvas.clearAnimated();
            root.passwordText = "";
            root.busy = false;
            if (!root.isPreviewMode) keyCatcher.forceActiveFocus();
        }
    }

    // ---- Unified 60 FPS Simulation Loop (gated on visible!) ----
    FrameAnimation {
        running: root.visible
        onTriggered: {
            const dt = Math.min(0.05, Math.max(0.001, frameTime));
            root.animTime += dt;
            root.energy = Math.max(0.0, root.energy - dt * 1.5);
            if (root.pulse < 1.15) root.pulse += dt * 1.15;

            root.mouseVx = (root.mouseX - root._prevMx) / Math.max(0.004, dt);
            root.mouseVy = (root.mouseY - root._prevMy) / Math.max(0.004, dt);
            root._prevMx = root.mouseX;
            root._prevMy = root.mouseY;

            const mNx = root.width > 0 ? root.mouseX / root.width : 0.5;
            const mNy = root.height > 0 ? root.mouseY / root.height : 0.5;

            if (root._spPx) {
                root._spPx.target = (mNx - 0.5) * 30.0 * root.uiScale;
                root._spPy.target = (mNy - 0.5) * 30.0 * root.uiScale;
                root.parallaxX = root._spPx.step(dt);
                root.parallaxY = root._spPy.step(dt);
                root.anserinMix = root._spAnserin.step(dt);
                root.eyeVal = root._spEye.step(dt);
                root.errorMix = root._spError.step(dt);
                root.unlockMix = root._spUnlock.step(dt);
            }

            sigilCanvas.stepPhysics(dt);
            controls.stepMagnetic(dt, root.mouseX, root.mouseY);
        }
    }

    // ---- 1. Real-Time Qt6 GLSL Nebula & Binary Star Backdrop ----
    ShaderEffect {
        id: bgShader
        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("shaders/sigil_bg.frag.qsb")

        property vector2d uRes: Qt.vector2d(Math.max(1, root.width), Math.max(1, root.height))
        property real uTime: root.animTime
        property vector2d uMouse: Qt.vector2d(
            root.width > 0 ? root.mouseX / root.width : 0.5,
            root.height > 0 ? root.mouseY / root.height : 0.5
        )
        property real uAnserin: Math.max(0.0, Math.min(1.0, root.anserinMix))
        property real uEnergy: Math.min(1.1, root.energy + root.passwordText.length * 0.03)
        property real uPulse: root.pulse
        property real uError: Math.max(0.0, Math.min(1.0, root.errorMix))
        property real uUnlock: Math.max(0.0, Math.min(1.0, root.unlockMix))
    }

    // ---- 2. 60 FPS 3D Parting Stardust, Silk Filaments & Orbiting Password Orbs ----
    SigilCanvas {
        id: sigilCanvas
        anchors.fill: parent
        uiScale: root.uiScale
        time: root.animTime
        mouseX: root.mouseX
        mouseY: root.mouseY
        mouseVx: root.mouseVx
        mouseVy: root.mouseVy
        parallaxX: root.parallaxX
        parallaxY: root.parallaxY
        anserinOn: root.anserinOn
        showPassword: root.showPassword
        errorMix: root.errorMix
        unlockMix: root.unlockMix
        monoFont: root.monoFont
    }

    // ---- 3. Full-Screen Pointer Tracking (Passes clicks cleanly to buttons) ----
    HoverHandler {
        id: pointerHover
        enabled: !root.isPreviewMode
        onPointChanged: {
            root.mouseX = point.position.x;
            root.mouseY = point.position.y;
        }
    }

    // ---- 4. Always-On Celestial Living Digits Clock (Zero Hover Glow) ----
    SigilClock {
        id: clock
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.round(48 * root.uiScale)
        uiScale: root.uiScale
        time: root.animTime
        anserinMix: root.anserinMix
        accentColor: root.accentColor
        secondaryColor: root.secondaryColor
        uiFont: root.uiFont
        monoFont: root.monoFont
        opacity: Math.max(0.0, 1.0 - root.unlockMix * 1.4)
        onSparkRequested: (sx, sy) => {
            if (!root.isPreviewMode) sigilCanvas.spawnSparks(sx, sy, 4, "");
        }
    }

    // ---- 5. Floating Magnetic Celestial Controls ----
    SigilControls {
        id: controls
        anchors.fill: parent
        uiScale: root.uiScale
        time: root.animTime
        anserinMix: root.anserinMix
        eyeVal: root.eyeVal
        accentColor: root.accentColor
        secondaryColor: root.secondaryColor
        uiFont: root.uiFont
        userName: root.accountList[root.accountIdx] || "User"
        sessionName: (root.sessionList[root.sessionIdx] && root.sessionList[root.sessionIdx].name) ? root.sessionList[root.sessionIdx].name : "Hyprland"
        anserinAvailable: root.anserinAvailable
        anserinOn: root.anserinOn
        showPassword: root.showPassword
        canSuspend: typeof sddm === "undefined" ? true : !!sddm.canSuspend
        canReboot: typeof sddm === "undefined" ? true : !!sddm.canReboot
        canPowerOff: typeof sddm === "undefined" ? true : !!sddm.canPowerOff
        opacity: Math.max(0.0, 1.0 - root.unlockMix * 1.5)

        onHovered: if (!root.isPreviewMode) audio.playHover()
        onCycleUser: (sx, sy) => {
            if (root.busy || root.unlocked) return;
            root.accountIdx = (root.accountIdx + 1) % root.accountList.length;
            audio.playCycle();
            sigilCanvas.spawnSparks(sx, sy, 9, "");
            keyCatcher.forceActiveFocus();
        }
        onCycleSession: (sx, sy) => {
            if (root.busy || root.unlocked) return;
            root.sessionIdx = (root.sessionIdx + 1) % root.sessionList.length;
            audio.playCycle();
            sigilCanvas.spawnSparks(sx, sy, 9, "");
            keyCatcher.forceActiveFocus();
        }
        onToggleAnserin: (sx, sy) => {
            if (root.busy || root.unlocked) return;
            root.anserinOn = !root.anserinOn;
            audio.playToggle(root.anserinOn);
            root.pulse = 0.01;
            const col = root.anserinOn ? "203,166,247" : "141,199,247";
            sigilCanvas.spawnSparks(sx, sy, 12, col);
            sigilCanvas.spawnBeam(sx, sy, col);
            keyCatcher.forceActiveFocus();
        }
        onToggleReveal: (sx, sy) => {
            if (root.busy || root.unlocked) return;
            root.showPassword = !root.showPassword;
            audio.playReveal(root.showPassword);
            sigilCanvas.spawnSparks(sx, sy, 8, "");
            keyCatcher.forceActiveFocus();
        }
        onTriggerPower: (action, sx, sy) => {
            audio.playPower();
            sigilCanvas.spawnSparks(sx, sy, 10, action === "poweroff" ? "243,139,168" : "");
            if (typeof sddm === "undefined" || !sddm) return;
            if (action === "suspend" && sddm.canSuspend) sddm.suspend();
            else if (action === "reboot" && sddm.canReboot) sddm.reboot();
            else if (action === "poweroff" && sddm.canPowerOff) sddm.powerOff();
        }
    }

    // ---- 6. Safe Optional Procedural WAV Sound Player ----
    SigilAudio {
        id: audio
        soundEnabled: !root.isPreviewMode && (typeof config === "undefined" || config.Sound !== "no")
    }

    // ---- 7. Always-Ready Direct Keyboard Input ----
    Item {
        id: keyCatcher
        focus: !root.isPreviewMode
        Keys.onPressed: event => {
            if (root.isPreviewMode) return;
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true;
                root.submitLogin();
            } else if (event.key === Qt.Key_Backspace) {
                event.accepted = true;
                root.handleBackspace();
            } else if (event.key === Qt.Key_Escape) {
                event.accepted = true;
                root.handleClear();
            } else if (event.text && event.text.length === 1 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                const code = event.text.charCodeAt(0);
                if (code >= 32 && code !== 127) {
                    event.accepted = true;
                    root.handleChar(event.text);
                }
            }
        }
    }
}
