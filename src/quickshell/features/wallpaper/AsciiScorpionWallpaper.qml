import QtQuick
import "../../"
import "."
import "ScorpionSim.js" as Sim

// Pure-GPU 60 FPS 3D ASCII Scorpion interactive wallpaper (.Anserin).
// ZERO Canvas, ZERO ShaderEffectSource, ZERO fillText, ZERO uDataTex fetches:
//   z=0  ascii_scorpion_bg.frag.qsb   : navy radial backdrop + 5 scrolling code columns + uFootBBox-gated footstep depression
//   z=1  ascii_crack_gpu.frag.qsb     : 4 pooled O(1) Neon pure-ASCII shattered-glass cracks (0 ms CPU on click!)
//   z=2  ascii_scorpion_body.frag.qsb : small ~420*sc box following scorpion (body + symmetric claws + 8 IK legs)
//   z=3  ascii_scorpion_tail.frag.qsb : tight dynamic tail box (resting C-curve OR unlimited-stretch whipping spear)
// Pauses FrameAnimation and releases CursorTracker completely (0% CPU) when inactive/hidden.
Item {
    id: root
    property var screen: null
    property string wallpaperId: "ascii-scorpion"
    property bool active: true
    property real pixelScale: 1.0

    readonly property var cfg: AnserinWallpapers.settingsFor(wallpaperId)
    readonly property var presetMeta: AnserinWallpapers.scorpionPresets[cfg.preset] || AnserinWallpapers.scorpionPresets.blue
    readonly property bool isLive: active && visible
    readonly property bool shaderFailed: GraphicsInfo.api === GraphicsInfo.Software
        || atlasImage.status === Image.Error
        || codeTileImage.status === Image.Error
        || crackAtlasImage.status === Image.Error
        || bgShader.status === ShaderEffect.Error
        || bodyShader.status === ShaderEffect.Error
        || tailShader.status === ShaderEffect.Error
    readonly property real baseScale: Sim.getBaseScale(Math.max(1, width), Math.max(1, height))
    readonly property real scorpScale: Sim.getScale(Math.max(1, width), Math.max(1, height), Number(cfg.scale) || 1.0)
    readonly property real cellH: Math.max(6, Number(cfg.cellSize) || 7)
    readonly property real cellW: Math.max(4, Math.round(cellH * 0.64))
    readonly property real glowVal: isNaN(Number(cfg.glow)) ? 0.90 : Number(cfg.glow)
    readonly property real codeBrightVal: isNaN(Number(cfg.codeBright)) ? 0.75 : Number(cfg.codeBright)

    // Lightweight pure-JS simulation state + flat shader uniform state
    property var sim: null
    property real elapsed: 0
    property real scorpX: 960
    property real scorpY: 540
    property real scorpAngle: 2.65
    property real clawOpenAmt: 0.28
    property real spineBend: 0.0
    property real tailCurl: 1.0
    property real isStriking: 0.0
    property real stretchThin: 1.0
    property real currentHue: 234
    property real currentSat: 96
    property int crackEpoch: 0
    property int crackTick: 0

    // Direct register uniforms (0 Canvas, 0 ShaderEffectSource!)
    property vector4d footBBox: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot0: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot1: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot2: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot3: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot4: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot5: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot6: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot7: Qt.vector4d(0, 0, 0, 0)

    property vector4d uLeg0: Qt.vector4d(0, 0, 0, 0)
    property vector4d uLeg1: Qt.vector4d(0, 0, 0, 0)
    property vector4d uLeg2: Qt.vector4d(0, 0, 0, 0)
    property vector4d uLeg3: Qt.vector4d(0, 0, 0, 0)
    property vector4d uLeg4: Qt.vector4d(0, 0, 0, 0)
    property vector4d uLeg5: Qt.vector4d(0, 0, 0, 0)
    property vector4d uLeg6: Qt.vector4d(0, 0, 0, 0)
    property vector4d uLeg7: Qt.vector4d(0, 0, 0, 0)

    property vector4d tailBox: Qt.vector4d(0, 0, 64, 64)
    property vector4d uP01: Qt.vector4d(0, 0, 0, 0)
    property vector4d uP23: Qt.vector4d(0, 0, 0, 0)
    property vector4d uP45: Qt.vector4d(0, 0, 0, 0)
    property vector4d uP67: Qt.vector4d(0, 0, 0, 0)

    // Reference-counted CursorTracker subscription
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

    function _syncUniforms() {
        if (!sim || !sim.initialized) return;
        elapsed = sim.clock;
        scorpX = sim.x;
        scorpY = sim.y;
        scorpAngle = sim.angle;
        clawOpenAmt = sim.clawOpenAmt;
        spineBend = sim.spineBend;
        tailCurl = sim.tailCurl;
        isStriking = sim.isStriking ? 1.0 : 0.0;
        stretchThin = sim.stretchThin;
        currentHue = sim.hue;
        currentSat = sim.sat;

        const fb = sim.footBBox;
        footBBox = Qt.vector4d(fb[0], fb[1], fb[2], fb[3]);

        const L = sim.legs;
        uFoot0 = Qt.vector4d(L[0].fx, L[0].fy, L[0].press, L[0].impactPulse);
        uFoot1 = Qt.vector4d(L[1].fx, L[1].fy, L[1].press, L[1].impactPulse);
        uFoot2 = Qt.vector4d(L[2].fx, L[2].fy, L[2].press, L[2].impactPulse);
        uFoot3 = Qt.vector4d(L[3].fx, L[3].fy, L[3].press, L[3].impactPulse);
        uFoot4 = Qt.vector4d(L[4].fx, L[4].fy, L[4].press, L[4].impactPulse);
        uFoot5 = Qt.vector4d(L[5].fx, L[5].fy, L[5].press, L[5].impactPulse);
        uFoot6 = Qt.vector4d(L[6].fx, L[6].fy, L[6].press, L[6].impactPulse);
        uFoot7 = Qt.vector4d(L[7].fx, L[7].fy, L[7].press, L[7].impactPulse);

        uLeg0 = Qt.vector4d(L[0].rfx, L[0].rfy, L[0].kx, L[0].ky);
        uLeg1 = Qt.vector4d(L[1].rfx, L[1].rfy, L[1].kx, L[1].ky);
        uLeg2 = Qt.vector4d(L[2].rfx, L[2].rfy, L[2].kx, L[2].ky);
        uLeg3 = Qt.vector4d(L[3].rfx, L[3].rfy, L[3].kx, L[3].ky);
        uLeg4 = Qt.vector4d(L[4].rfx, L[4].rfy, L[4].kx, L[4].ky);
        uLeg5 = Qt.vector4d(L[5].rfx, L[5].rfy, L[5].kx, L[5].ky);
        uLeg6 = Qt.vector4d(L[6].rfx, L[6].rfy, L[6].kx, L[6].ky);
        uLeg7 = Qt.vector4d(L[7].rfx, L[7].rfy, L[7].kx, L[7].ky);

        const tb = sim.tailBBox;
        tailBox = Qt.vector4d(tb[0], tb[1], tb[2], tb[3]);
        const T = sim.renderTail;
        uP01 = Qt.vector4d(T[0].x, T[0].y, T[1].x, T[1].y);
        uP23 = Qt.vector4d(T[2].x, T[2].y, T[3].x, T[3].y);
        uP45 = Qt.vector4d(T[4].x, T[4].y, T[5].x, T[5].y);
        uP67 = Qt.vector4d(T[6].x, T[6].y, T[7].x, T[7].y);
    }

    function _ensureInit() {
        if (!sim) sim = Sim.createSim();
        if (width > 32 && height > 32 && (!sim.initialized || Math.abs(sim.w - width) > 2 || Math.abs(sim.h - height) > 2)) {
            const wasInit = sim.initialized;
            sim.w = width;
            sim.h = height;
            if (!wasInit) {
                Sim.initSim(sim, width, height, Number(cfg.scale) || 1.0);
                sim.hue = presetMeta.hue;
                sim.sat = presetMeta.sat;
                _syncUniforms();
            }
        }
    }

    onIsLiveChanged: _syncTracking()
    onWidthChanged: _ensureInit()
    onHeightChanged: _ensureInit()
    Component.onCompleted: {
        _ensureInit();
        _syncTracking();
    }
    Component.onDestruction: {
        if (_tracking) {
            CursorTracker.release();
            _tracking = false;
        }
    }

    Connections {
        target: CursorTracker
        enabled: root.isLive
        function onCursorXChanged() { root._updatePointer(); }
        function onCursorYChanged() { root._updatePointer(); }
    }

    function _updatePointer() {
        if (!sim || !CursorTracker.hasPosition) return;
        const sx = screen ? screen.x : 0;
        const sy = screen ? screen.y : 0;
        const sw = screen && screen.width > 0 ? screen.width : Math.max(1, root.width);
        const sh = screen && screen.height > 0 ? screen.height : Math.max(1, root.height);
        const lx = CursorTracker.cursorX - sx;
        const ly = CursorTracker.cursorY - sy;
        if (lx >= -sw * 0.25 && lx <= sw * 1.25 && ly >= -sh * 0.25 && ly <= sh * 1.25) {
            sim.pointer.x = lx;
            sim.pointer.y = ly;
            sim.pointer.inside = true;
            sim.pointer.movedAt = sim.clock;
        } else {
            sim.pointer.inside = false;
        }
    }

    Connections {
        target: AnserinWallpapers
        enabled: root.isLive
        function onDesktopClicked(screenName, clickX, clickY) {
            if (!root.sim) return;
            if (screenName && root.screen && root.screen.name && screenName !== root.screen.name) return;
            Sim.triggerStrike(root.sim, clickX, clickY);
        }
        function onClearCracksNonceChanged() {
            if (!root.sim) return;
            Sim.dissolveAll(root.sim);
            root.crackEpoch++;
        }
    }

    FrameAnimation {
        running: root.isLive
        onTriggered: {
            root._ensureInit();
            if (!root.sim || !root.sim.initialized) return;
            const dt = Math.min(0.05, Math.max(0.001, frameTime));
            const crackChanged = Sim.updateSim(root.sim, dt, root.cfg, root.presetMeta.hue, root.presetMeta.sat);
            root._syncUniforms();
            if (crackChanged) root.crackEpoch++;
            if (root.sim.cracks.length > 0) root.crackTick++;
        }
    }

    // 3 static monochrome PNG textures (loaded once, 0 runtime Canvas/FBO allocations!)
    Image {
        id: atlasImage
        source: "file://" + Caching.anserinDir + "/assets/wallpapers/anserin/ascii-ramp-atlas.png"
        visible: false; smooth: true; mipmap: false; cache: true
        onStatusChanged: if (status === Image.Error) console.warn("AsciiScorpionWallpaper: atlasImage failed:", source)
    }
    Image {
        id: codeTileImage
        source: "file://" + Caching.anserinDir + "/assets/wallpapers/anserin/ascii-code-tile.png"
        visible: false; smooth: true; cache: true
        onStatusChanged: if (status === Image.Error) console.warn("AsciiScorpionWallpaper: codeTileImage failed:", source)
    }
    Image {
        id: crackAtlasImage
        source: "file://" + Caching.anserinDir + "/assets/wallpapers/anserin/ascii-crack-atlas.png"
        visible: false; smooth: true; mipmap: false; cache: true
        onStatusChanged: if (status === Image.Error) console.warn("AsciiScorpionWallpaper: crackAtlasImage failed:", source)
    }

    readonly property var neonRgbArr: Sim.hslToRgb(root.currentHue, root.currentSat, 58)
    readonly property var darkRgbArr: Sim.hslToRgb(root.currentHue, root.currentSat, 30)
    readonly property vector4d uNeonVec: Qt.vector4d(neonRgbArr[0] / 255.0, neonRgbArr[1] / 255.0, neonRgbArr[2] / 255.0, 1.0)
    readonly property vector4d uDarkVec: Qt.vector4d(darkRgbArr[0] / 255.0, darkRgbArr[1] / 255.0, darkRgbArr[2] / 255.0, 1.0)
    readonly property real shimmerStep: Math.floor(root.elapsed * 8.0) % 4

    // Tight ~420*sc bounding box for body + claws + 8 legs (ONLY ~8% of 1920x1080!)
    readonly property real bodyHalf: Math.ceil(215.0 * root.scorpScale)
    readonly property real bodyX0: Math.max(0, Math.floor(root.scorpX - bodyHalf))
    readonly property real bodyY0: Math.max(0, Math.floor(root.scorpY - bodyHalf))
    readonly property real bodyW: Math.max(16, Math.min(root.width, Math.ceil(root.scorpX + bodyHalf)) - bodyX0)
    readonly property real bodyH: Math.max(16, Math.min(root.height, Math.ceil(root.scorpY + bodyHalf)) - bodyY0)

    // z=0: Deep navy backdrop + 5 scrolling code columns + uFootBBox-gated sub-pixel footstep depression
    ShaderEffect {
        id: bgShader
        anchors.fill: parent
        z: 0

        property variant uCodeTex: codeTileImage
        property vector4d uSize: Qt.vector4d(Math.max(1, width), Math.max(1, height), root.scorpScale, root.elapsed)
        property vector4d uParams: Qt.vector4d(root.glowVal, root.codeBrightVal, root.cfg.codeBg !== false ? 1.0 : 0.0, root.cfg.codeScroll !== false ? 1.0 : 0.0)
        property vector4d uScorpPos: Qt.vector4d(root.scorpX, root.scorpY, root.cfg.codeSpotlight !== false ? 1.0 : 0.0, 0.0)
        property vector4d uFootBBox: root.footBBox
        property vector4d uNeonRgb: root.uNeonVec
        property vector4d uDarkRgb: root.uDarkVec

        property vector4d uFoot0: root.uFoot0
        property vector4d uFoot1: root.uFoot1
        property vector4d uFoot2: root.uFoot2
        property vector4d uFoot3: root.uFoot3
        property vector4d uFoot4: root.uFoot4
        property vector4d uFoot5: root.uFoot5
        property vector4d uFoot6: root.uFoot6
        property vector4d uFoot7: root.uFoot7

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_scorpion_bg.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiScorpionWallpaper: bgShader failed:", log)
    }

    // z=1: Pure-GPU O(1) Neon ASCII shattered-glass cracks (0 ms CPU on click!)
    AsciiScorpionCrackLayer {
        id: crackLayer
        z: 1
        cracks: root.sim ? root.sim.cracks : []
        crackEpoch: root.crackEpoch
        frameTick: root.crackTick
        crackAtlas: crackAtlasImage
        cellW: root.cellW
        cellH: root.cellH
        baseScale: root.baseScale
        glowAmt: root.glowVal
        neonRgb: root.uNeonVec
        darkRgb: root.uDarkVec
    }

    // z=2: Small tight GPU shader for scorpion carapace + symmetric claws + 8 armored legs
    ShaderEffect {
        id: bodyShader
        z: 2
        x: root.bodyX0
        y: root.bodyY0
        width: root.bodyW
        height: root.bodyH

        property variant uAtlas: atlasImage
        property vector4d uBox: Qt.vector4d(x, y, width, height)
        property vector4d uPose: Qt.vector4d(root.scorpX, root.scorpY, root.scorpAngle, root.scorpScale)
        property vector4d uGrid: Qt.vector4d(root.cellW, root.cellH, 17.0, root.shimmerStep)
        property vector4d uAnim: Qt.vector4d(root.clawOpenAmt, root.spineBend, 0.0, 0.0)
        property vector4d uNeonRgb: root.uNeonVec
        property vector4d uDarkRgb: root.uDarkVec

        property vector4d uLeg0: root.uLeg0
        property vector4d uLeg1: root.uLeg1
        property vector4d uLeg2: root.uLeg2
        property vector4d uLeg3: root.uLeg3
        property vector4d uLeg4: root.uLeg4
        property vector4d uLeg5: root.uLeg5
        property vector4d uLeg6: root.uLeg6
        property vector4d uLeg7: root.uLeg7

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_scorpion_body.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiScorpionWallpaper: bodyShader failed:", log)
    }

    // z=3: Tight dynamic GPU shader for curved resting tail OR unlimited-stretch whipping spear
    ShaderEffect {
        id: tailShader
        z: 3
        x: root.tailBox.x
        y: root.tailBox.y
        width: root.tailBox.z
        height: root.tailBox.w

        property variant uAtlas: atlasImage
        property vector4d uBox: root.tailBox
        property vector4d uGrid: Qt.vector4d(root.cellW, root.cellH, 17.0, root.shimmerStep)
        property vector4d uTailMeta: Qt.vector4d(root.scorpScale, root.isStriking, root.tailCurl, root.stretchThin)
        property vector4d uNeonRgb: root.uNeonVec
        property vector4d uDarkRgb: root.uDarkVec

        property vector4d uP01: root.uP01
        property vector4d uP23: root.uP23
        property vector4d uP45: root.uP45
        property vector4d uP67: root.uP67

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_scorpion_tail.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiScorpionWallpaper: tailShader failed:", log)
    }
}
