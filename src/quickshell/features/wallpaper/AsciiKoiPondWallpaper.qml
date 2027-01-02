import QtQuick
import "../../"
import "AsciiKoiPondSim.js" as Sim

// 2-Pass Cell-Resolution Pure-GPU Interactive ASCII Koi Pond wallpaper (.Anserin).
// Zero Canvas / Zero Timer / Zero Process / Zero CursorTracker (reacts strictly on desktop clicks).
// Auto-pauses completely (0% idle CPU/GPU) when fullscreen, locked, or switched away.
Item {
    id: root
    property var screen: null
    property string wallpaperId: "ascii-koipond"
    property bool active: true
    property real pixelScale: 1.0

    readonly property var cfg: AnserinWallpapers.settingsFor(wallpaperId)
    readonly property var palette: AnserinWallpapers.koiPondPresets[cfg.preset] || AnserinWallpapers.koiPondPresets.jade
    readonly property bool isLive: active && visible
    readonly property bool shaderFailed: GraphicsInfo.api === GraphicsInfo.Software
        || atlasImage.status === Image.Error
        || fieldPass.status === ShaderEffect.Error
        || koiBlitShader.status === ShaderEffect.Error
    readonly property string screenName: screen ? screen.name : ""

    // Square high-density ASCII grid (~1:1.14) matching approved ws7 design
    readonly property real cellW: Math.max(5, Number(root.cfg.cellSize) || 7)
    readonly property real cellH: Math.max(6, Math.round(cellW * 1.14))
    readonly property int gridCols: Math.max(24, Math.ceil(Math.max(1, root.width) / cellW))
    readonly property int gridRows: Math.max(16, Math.ceil(Math.max(1, root.height) / cellH))
    readonly property real aspect: Math.max(0.5, root.width / Math.max(1, root.height))

    property real elapsed: 0.0
    property var _sim: Sim.createState()

    function _syncUniforms() {
        const s = root._sim;
        const fs = s.fishes;
        for (let i = 0; i < 10; i++) {
            const f = fs[i];
            const pts = f.pts;
            const spA = Qt.vector4d(pts[0].x, pts[0].y, pts[1].x, pts[1].y);
            const spB = Qt.vector4d(pts[2].x, pts[2].y, pts[3].x, pts[3].y);
            const fleeClamped = Math.max(0.0, Math.min(0.96, f.flee));
            const mt = Qt.vector4d(f.length, f.phase, f.pattern + fleeClamped, 0.0);
            if      (i === 0) { fieldPass.uSpA0 = spA; fieldPass.uSpB0 = spB; fieldPass.uMt0 = mt; }
            else if (i === 1) { fieldPass.uSpA1 = spA; fieldPass.uSpB1 = spB; fieldPass.uMt1 = mt; }
            else if (i === 2) { fieldPass.uSpA2 = spA; fieldPass.uSpB2 = spB; fieldPass.uMt2 = mt; }
            else if (i === 3) { fieldPass.uSpA3 = spA; fieldPass.uSpB3 = spB; fieldPass.uMt3 = mt; }
            else if (i === 4) { fieldPass.uSpA4 = spA; fieldPass.uSpB4 = spB; fieldPass.uMt4 = mt; }
            else if (i === 5) { fieldPass.uSpA5 = spA; fieldPass.uSpB5 = spB; fieldPass.uMt5 = mt; }
            else if (i === 6) { fieldPass.uSpA6 = spA; fieldPass.uSpB6 = spB; fieldPass.uMt6 = mt; }
            else if (i === 7) { fieldPass.uSpA7 = spA; fieldPass.uSpB7 = spB; fieldPass.uMt7 = mt; }
            else if (i === 8) { fieldPass.uSpA8 = spA; fieldPass.uSpB8 = spB; fieldPass.uMt8 = mt; }
            else              { fieldPass.uSpA9 = spA; fieldPass.uSpB9 = spB; fieldPass.uMt9 = mt; }
        }

        const rs = s.ripples;
        fieldPass.uRip0 = Qt.vector4d(rs[0].x, rs[0].y, rs[0].age, rs[0].strength);
        fieldPass.uRip1 = Qt.vector4d(rs[1].x, rs[1].y, rs[1].age, rs[1].strength);
        fieldPass.uRip2 = Qt.vector4d(rs[2].x, rs[2].y, rs[2].age, rs[2].strength);
        fieldPass.uRip3 = Qt.vector4d(rs[3].x, rs[3].y, rs[3].age, rs[3].strength);
        fieldPass.uRip4 = Qt.vector4d(rs[4].x, rs[4].y, rs[4].age, rs[4].strength);
        fieldPass.uRip5 = Qt.vector4d(rs[5].x, rs[5].y, rs[5].age, rs[5].strength);
        fieldPass.activeRipples = s.activeRipples;

        const d = s.dfly;
        fieldPass.uDragonfly = Qt.vector4d(d.x, d.y, d.angle, d.alpha);
        fieldPass.uDragonflyAnim = Qt.vector4d(d.wingPhase, 0.0, 0.0, 0.0);
    }

    function handleDesktopClick(localX, localY) {
        if (!root.isLive) return;
        const w = Math.max(1, root.width);
        const h = Math.max(1, root.height);
        const u = localX / w;
        const v = localY / h;
        const px = (u * 2.0 - 1.0) * root.aspect;
        const py = 1.0 - v * 2.0;
        const fishCount = isNaN(Number(root.cfg.fishCount)) ? 6 : Number(root.cfg.fishCount);
        Sim.handleClick(root._sim, px, py, root.aspect, fishCount);
        root._syncUniforms();
    }

    function _scheduleFieldBake() {
        if (root.width > 16 && root.height > 16) cellFieldSource.scheduleUpdate();
    }

    onGridColsChanged: if (!isLive) Qt.callLater(_scheduleFieldBake)
    onGridRowsChanged: if (!isLive) Qt.callLater(_scheduleFieldBake)
    Component.onCompleted: {
        _syncUniforms();
        Qt.callLater(_scheduleFieldBake);
    }

    Connections {
        target: AnserinWallpapers
        enabled: root.isLive
        function onDesktopClicked(sn, x, y) {
            if (!sn || sn === root.screenName) root.handleDesktopClick(x, y);
        }
    }

    FrameAnimation {
        running: root.isLive
        onTriggered: {
            const dt = Math.min(0.05, Math.max(0.001, frameTime));
            root.elapsed += dt;
            const c = root.cfg;
            const fishCount = isNaN(Number(c.fishCount)) ? 6 : Number(c.fishCount);
            const swimSpeed = isNaN(Number(c.swimSpeed)) ? 1.0 : Number(c.swimSpeed);
            Sim.step(root._sim, dt, root.elapsed, root.aspect, fishCount, swimSpeed, !!c.rain, !!c.dragonfly);
            root._syncUniforms();
        }
    }

    // Static 32-glyph monochrome ASCII atlas (1024x64 POT PNG, 0 Canvas overhead)
    Image {
        id: atlasImage
        source: "file://" + Caching.anserinDir + "/assets/wallpapers/anserin/ascii-koipond-atlas.png"
        visible: false
        smooth: true
        mipmap: false
        cache: true
        onStatusChanged: if (status === Image.Error) console.warn("AsciiKoiPondWallpaper: atlasImage failed:", source)
    }

    // Pass 1: Cell-resolution scene shader (~55x fewer fragments than 1080p!)
    // blending: false preserves raw RGBA8 so alpha carries exact glyph index (0..31).
    ShaderEffect {
        id: fieldPass
        width: root.gridCols
        height: root.gridRows
        blending: false

        property int activeRipples: 0

        property vector4d uGridAspect: Qt.vector4d(root.gridCols, root.gridRows, root.aspect, root.elapsed)
        property vector4d uPondParams: Qt.vector4d(
            isNaN(Number(root.cfg.fishCount)) ? 6 : Number(root.cfg.fishCount),
            isNaN(Number(root.cfg.rippleStrength)) ? 1.0 : Number(root.cfg.rippleStrength),
            isNaN(Number(root.cfg.clarity)) ? 1.0 : Number(root.cfg.clarity),
            isNaN(Number(root.cfg.glow)) ? 1.08 : Number(root.cfg.glow)
        )
        property vector4d uFlags: Qt.vector4d(
            root.cfg.lilies !== false ? 1.0 : 0.0,
            root.cfg.petals !== false ? 1.0 : 0.0,
            fieldPass.activeRipples,
            0.0
        )

        property vector4d uSpA0: Qt.vector4d(0, 0, 0, 0); property vector4d uSpB0: Qt.vector4d(0, 0, 0, 0); property vector4d uMt0: Qt.vector4d(0.7, 0, 0, 0)
        property vector4d uSpA1: Qt.vector4d(0, 0, 0, 0); property vector4d uSpB1: Qt.vector4d(0, 0, 0, 0); property vector4d uMt1: Qt.vector4d(0.7, 0, 1, 0)
        property vector4d uSpA2: Qt.vector4d(0, 0, 0, 0); property vector4d uSpB2: Qt.vector4d(0, 0, 0, 0); property vector4d uMt2: Qt.vector4d(0.7, 0, 2, 0)
        property vector4d uSpA3: Qt.vector4d(0, 0, 0, 0); property vector4d uSpB3: Qt.vector4d(0, 0, 0, 0); property vector4d uMt3: Qt.vector4d(0.7, 0, 3, 0)
        property vector4d uSpA4: Qt.vector4d(0, 0, 0, 0); property vector4d uSpB4: Qt.vector4d(0, 0, 0, 0); property vector4d uMt4: Qt.vector4d(0.7, 0, 4, 0)
        property vector4d uSpA5: Qt.vector4d(0, 0, 0, 0); property vector4d uSpB5: Qt.vector4d(0, 0, 0, 0); property vector4d uMt5: Qt.vector4d(0.7, 0, 5, 0)
        property vector4d uSpA6: Qt.vector4d(0, 0, 0, 0); property vector4d uSpB6: Qt.vector4d(0, 0, 0, 0); property vector4d uMt6: Qt.vector4d(0.7, 0, 0, 0)
        property vector4d uSpA7: Qt.vector4d(0, 0, 0, 0); property vector4d uSpB7: Qt.vector4d(0, 0, 0, 0); property vector4d uMt7: Qt.vector4d(0.7, 0, 1, 0)
        property vector4d uSpA8: Qt.vector4d(0, 0, 0, 0); property vector4d uSpB8: Qt.vector4d(0, 0, 0, 0); property vector4d uMt8: Qt.vector4d(0.7, 0, 2, 0)
        property vector4d uSpA9: Qt.vector4d(0, 0, 0, 0); property vector4d uSpB9: Qt.vector4d(0, 0, 0, 0); property vector4d uMt9: Qt.vector4d(0.7, 0, 3, 0)

        property vector4d uRip0: Qt.vector4d(0, 0, 99, 0)
        property vector4d uRip1: Qt.vector4d(0, 0, 99, 0)
        property vector4d uRip2: Qt.vector4d(0, 0, 99, 0)
        property vector4d uRip3: Qt.vector4d(0, 0, 99, 0)
        property vector4d uRip4: Qt.vector4d(0, 0, 99, 0)
        property vector4d uRip5: Qt.vector4d(0, 0, 99, 0)

        property vector4d uDragonfly: Qt.vector4d(-2.2, 0.6, 0.0, 0.0)
        property vector4d uDragonflyAnim: Qt.vector4d(0.0, 0.0, 0.0, 0.0)

        property vector4d uDeepCol:    root.palette.deepCol
        property vector4d uShallowCol: root.palette.shallowCol
        property vector4d uPebbleCol:  root.palette.pebbleCol
        property vector4d uStoneCol:   root.palette.stoneCol
        property vector4d uLilyDark:   root.palette.lilyDark
        property vector4d uLilyBright: root.palette.lilyBright
        property vector4d uLotusCol:   root.palette.lotusCol
        property vector4d uRippleCol:  root.palette.rippleCol

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_koipond_field.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiKoiPondWallpaper: fieldPass failed:", log)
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

    // Pass 2: Full-screen O(1) ultra-fast ASCII glyph blit (zero noise/trig/loops)
    ShaderEffect {
        id: koiBlitShader
        anchors.fill: parent

        property variant uCellTex: cellFieldSource
        property variant uAtlas: atlasImage
        property vector4d uGridRamp: Qt.vector4d(root.gridCols, root.gridRows, 32.0, 0.0)
        property vector4d uBaseCol: root.palette.deepCol

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_koipond_blit.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiKoiPondWallpaper: koiBlitShader failed:", log)
    }
}
