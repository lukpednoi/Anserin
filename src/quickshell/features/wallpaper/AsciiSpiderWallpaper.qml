import QtQuick
import "../../"
import "."
import "AsciiSpiderSim.js" as Sim

// Pure-GPU 60 FPS ASCII Spider Kingdom interactive wallpaper (.Anserin).
// Pass 0 (webStaticPass, live: false): bakes full-screen static pure-white 15-ring ASCII orb-web ONCE -> 0% steady-state GPU!
// z=0 (ascii_spider_bg.frag.qsb): navy backdrop + 5 scrolling code columns + 4 scrolling bitten-out voids + uFootBBox footpress + O(1) static web.
// z=1 (AsciiSpiderCocoonLayer): 4 pooled tight-bbox pure-GPU code-capture & 5-second silk cocoons (0% GPU when idle).
// z=2 (3 pooled tight-bbox ascii_spider_body.frag.qsb): ~4% screen-area deep saturated bold 3D ASCII spiders (8 outward IK legs in registers).
// Auto-pauses FrameAnimation and releases CursorTracker completely (0% CPU/GPU) when hidden/fullscreen/locked.
Item {
    id: root
    property var screen: null
    property string wallpaperId: "ascii-spider"
    property bool active: true
    property real pixelScale: 1.0

    readonly property var cfg: AnserinWallpapers.settingsFor(wallpaperId)
    readonly property var presetMeta: AnserinWallpapers.spiderPresets[cfg.preset] || AnserinWallpapers.spiderPresets.crimson
    readonly property bool isLive: active && visible
    readonly property bool shaderFailed: GraphicsInfo.api === GraphicsInfo.Software
        || atlasImage.status === Image.Error
        || codeTileImage.status === Image.Error
        || silkAtlasImage.status === Image.Error
        || webStaticPass.status === ShaderEffect.Error
        || bgShader.status === ShaderEffect.Error
    readonly property real baseScale: Sim.getBaseScale(Math.max(1, width), Math.max(1, height))
    readonly property real spiderScale: Sim.getScale(Math.max(1, width), Math.max(1, height), Number(cfg.scale) || 1.0)
    readonly property real cellH: Math.max(6, Number(cfg.cellSize) || 7)
    readonly property real cellW: Math.max(4, Math.round(cellH * 0.64))
    readonly property int gridCols: Math.max(32, Math.ceil(Math.max(1, width) / cellW))
    readonly property int gridRows: Math.max(24, Math.ceil(Math.max(1, height) / cellH))
    readonly property int webSpokes: Math.max(12, Math.min(20, Math.round(Number(cfg.webSpokes) || 16)))
    readonly property real webOpacity: isNaN(Number(cfg.webOpacity)) ? 0.42 : Number(cfg.webOpacity)
    readonly property real glowVal: isNaN(Number(cfg.glow)) ? 0.55 : Number(cfg.glow)
    readonly property real codeBrightVal: isNaN(Number(cfg.codeBright)) ? 0.72 : Number(cfg.codeBright)

    property var sim: null
    property real elapsed: 0.0
    property real scrollElapsed: 0.0
    property real currentHue: 350
    property real currentSat: 100

    // Hero spider footstep uniforms for bgShader uFootBBox early-out
    property vector4d footBBox: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot0: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot1: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot2: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot3: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot4: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot5: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot6: Qt.vector4d(0, 0, 0, 0)
    property vector4d uFoot7: Qt.vector4d(0, 0, 0, 0)

    // Up to 4 scrolling bitten-out code voids
    property vector4d uHole0: Qt.vector4d(0, 0, 0, 0)
    property vector4d uHole1: Qt.vector4d(0, 0, 0, 0)
    property vector4d uHole2: Qt.vector4d(0, 0, 0, 0)
    property vector4d uHole3: Qt.vector4d(0, 0, 0, 0)
    property vector4d uHoleMeta0: Qt.vector4d(0, 0, 0, 0)
    property vector4d uHoleMeta1: Qt.vector4d(0, 0, 0, 0)
    property vector4d uHoleMeta2: Qt.vector4d(0, 0, 0, 0)
    property vector4d uHoleMeta3: Qt.vector4d(0, 0, 0, 0)

    // Deep saturated bold 4-tier spider palette (Option 1A: ZERO pastel white-washout!)
    readonly property var deepRgbArr: Sim.hslToRgb(root.currentHue, 100, 18)
    readonly property var midRgbArr:  Sim.hslToRgb(root.currentHue, 100, 36)
    readonly property var boldRgbArr: Sim.hslToRgb(root.currentHue, 100, 50)
    readonly property var hotRgbArr:  Sim.hslToRgb(root.currentHue, 100, 62)
    readonly property vector4d uDeepVec: Qt.vector4d(deepRgbArr[0], deepRgbArr[1], deepRgbArr[2], 1.0)
    readonly property vector4d uMidVec:  Qt.vector4d(midRgbArr[0],  midRgbArr[1],  midRgbArr[2],  1.0)
    readonly property vector4d uBoldVec: Qt.vector4d(boldRgbArr[0], boldRgbArr[1], boldRgbArr[2], 1.0)
    readonly property vector4d uHotVec:  Qt.vector4d(hotRgbArr[0],  hotRgbArr[1],  hotRgbArr[2],  1.0)
    readonly property real shimmerStep: Math.floor(root.elapsed * 8.0) % 4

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

    function _bakeStaticWeb() {
        if (width < 32 || height < 32) return;
        webStaticSource.scheduleUpdate();
    }

    function _holeVec(idx) {
        if (!sim || !sim.holes || idx >= sim.holes.length) return Qt.vector4d(0, 0, 0, 0);
        const h = sim.holes[idx];
        const rx = h.rx * (0.45 + 0.55 * h.openT);
        const ry = h.ry * (0.45 + 0.55 * h.openT);
        return Qt.vector4d(h.x, h.y, rx, ry);
    }

    function _holeMetaVec(idx) {
        if (!sim || !sim.holes || idx >= sim.holes.length) return Qt.vector4d(0, 0, 0, 0);
        const h = sim.holes[idx];
        const strength = Math.max(0.0, h.openT * (1.0 - h.healT));
        return Qt.vector4d(strength, h.seed, 0, 0);
    }

    function _syncUniforms() {
        if (!sim || !sim.initialized) return;
        elapsed = sim.clock;
        scrollElapsed = sim.scrollClock;
        currentHue = sim.hue;
        currentSat = sim.sat;

        const fb = sim.footBBox;
        footBBox = Qt.vector4d(fb[0], fb[1], fb[2], fb[3]);

        if (sim.spiders.length > 0) {
            const L = sim.spiders[0].legs;
            uFoot0 = Qt.vector4d(L[0].fx, L[0].fy, L[0].press, L[0].impactPulse);
            uFoot1 = Qt.vector4d(L[1].fx, L[1].fy, L[1].press, L[1].impactPulse);
            uFoot2 = Qt.vector4d(L[2].fx, L[2].fy, L[2].press, L[2].impactPulse);
            uFoot3 = Qt.vector4d(L[3].fx, L[3].fy, L[3].press, L[3].impactPulse);
            uFoot4 = Qt.vector4d(L[4].fx, L[4].fy, L[4].press, L[4].impactPulse);
            uFoot5 = Qt.vector4d(L[5].fx, L[5].fy, L[5].press, L[5].impactPulse);
            uFoot6 = Qt.vector4d(L[6].fx, L[6].fy, L[6].press, L[6].impactPulse);
            uFoot7 = Qt.vector4d(L[7].fx, L[7].fy, L[7].press, L[7].impactPulse);
        }

        uHole0 = _holeVec(0); uHoleMeta0 = _holeMetaVec(0);
        uHole1 = _holeVec(1); uHoleMeta1 = _holeMetaVec(1);
        uHole2 = _holeVec(2); uHoleMeta2 = _holeMetaVec(2);
        uHole3 = _holeVec(3); uHoleMeta3 = _holeMetaVec(3);

        // Imperatively sync 1..3 tight-bbox spider shaders directly (avoids stale JS object-ref bindings!)
        const sw = Math.max(1, root.width);
        const sh = Math.max(1, root.height);
        const spScale = root.spiderScale;
        const glowAmt = root.glowVal;
        const spCount = sim.spiders.length;
        for (let i = 0; i < 3; i++) {
            const slot = spiderRepeater.itemAt(i);
            if (!slot) continue;
            if (i >= spCount) {
                if (slot.visible) slot.visible = false;
                continue;
            }
            const sp = sim.spiders[i];
            const sc = spScale * sp.sizeMul;
            const halfBox = Math.ceil(175.0 * sc);
            const bx0 = Math.max(0, Math.floor(sp.x - halfBox));
            const by0 = Math.max(0, Math.floor(sp.y - halfBox));
            const bx1 = Math.min(sw, Math.ceil(sp.x + halfBox));
            const by1 = Math.min(sh, Math.ceil(sp.y + halfBox));
            const bw = Math.max(16, bx1 - bx0);
            const bh = Math.max(16, by1 - by0);
            const legs = sp.legs;

            slot.visible = true;
            slot.x = bx0;
            slot.y = by0;
            slot.width = bw;
            slot.height = bh;
            slot.uBox = Qt.vector4d(bx0, by0, bw, bh);
            slot.uPose = Qt.vector4d(sp.x, sp.y, sp.angle, sc);
            slot.uAnim = Qt.vector4d(sp.bodyLean, sp.fangTwitch, glowAmt, sim.clock);
            slot.uLeg0 = Qt.vector4d(legs[0].rfx, legs[0].rfy, legs[0].kx, legs[0].ky);
            slot.uLeg1 = Qt.vector4d(legs[1].rfx, legs[1].rfy, legs[1].kx, legs[1].ky);
            slot.uLeg2 = Qt.vector4d(legs[2].rfx, legs[2].rfy, legs[2].kx, legs[2].ky);
            slot.uLeg3 = Qt.vector4d(legs[3].rfx, legs[3].rfy, legs[3].kx, legs[3].ky);
            slot.uLeg4 = Qt.vector4d(legs[4].rfx, legs[4].rfy, legs[4].kx, legs[4].ky);
            slot.uLeg5 = Qt.vector4d(legs[5].rfx, legs[5].rfy, legs[5].kx, legs[5].ky);
            slot.uLeg6 = Qt.vector4d(legs[6].rfx, legs[6].rfy, legs[6].kx, legs[6].ky);
            slot.uLeg7 = Qt.vector4d(legs[7].rfx, legs[7].rfy, legs[7].kx, legs[7].ky);
        }

        // Imperatively sync active cocoon shader slots (0% overhead when idle)
        cocoonLayer.syncSlots(sim.bundles, sim.spiders);
    }

    function _ensureInit() {
        if (!sim) sim = Sim.createSim();
        if (width > 32 && height > 32 && (!sim.initialized || Math.abs(sim.w - width) > 2 || Math.abs(sim.h - height) > 2)) {
            const wasInit = sim.initialized;
            sim.w = width;
            sim.h = height;
            if (!wasInit) {
                Sim.initSim(sim, width, height, cfg);
                sim.hue = presetMeta.hue;
                sim.sat = presetMeta.sat;
                _syncUniforms();
                Qt.callLater(_bakeStaticWeb);
            } else {
                Sim.rebuildWaypoints(sim, cfg.webSpokes);
                Qt.callLater(_bakeStaticWeb);
            }
        }
    }

    onIsLiveChanged: {
        _syncTracking();
        if (isLive) Qt.callLater(_bakeStaticWeb);
    }
    onWidthChanged: _ensureInit()
    onHeightChanged: _ensureInit()
    onWebSpokesChanged: Qt.callLater(_bakeStaticWeb)
    onCellHChanged: Qt.callLater(_bakeStaticWeb)
    onPresetMetaChanged: {
        if (sim && !cfg.colorCycle) {
            sim.hue = presetMeta.hue;
            sim.sat = presetMeta.sat;
            currentHue = presetMeta.hue;
            currentSat = presetMeta.sat;
        }
    }

    Component.onCompleted: {
        _ensureInit();
        _syncTracking();
        Qt.callLater(_bakeStaticWeb);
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
            Sim.spawnCodeCapture(root.sim, clickX, clickY);
            cocoonLayer.syncSlots(root.sim.bundles, root.sim.spiders);
        }
        function onClearCocoonsNonceChanged() {
            if (!root.sim) return;
            Sim.clearAllCocoons(root.sim);
            cocoonLayer.syncSlots(root.sim.bundles, root.sim.spiders);
        }
    }

    FrameAnimation {
        running: root.isLive
        onTriggered: {
            root._ensureInit();
            if (!root.sim || !root.sim.initialized) return;
            const dt = Math.min(0.05, Math.max(0.001, frameTime));
            Sim.updateSim(root.sim, dt, root.cfg, root.presetMeta.hue, root.presetMeta.sat);
            root._syncUniforms();
        }
    }

    // 3 static monochrome PNG textures (loaded once, zero runtime Canvas!)
    Image {
        id: atlasImage
        source: "file://" + Caching.anserinDir + "/assets/wallpapers/anserin/ascii-ramp-atlas.png"
        visible: false; smooth: true; mipmap: false; cache: true
        onStatusChanged: if (status === Image.Error) console.warn("AsciiSpiderWallpaper: atlasImage failed:", source)
    }
    Image {
        id: codeTileImage
        source: "file://" + Caching.anserinDir + "/assets/wallpapers/anserin/ascii-code-tile.png"
        visible: false; smooth: true; cache: true
        onStatusChanged: if (status === Image.Error) console.warn("AsciiSpiderWallpaper: codeTileImage failed:", source)
    }
    Image {
        id: silkAtlasImage
        source: "file://" + Caching.anserinDir + "/assets/wallpapers/anserin/ascii-spider-silk-atlas.png"
        visible: false; smooth: true; mipmap: false; cache: true
        onStatusChanged: if (status === Image.Error) console.warn("AsciiSpiderWallpaper: silkAtlasImage failed:", source)
    }

    // Pass 0: Cached static pure-white full-screen orb-web (live: false -> 0.0% steady-state GPU!)
    ShaderEffect {
        id: webStaticPass
        width: root.gridCols
        height: root.gridRows
        blending: false

        property vector4d uScreen: Qt.vector4d(Math.max(1, root.width), Math.max(1, root.height), root.cellW, root.cellH)
        property vector4d uWeb: Qt.vector4d(root.gridCols, root.gridRows, root.webSpokes, 0.0)

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_spider_web.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiSpiderWallpaper: webStaticPass failed:", log)
    }

    ShaderEffectSource {
        id: webStaticSource
        sourceItem: webStaticPass
        textureSize: Qt.size(root.gridCols, root.gridRows)
        live: false
        hideSource: true
        smooth: false
        mipmap: false
        visible: false
    }

    // z=0: Fullscreen O(1) navy backdrop + scrolling code + 4 bitten-out voids + footpress + static white web
    ShaderEffect {
        id: bgShader
        anchors.fill: parent
        z: 0

        property variant uCodeTex: codeTileImage
        property variant uWebCellTex: webStaticSource
        property variant uSilkAtlas: silkAtlasImage

        property vector4d uSize: Qt.vector4d(Math.max(1, width), Math.max(1, height), root.spiderScale, root.scrollElapsed)
        property vector4d uParams: Qt.vector4d(root.glowVal, root.codeBrightVal, root.cfg.codeBg !== false ? 1.0 : 0.0, root.cfg.codeScroll !== false ? 1.0 : 0.0)
        property vector4d uWebParams: Qt.vector4d(root.cellW, root.cellH, root.webOpacity, root.cfg.codeSpotlight !== false ? 1.0 : 0.0)
        property vector4d uWebGrid: Qt.vector4d(root.gridCols, root.gridRows, 0.0, 0.0)
        property vector4d uFootBBox: root.footBBox
        property vector4d uBoldRgb: root.uBoldVec

        property vector4d uHole0: root.uHole0
        property vector4d uHole1: root.uHole1
        property vector4d uHole2: root.uHole2
        property vector4d uHole3: root.uHole3
        property vector4d uHoleMeta0: root.uHoleMeta0
        property vector4d uHoleMeta1: root.uHoleMeta1
        property vector4d uHoleMeta2: root.uHoleMeta2
        property vector4d uHoleMeta3: root.uHoleMeta3

        property vector4d uFoot0: root.uFoot0
        property vector4d uFoot1: root.uFoot1
        property vector4d uFoot2: root.uFoot2
        property vector4d uFoot3: root.uFoot3
        property vector4d uFoot4: root.uFoot4
        property vector4d uFoot5: root.uFoot5
        property vector4d uFoot6: root.uFoot6
        property vector4d uFoot7: root.uFoot7

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_spider_bg.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiSpiderWallpaper: bgShader failed:", log)
    }

    // z=1: Pooled tight-bbox pure-GPU code-capture & 5-second pure-white silk cocoons
    AsciiSpiderCocoonLayer {
        id: cocoonLayer
        z: 1
        silkAtlas: silkAtlasImage
        codeTex: codeTileImage
        cellW: root.cellW
        cellH: root.cellH
        baseScale: root.baseScale
        clock: root.elapsed
    }

    // z=2: Pooled 1..3 tight-bbox (~4% screen area each) deep saturated bold 3D ASCII spiders
    Repeater {
        id: spiderRepeater
        model: 3

        ShaderEffect {
            id: spiderSlot
            z: 2
            visible: false
            x: 0; y: 0; width: 16; height: 16

            property variant uAtlas: atlasImage
            property vector4d uBox: Qt.vector4d(0, 0, 16, 16)
            property vector4d uPose: Qt.vector4d(0, 0, 0, 1)
            property vector4d uGrid: Qt.vector4d(root.cellW, root.cellH, 17.0, root.shimmerStep)
            property vector4d uAnim: Qt.vector4d(0, 0, 0.55, 0)
            property vector4d uDeepRgb: root.uDeepVec
            property vector4d uMidRgb:  root.uMidVec
            property vector4d uBoldRgb: root.uBoldVec
            property vector4d uHotRgb:  root.uHotVec

            property vector4d uLeg0: Qt.vector4d(0, 0, 0, 0)
            property vector4d uLeg1: Qt.vector4d(0, 0, 0, 0)
            property vector4d uLeg2: Qt.vector4d(0, 0, 0, 0)
            property vector4d uLeg3: Qt.vector4d(0, 0, 0, 0)
            property vector4d uLeg4: Qt.vector4d(0, 0, 0, 0)
            property vector4d uLeg5: Qt.vector4d(0, 0, 0, 0)
            property vector4d uLeg6: Qt.vector4d(0, 0, 0, 0)
            property vector4d uLeg7: Qt.vector4d(0, 0, 0, 0)

            fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_spider_body.frag.qsb"
            onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiSpiderWallpaper: spiderSlot failed:", log)
        }
    }
}
