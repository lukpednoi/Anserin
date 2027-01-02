import QtQuick
import "../../"

// GPU-accelerated 3D ASCII Eye interactive wallpaper (.Anserin).
// Uses a 1-time Canvas glyph atlas + ascii_eye.frag.qsb ShaderEffect + CursorTracker (60 Hz C++ watcher).
// Releases CursorTracker and pauses FrameAnimation completely when not active/visible.
Item {
    id: root
    property var screen: null
    property string wallpaperId: "ascii-eye"
    property bool active: true
    property real pixelScale: 1.0

    readonly property var cfg: AnserinWallpapers.settingsFor(wallpaperId)
    readonly property var palette: AnserinWallpapers.eyePresets[cfg.preset] || AnserinWallpapers.eyePresets.original
    readonly property bool isLive: active && visible
    readonly property bool shaderFailed: GraphicsInfo.api === GraphicsInfo.Software
        || atlasImage.status === Image.Error
        || eyeShader.status === ShaderEffect.Error

    // Reference-counted CursorTracker subscription (0% CPU when not active)
    property bool _tracking: false
    function _syncTracking() {
        if (root.isLive && !_tracking) {
            CursorTracker.acquire();
            _tracking = true;
        } else if (!root.isLive && _tracking) {
            CursorTracker.release();
            _tracking = false;
        }
    }
    onIsLiveChanged: _syncTracking()
    Component.onCompleted: _syncTracking()
    Component.onDestruction: {
        if (_tracking) {
            CursorTracker.release();
            _tracking = false;
        }
    }

    // Physics state updated in FrameAnimation
    property real elapsed: 0.0
    property real yaw: 0.0
    property real pitch: 0.0
    property real yawVel: 0.0
    property real pitchVel: 0.0
    property real sacYaw: 0.0
    property real sacPitch: 0.0
    property real nextSaccadeMs: 1800
    property real pupil: 0.24
    property real pupilVel: 0.0

    // Blink state machine (0 = open, 1 = closed)
    property real blink: 0.0
    property string blinkPhase: "idle"
    property real blinkT: 0.0
    property bool blinkDouble: false
    property real nextBlinkMs: 2800

    // Pointer kinematics relative to this monitor
    property real ptrNx: 0.0
    property real ptrNy: 0.0
    property real ptrDist: 1.0
    property real ptrSpeed: 0.0
    property real lastCursorX: -99999
    property real lastCursorY: -99999
    property real lastMoveMs: 0
    property bool ptrInside: false
    property real clockMs: 0

    function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }

    function triggerBlink(allowDouble) {
        if (blinkPhase !== "idle") return;
        blinkPhase = "closing";
        blinkT = 0;
        blinkDouble = allowDouble && Math.random() < 0.16;
    }

    Connections {
        target: AnserinWallpapers
        function onBlinkNonceChanged() {
            if (root.isLive) root.triggerBlink(false);
        }
    }

    // Track global cursor updates from CursorTracker
    Connections {
        target: CursorTracker
        enabled: root.isLive
        function onCursorXChanged() { root._updatePointer(); }
        function onCursorYChanged() { root._updatePointer(); }
    }

    function _updatePointer() {
        if (!CursorTracker.hasPosition) return;
        const cx = CursorTracker.cursorX;
        const cy = CursorTracker.cursorY;
        const sx = screen ? screen.x : 0;
        const sy = screen ? screen.y : 0;
        const sw = screen && screen.width > 0 ? screen.width : Math.max(1, root.width);
        const sh = screen && screen.height > 0 ? screen.height : Math.max(1, root.height);

        const lx = cx - sx;
        const ly = cy - sy;
        const dx = (lx - sw * 0.5) / (sw * 0.5);
        const dy = (ly - sh * 0.5) / (sh * 0.5);

        const moved = Math.hypot(cx - lastCursorX, cy - lastCursorY);
        if (moved > 0.5) {
            const delta = Math.hypot(dx - ptrNx, dy - ptrNy);
            ptrSpeed = Math.min(1.0, ptrSpeed * 0.7 + delta * 5.0);
            lastMoveMs = clockMs;
            lastCursorX = cx;
            lastCursorY = cy;
        }
        ptrNx = clamp(dx, -1.25, 1.25);
        ptrNy = clamp(dy, -1.25, 1.25);
        ptrDist = Math.hypot(dx, dy);
        ptrInside = lx >= -sw * 0.25 && lx <= sw * 1.25 && ly >= -sh * 0.25 && ly <= sh * 1.25;
    }

    FrameAnimation {
        running: root.isLive
        onTriggered: {
            const dt = Math.min(0.05, Math.max(0.001, frameTime));
            root.elapsed += dt;
            root.clockMs += dt * 1000.0;
            const now = root.clockMs;
            const cfg = root.cfg;

            const idleSec = (now - root.lastMoveMs) * 0.001;
            root.ptrSpeed *= Math.exp(-dt * 4.5);

            // Micro-saccades
            if (cfg.saccades !== false) {
                if (now >= root.nextSaccadeMs) {
                    const mag = idleSec > 1.2 ? 0.14 : 0.032;
                    root.sacYaw = (Math.random() - 0.5) * 2.0 * mag;
                    root.sacPitch = (Math.random() - 0.5) * 2.0 * mag * 0.7;
                    root.nextSaccadeMs = now + (idleSec > 1.2 ? (1200 + Math.random() * 2400) : (900 + Math.random() * 1900));
                }
            } else {
                root.sacYaw = 0;
                root.sacPitch = 0;
            }

            // Critically-damped 3D gaze spring
            const gazeSens = Number(cfg.gazeSens) || 1.0;
            const maxYaw = 0.56 * gazeSens;
            const maxPitch = 0.42 * gazeSens;
            const baseNx = root.ptrInside ? root.ptrNx : Math.sin(now * 0.00045) * 0.25;
            const baseNy = root.ptrInside ? root.ptrNy : Math.cos(now * 0.00033) * 0.14;
            const targetYaw = root.clamp(baseNx * maxYaw + root.sacYaw, -0.72, 0.72);
            const targetPitch = root.clamp(baseNy * maxPitch + root.sacPitch, -0.54, 0.54);

            root.yawVel += ((targetYaw - root.yaw) * 62.0 - root.yawVel * 13.5) * dt;
            root.pitchVel += ((targetPitch - root.pitch) * 62.0 - root.pitchVel * 13.5) * dt;
            root.yaw += root.yawVel * dt;
            root.pitch += root.pitchVel * dt;

            // Pupil reactivity
            const pupilBase = Number(cfg.pupilBase) || 0.24;
            let targetPupil = pupilBase;
            if (cfg.pupilReact !== false) {
                const breath = Math.sin(now * 0.0016) * 0.014 + Math.sin(now * 0.00073) * 0.009;
                const prox = root.ptrInside ? (1.0 - root.clamp(root.ptrDist, 0, 1)) * 0.048 : 0;
                targetPupil = root.clamp(pupilBase + breath + prox + root.ptrSpeed * 0.032, 0.12, 0.40);
            }
            root.pupilVel += ((targetPupil - root.pupil) * 24.0 - root.pupilVel * 8.5) * dt;
            root.pupil += root.pupilVel * dt;

            // Blink state machine
            if (cfg.autoBlink !== false && root.blinkPhase === "idle" && now >= root.nextBlinkMs) {
                root.triggerBlink(true);
            }
            if (root.blinkPhase === "closing") {
                root.blinkT += dt / 0.085;
                if (root.blinkT >= 1.0) {
                    root.blink = 1.0;
                    root.blinkPhase = "hold";
                    root.blinkT = 0;
                } else {
                    root.blink = root.blinkT * root.blinkT;
                }
            } else if (root.blinkPhase === "hold") {
                root.blinkT += dt / 0.045;
                root.blink = 1.0;
                if (root.blinkT >= 1.0) {
                    root.blinkPhase = "opening";
                    root.blinkT = 0;
                }
            } else if (root.blinkPhase === "opening") {
                root.blinkT += dt / 0.165;
                if (root.blinkT >= 1.0) {
                    root.blink = 0.0;
                    root.blinkPhase = "idle";
                    root.blinkT = 0;
                    if (root.blinkDouble) {
                        root.blinkDouble = false;
                        root.nextBlinkMs = now + 150;
                    } else {
                        root.nextBlinkMs = now + 2600 + Math.random() * 4200;
                    }
                } else {
                    const inv = 1.0 - root.blinkT;
                    root.blink = inv * inv * inv;
                }
            }
        }
    }

    // Static 17-character monochrome ASCII glyph atlas (0 Canvas/FBO overhead, instant GPU texture)
    Image {
        id: atlasImage
        source: "file://" + Caching.anserinDir + "/assets/wallpapers/anserin/ascii-ramp-atlas.png"
        visible: false
        smooth: true
        mipmap: false
        cache: true
        onStatusChanged: if (status === Image.Error) console.warn("AsciiEyeWallpaper: atlasImage failed:", source)
    }

    // Full-screen GPU fragment shader rendering the 3D ASCII eye at native resolution
    ShaderEffect {
        id: eyeShader
        anchors.fill: parent
        readonly property real cellH: Math.max(8, Number(root.cfg.cellSize) || 11)
        readonly property real cellW: Math.max(5, Math.round(cellH * 0.58))

        property variant uAtlas: atlasImage
        property vector4d uSizeCell: Qt.vector4d(Math.max(1, width), Math.max(1, height), cellW, cellH)
        property vector4d uGaze: Qt.vector4d(root.yaw, root.pitch, root.blink, root.pupil)
        property vector4d uParams: Qt.vector4d(root.elapsed, Number(root.cfg.scale) || 1.0, isNaN(Number(root.cfg.glow)) ? 0.65 : Number(root.cfg.glow), 17.0)

        property vector4d uScleraHi: root.palette.scleraHi
        property vector4d uScleraMid: root.palette.scleraMid
        property vector4d uScleraLo: root.palette.scleraLo
        property vector4d uScleraRim: root.palette.scleraRim
        property vector4d uIrisInner: root.palette.irisInner
        property vector4d uIrisMid: root.palette.irisMid
        property vector4d uIrisOuter: root.palette.irisOuter
        property vector4d uLimbal: root.palette.limbal
        property vector4d uSpecTint: root.palette.specTint
        property vector4d uGlowRgb: root.palette.glowRgb

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_eye.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiEyeWallpaper: eyeShader failed:", log)
    }
}
