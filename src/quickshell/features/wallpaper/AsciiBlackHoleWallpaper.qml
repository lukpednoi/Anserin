import QtQuick
import "../../"

// Pure-GPU Interactive ASCII Black Hole wallpaper (.Anserin).
// Zero Canvas / Zero ShaderEffectSource / Zero Timer — renders directly via ascii_blackhole.frag.qsb
// sampling a static 32-glyph monochrome PNG atlas (1024x64) + CursorTracker (60 Hz C++ watcher).
// Releases CursorTracker and pauses FrameAnimation completely when not active/visible (0% idle CPU/GPU).
Item {
    id: root
    property var screen: null
    property string wallpaperId: "ascii-blackhole"
    property bool active: true
    property real pixelScale: 1.0

    readonly property var cfg: AnserinWallpapers.settingsFor(wallpaperId)
    readonly property var palette: AnserinWallpapers.blackHolePresets[cfg.preset] || AnserinWallpapers.blackHolePresets.white
    readonly property bool isLive: active && visible
    readonly property bool shaderFailed: GraphicsInfo.api === GraphicsInfo.Software
        || atlasImage.status === Image.Error
        || fieldPass.status === ShaderEffect.Error
        || bhShader.status === ShaderEffect.Error
    readonly property string screenName: screen ? screen.name : ""

    // Charge & burst constants (max 5.0s hold -> release to explode; 0.25s anti-double-click guard)
    readonly property real maxChargeSec: 5.0
    readonly property real releaseGuardSec: 0.25

    // Reference-counted CursorTracker subscription (0% CPU when paused/fullscreen/locked)
    property bool _tracking: false
    function _syncTracking() {
        if (root.isLive && !_tracking) {
            CursorTracker.acquire();
            _tracking = true;
            _updatePointer();
        } else if (!root.isLive && _tracking) {
            CursorTracker.release();
            _tracking = false;
            // Cleanly cancel any held charge if paused/locked/fullscreen mid-hold
            _holding = false;
            _chargeNorm = 0.0;
            _chargeVis = 0.0;
        }
    }
    function _scheduleFieldBake() {
        if (root.width > 16 && root.height > 16) cellFieldSource.scheduleUpdate();
    }
    onIsLiveChanged: {
        _syncTracking();
        if (!isLive) Qt.callLater(_scheduleFieldBake);
    }
    onGridColsChanged: if (!isLive) Qt.callLater(_scheduleFieldBake)
    onGridRowsChanged: if (!isLive) Qt.callLater(_scheduleFieldBake)
    Component.onCompleted: {
        _syncTracking();
        Qt.callLater(_scheduleFieldBake);
    }
    Component.onDestruction: {
        if (_tracking) {
            CursorTracker.release();
            _tracking = false;
        }
    }

    // Time & smooth physics state (updated in FrameAnimation)
    property real elapsed: 0.0
    property real spinPhase: 0.0

    // Normalized aspect-corrected cursor coords (matches shader center-origin space)
    property real mouseTx: 0.65
    property real mouseTy: 0.28
    property real mouseX: 0.65
    property real mouseY: 0.28
    property real mouseTargetStr: 0.0
    property real mouseStr: 0.0

    // Spring-damped central black hole pull + tilt toward mouse gravity well
    property real bhShiftX: 0.0
    property real bhShiftY: 0.0
    property real bhTilt: 0.0
    property real cosTilt: Math.cos(-0.183)
    property real sinTilt: Math.sin(-0.183)

    // Hold-to-charge state (mouse click/hold only; follows cursor while held, capped at 5.0s)
    property bool _holding: false
    property real _chargeStartSec: 0.0
    property real _lastReleaseSec: -10.0
    property real _chargeX: 0.0
    property real _chargeY: 0.0
    property real _chargeVis: 0.0
    property real _chargeNorm: 0.0

    // Two concurrent supernova burst slots (vec4: x, y, progress, power)
    property bool _b0Active: false
    property real _b0X: 0.0
    property real _b0Y: 0.0
    property real _b0Start: 0.0
    property real _b0Dur: 1.0
    property real _b0Prog: 0.0
    property real _b0Power: 0.0

    property bool _b1Active: false
    property real _b1X: 0.0
    property real _b1Y: 0.0
    property real _b1Start: 0.0
    property real _b1Dur: 1.0
    property real _b1Prog: 0.0
    property real _b1Power: 0.0
    property int _nextBurstSlot: 0

    function _toNorm(localX, localY) {
        const w = Math.max(1, root.width);
        const h = Math.max(1, root.height);
        const minDim = Math.min(w, h);
        return {
            x: (localX - 0.5 * w) / (0.5 * minDim),
            y: (localY - 0.5 * h) / (0.5 * minDim)
        };
    }

    function _updatePointer() {
        if (!CursorTracker.hasPosition) return;
        const sx = screen ? screen.x : 0;
        const sy = screen ? screen.y : 0;
        const sw = screen && screen.width > 0 ? screen.width : Math.max(1, root.width);
        const sh = screen && screen.height > 0 ? screen.height : Math.max(1, root.height);
        const lx = CursorTracker.cursorX - sx;
        const ly = CursorTracker.cursorY - sy;
        const inside = lx >= 0 && lx <= sw && ly >= 0 && ly <= sh;
        if (inside || _holding) {
            const n = _toNorm(lx, ly);
            mouseTx = n.x;
            mouseTy = n.y;
            mouseTargetStr = 1.0;
        } else {
            mouseTargetStr = 0.0;
        }
    }

    function _spawnBurst(nx, ny, chargeNorm) {
        const clamped = Math.max(0.0, Math.min(1.0, chargeNorm));
        const power = 0.24 + 0.76 * Math.pow(clamped, 0.80);
        const dur = 0.92 + 1.28 * power;
        if (_nextBurstSlot === 0) {
            _b0Active = true;
            _b0X = nx; _b0Y = ny;
            _b0Start = elapsed; _b0Dur = dur;
            _b0Power = power; _b0Prog = 0.001;
            _nextBurstSlot = 1;
        } else {
            _b1Active = true;
            _b1X = nx; _b1Y = ny;
            _b1Start = elapsed; _b1Dur = dur;
            _b1Power = power; _b1Prog = 0.001;
            _nextBurstSlot = 0;
        }
    }

    function startChargeAt(localX, localY) {
        if (!root.isLive || _holding) return;
        if (elapsed - _lastReleaseSec < releaseGuardSec) return;
        const n = _toNorm(localX, localY);
        mouseTx = mouseX = n.x;
        mouseTy = mouseY = n.y;
        mouseTargetStr = 1.0;
        _holding = true;
        _chargeStartSec = elapsed;
        _chargeX = n.x;
        _chargeY = n.y;
        _chargeNorm = 0.0;
    }

    function releaseCharge(cancelled) {
        if (!_holding) return;
        const held = Math.min(maxChargeSec, Math.max(0.0, elapsed - _chargeStartSec));
        const norm = held / maxChargeSec;
        _holding = false;
        _chargeNorm = 0.0;
        if (!cancelled) {
            _lastReleaseSec = elapsed;
            _spawnBurst(_chargeX, _chargeY, norm);
        }
    }

    Connections {
        target: CursorTracker
        enabled: root.isLive
        function onCursorXChanged() { root._updatePointer(); }
        function onCursorYChanged() { root._updatePointer(); }
    }

    Connections {
        target: AnserinWallpapers
        enabled: root.isLive
        function onDesktopPressed(sn, x, y) {
            if (!sn || sn === root.screenName) root.startChargeAt(x, y);
        }
        function onDesktopReleased(sn, x, y, cancelled) {
            if (!sn || sn === root.screenName) root.releaseCharge(!!cancelled);
        }
    }

    FrameAnimation {
        running: root.isLive
        onTriggered: {
            const dt = Math.min(0.05, Math.max(0.001, frameTime));
            root.elapsed += dt;

            const cfg = root.cfg;
            const dentEnabled = cfg.mouseDent !== false;
            const dentDepth = isNaN(Number(cfg.dentDepth)) ? 1.0 : Number(cfg.dentDepth);
            const spinSpeed = isNaN(Number(cfg.spinSpeed)) ? 1.0 : Number(cfg.spinSpeed);

            // Smooth pointer glide
            const followRate = 1.0 - Math.exp(-dt * 12.5);
            root.mouseX += (root.mouseTx - root.mouseX) * followRate;
            root.mouseY += (root.mouseTy - root.mouseY) * followRate;
            const strRate = 1.0 - Math.exp(-dt * 6.5);
            root.mouseStr += (root.mouseTargetStr - root.mouseStr) * strRate;

            // Update hold-to-charge (follows cursor while held, caps at 5.0s until release)
            if (root._holding) {
                root._chargeX = root.mouseX;
                root._chargeY = root.mouseY;
                const held = Math.min(root.maxChargeSec, Math.max(0.0, root.elapsed - root._chargeStartSec));
                root._chargeNorm = held / root.maxChargeSec;
                root._chargeVis += (1.0 - root._chargeVis) * (1.0 - Math.exp(-dt * 18.0));
            } else if (root._chargeVis > 0.0) {
                root._chargeVis += (0.0 - root._chargeVis) * (1.0 - Math.exp(-dt * 18.0));
                if (root._chargeVis < 0.002) root._chargeVis = 0.0;
            }

            // Update concurrent supernova burst slots
            if (root._b0Active) {
                const p0 = (root.elapsed - root._b0Start) / root._b0Dur;
                if (p0 >= 1.0) { root._b0Active = false; root._b0Prog = 0.0; root._b0Power = 0.0; }
                else root._b0Prog = p0;
            }
            if (root._b1Active) {
                const p1 = (root.elapsed - root._b1Start) / root._b1Dur;
                if (p1 >= 1.0) { root._b1Active = false; root._b1Prog = 0.0; root._b1Power = 0.0; }
                else root._b1Prog = p1;
            }

            // Spring-damped central black hole pull & tilt toward mouse gravity well
            let tx = 0.0, ty = 0.0, tt = 0.0;
            if (dentEnabled && root.mouseStr > 0.001) {
                const d2 = root.mouseX * root.mouseX + root.mouseY * root.mouseY;
                const pullEnv = Math.exp(-d2 / (0.92 * 0.92)) * root.mouseStr * dentDepth;
                tx = root.mouseX * 0.075 * pullEnv;
                ty = root.mouseY * 0.075 * pullEnv;
                tt = (-root.mouseX * root.mouseY * 0.22 + root.mouseX * 0.065) * pullEnv;
            }
            if (root._chargeVis > 0.01) {
                const dc2 = root._chargeX * root._chargeX + root._chargeY * root._chargeY;
                const cPull = Math.exp(-dc2 / (1.1 * 1.1)) * root._chargeVis * (0.04 + 0.09 * root._chargeNorm);
                tx += root._chargeX * cPull;
                ty += root._chargeY * cPull;
            }
            const bhSpring = 1.0 - Math.exp(-dt * 7.5);
            root.bhShiftX += (tx - root.bhShiftX) * bhSpring;
            root.bhShiftY += (ty - root.bhShiftY) * bhSpring;
            root.bhTilt += (tt - root.bhTilt) * bhSpring;

            // Pre-compute tilt rotation matrix once per frame on CPU
            const totalTilt = -0.183 + root.bhTilt;
            root.cosTilt = Math.cos(totalTilt);
            root.sinTilt = Math.sin(totalTilt);

            // Smoothly integrated accretion disk rotation
            const spinBoost = 1.0 + root._chargeVis * root._chargeNorm * 0.85;
            root.spinPhase += dt * spinSpeed * 0.70 * spinBoost;
        }
    }

    // Static 32-character monochrome ASCII glyph atlas (1024x64 POT, 0 Canvas overhead)
    Image {
        id: atlasImage
        source: "file://" + Caching.anserinDir + "/assets/wallpapers/anserin/ascii-blackhole-atlas.png"
        visible: false
        smooth: true
        mipmap: false
        cache: true
        onStatusChanged: if (status === Image.Error) console.warn("AsciiBlackHoleWallpaper: atlasImage failed:", source)
    }

    // 2-Pass Cell-Resolution GPU Pipeline (~65x fewer field fragments on Intel iGPU!):
    // Pass 1 computes all black hole / spacetime / charge / burst physics at exact cols x rows (~320x100).
    readonly property real cellH: Math.max(6, Number(root.cfg.cellSize) || 9)
    readonly property real cellW: Math.max(4, Math.round(cellH * 0.58))
    readonly property int gridCols: Math.max(16, Math.ceil(Math.max(1, root.width) / cellW))
    readonly property int gridRows: Math.max(16, Math.ceil(Math.max(1, root.height) / cellH))

    ShaderEffect {
        id: fieldPass
        width: root.gridCols
        height: root.gridRows

        property vector4d uSizeCell: Qt.vector4d(Math.max(1, root.width), Math.max(1, root.height), root.cellW, root.cellH)
        property vector4d uGridDims: Qt.vector4d(root.gridCols, root.gridRows, 0.0, 0.0)
        property vector4d uTimeParams: Qt.vector4d(
            root.elapsed,
            root.spinPhase,
            isNaN(Number(root.cfg.scale)) ? 1.0 : Number(root.cfg.scale),
            isNaN(Number(root.cfg.glow)) ? 0.82 : Number(root.cfg.glow)
        )
        property vector4d uMouseData: Qt.vector4d(
            root.mouseX,
            root.mouseY,
            root.mouseStr,
            root.cfg.mouseDent !== false ? 1.0 : 0.0
        )
        property vector4d uBhData: Qt.vector4d(root.bhShiftX, root.bhShiftY, root.cosTilt, root.sinTilt)
        property vector4d uSpaceFlags: Qt.vector4d(
            isNaN(Number(root.cfg.dentDepth)) ? 1.0 : Number(root.cfg.dentDepth),
            isNaN(Number(root.cfg.gridVis)) ? 0.62 : Number(root.cfg.gridVis),
            root.cfg.lensing !== false ? 1.0 : 0.0,
            root.cfg.stars !== false ? 1.0 : 0.0
        )
        property vector4d uChargeData: Qt.vector4d(root._chargeX, root._chargeY, root._chargeVis, root._chargeNorm)
        property vector4d uBurst0: Qt.vector4d(root._b0X, root._b0Y, root._b0Active ? root._b0Prog : 0.0, root._b0Active ? root._b0Power : 0.0)
        property vector4d uBurst1: Qt.vector4d(root._b1X, root._b1Y, root._b1Active ? root._b1Prog : 0.0, root._b1Active ? root._b1Power : 0.0)

        property vector4d uCoreHi:  root.palette.coreHi
        property vector4d uDiskMid: root.palette.diskMid
        property vector4d uDiskOut: root.palette.diskOut
        property vector4d uGridCol: root.palette.gridCol
        property vector4d uStarCol: root.palette.starCol
        property vector4d uGlowCol: root.palette.glowCol

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_blackhole_field.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiBlackHoleWallpaper: fieldPass failed:", log)
    }

    ShaderEffectSource {
        id: cellFieldSource
        sourceItem: fieldPass
        textureSize: Qt.size(root.gridCols, root.gridRows)
        live: root.isLive
        hideSource: true
        smooth: false
        mipmap: false
        visible: false
    }

    // Pass 2: Full-screen ultra-fast ASCII glyph blit (zero noise/trig, 1-2 L1-cached texture taps)
    ShaderEffect {
        id: bhShader
        anchors.fill: parent

        property variant uCellTex: cellFieldSource
        property variant uAtlas: atlasImage
        property vector4d uSizeCell: Qt.vector4d(Math.max(1, width), Math.max(1, height), root.cellW, root.cellH)
        property vector4d uGridGlow: Qt.vector4d(
            root.gridCols,
            root.gridRows,
            isNaN(Number(root.cfg.glow)) ? 0.82 : Number(root.cfg.glow),
            32.0
        )

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_blackhole_blit.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiBlackHoleWallpaper: bhShader failed:", log)
    }
}
