import QtQuick
import "../../"

// GPU-accelerated multi-depth starfield with nearest-star shooting cursor beams.
// Shares deterministic cell-grid hash math with src/assets/shaders/ui/star_constellation.frag
// so JS nearest-star beam physics always lock to the exact pixel center of each GPU star.
// Zero idle CPU: FrameAnimation runs ONLY when visible && active && enabled && !staticPreview.
Item {
    id: root

    property bool active: true
    property bool staticPreview: false
    property string edge: "left"         // "left" | "right"
    property real cornerRadius: 24
    property real pointerX: -9999
    property real pointerY: -9999
    property bool pointerActive: false
    property bool darkMode: true
    property bool liquidGlass: false
    property color accent: ThemeBackend.mauve
    property color accent2: ThemeBackend.peach
    property color bgTop: darkMode ? "#070a12" : "#eaeef7"
    property color bgBot: darkMode ? "#05070e" : "#e3e8f4"

    // Live config from StarFieldConfig singleton
    readonly property bool cfgEnabled: StarFieldConfig.enabled
    readonly property int cfgStarCount: StarFieldConfig.starCount
    readonly property int cfgMaxBeams: StarFieldConfig.maxBeams
    readonly property real cfgRadius: StarFieldConfig.radius
    readonly property int cfgShootMs: StarFieldConfig.shootMs
    readonly property real cfgGlow: StarFieldConfig.glow
    readonly property real cfgDrift: StarFieldConfig.drift
    readonly property bool cfgComet: StarFieldConfig.cometSparks
    readonly property bool cfgWeb: StarFieldConfig.webLinks
    readonly property real cfgHier: StarFieldConfig.hierarchyPower

    visible: cfgEnabled
    clip: false

    // Internal simulation state
    property real simTime: 0
    property int gridCols: 10
    property int gridRows: 10
    property var stars: []
    property var beamsMap: ({})
    property real ptrX: 0
    property real ptrY: 0
    property real ptrPres: 0
    property bool ptrEver: false
    property real primaryConn: 0
    property int lastRebuildKey: 0

    // Shader uniforms (6 active beam slots)
    property vector4d bPos0: Qt.vector4d(0, 0, 0, 0)
    property vector4d bPos1: Qt.vector4d(0, 0, 0, 0)
    property vector4d bPos2: Qt.vector4d(0, 0, 0, 0)
    property vector4d bPos3: Qt.vector4d(0, 0, 0, 0)
    property vector4d bPos4: Qt.vector4d(0, 0, 0, 0)
    property vector4d bPos5: Qt.vector4d(0, 0, 0, 0)

    property vector4d bMeta0: Qt.vector4d(0, 0, 0, 0)
    property vector4d bMeta1: Qt.vector4d(0, 0, 0, 0)
    property vector4d bMeta2: Qt.vector4d(0, 0, 0, 0)
    property vector4d bMeta3: Qt.vector4d(0, 0, 0, 0)
    property vector4d bMeta4: Qt.vector4d(0, 0, 0, 0)
    property vector4d bMeta5: Qt.vector4d(0, 0, 0, 0)

    // Exact 12-bit modular arithmetic matching star_constellation.frag bit-for-bit across float32/float64.
    function mod4096(x) { return x - 4096.0 * Math.floor(x * 0.000244140625); }
    function starHashInt(c, r, salt) {
        let h = mod4096(c * 197.0 + r * 733.0 + salt * 1361.0 + 577.0);
        h = mod4096(mod4096(h * h) + h * 1721.0 + 1373.0);
        const hi = Math.floor(h * 0.015625);
        const lo = h - hi * 64.0;
        h = mod4096(lo * 1993.0 + hi * 541.0 + c * 31.0 + r * 67.0 + salt * 113.0 + 919.0);
        h = mod4096(mod4096(h * h) + h * 1181.0 + 2749.0);
        return h;
    }
    function starHash(c, r, salt) { return starHashInt(c, r, salt) * 0.000244140625; }
    function lerp(a, b, t) { return a + (b - a) * t; }
    function easeOutQuart(t) { const u = Math.max(0, Math.min(1, t)); return 1 - Math.pow(1 - u, 4); }

    function rebuildGrid() {
        const w = Math.max(1, root.width);
        const h = Math.max(1, root.height);
        const n = root.cfgStarCount;
        const asp = Math.max(0.4, w / h);
        const cols = Math.max(4, Math.round(Math.sqrt(n * asp)));
        const rows = Math.max(4, Math.ceil(n / cols));
        const cw = w / cols;
        const ch = h / rows;
        const totalCells = cols * rows;
        const keepLimit = n * 4096;

        const list = [];
        let id = 0;
        for (let r = 0; r < rows; r++) {
            for (let c = 0; c < cols; c++) {
                const keepInt = starHashInt(c, r, 0);
                if (keepInt * totalCells >= keepLimit) continue;
                const jx = starHash(c, r, 1);
                const jy = starHash(c, r, 2);
                const tierRoll = starHash(c, r, 3);
                const dPhase = starHash(c, r, 4) * 6.283185;
                const dSx = 0.22 + starHash(c, r, 5) * 0.30;
                const dSy = 0.20 + starHash(c, r, 6) * 0.30;
                const dAx = 3.0 + starHash(c, r, 7) * 7.5;
                const dAy = 3.0 + starHash(c, r, 8) * 7.5;
                const ax = (c + 0.16 + jx * 0.68) * cw;
                const ay = (r + 0.16 + jy * 0.68) * ch;
                list.push({ id: id++, ax: ax, ay: ay, x: ax, y: ay, dPhase: dPhase, dSx: dSx, dSy: dSy, dAx: dAx, dAy: dAy, tier: tierRoll });
            }
        }
        gridCols = cols;
        gridRows = rows;
        stars = list;
        beamsMap = ({});
        clearBeamUniforms();
    }

    function clearBeamUniforms() {
        const z = Qt.vector4d(0, 0, 0, 0);
        bPos0 = z; bPos1 = z; bPos2 = z; bPos3 = z; bPos4 = z; bPos5 = z;
        bMeta0 = z; bMeta1 = z; bMeta2 = z; bMeta3 = z; bMeta4 = z; bMeta5 = z;
        primaryConn = 0;
    }

    function step(dtRaw) {
        const dt = Math.min(0.05, Math.max(0.001, dtRaw));
        simTime += dt;
        const t = simTime;
        const drift = root.cfgDrift;
        const list = root.stars;

        // Smooth pointer tracking (instant on first entry)
        if (root.pointerActive) {
            if (!ptrEver) {
                ptrX = root.pointerX;
                ptrY = root.pointerY;
                ptrEver = true;
            } else {
                const follow = 1 - Math.exp(-38 * dt);
                ptrX = lerp(ptrX, root.pointerX, follow);
                ptrY = lerp(ptrY, root.pointerY, follow);
            }
        }
        ptrPres = lerp(ptrPres, root.pointerActive ? 1.0 : 0.0, 1 - Math.exp(-12 * dt));

        // Update drifted star positions matching GLSL
        for (let i = 0; i < list.length; i++) {
            const s = list[i];
            s.x = s.ax + Math.sin(t * s.dSx + s.dPhase) * s.dAx * drift;
            s.y = s.ay + Math.cos(t * s.dSy + s.dPhase * 1.3) * s.dAy * drift;
        }

        // Find nearest K stars within capture radius
        const locked = {};
        if (root.pointerActive && root.ptrPres > 0.05) {
            const maxR = root.cfgRadius;
            const maxR2 = maxR * maxR;
            const cands = [];
            for (let i = 0; i < list.length; i++) {
                const s = list[i];
                const dx = ptrX - s.x;
                const dy = ptrY - s.y;
                const d2 = dx * dx + dy * dy;
                if (d2 <= maxR2) cands.push({ idx: i, dist: Math.sqrt(d2) });
            }
            cands.sort((a, b) => a.dist - b.dist);
            const limit = Math.min(root.cfgMaxBeams, 6, cands.length);
            for (let k = 0; k < limit; k++) {
                const df = Math.max(0, 1 - cands[k].dist / maxR);
                locked[cands[k].idx] = { rank: k, df: 0.25 + 0.75 * Math.pow(df, 0.72) };
            }
        }

        // Update stateful shooting beams
        const bm = root.beamsMap;
        const shootDur = Math.max(0.001, root.cfgShootMs / 1000.0);
        for (const k in locked) {
            const info = locked[k];
            let b = bm[k];
            if (!b) {
                b = { idx: Number(k), p: root.cfgShootMs === 0 ? 1 : 0, a: 0, rank: info.rank, df: info.df, sp: Math.random(), on: true, ring: 0 };
                bm[k] = b;
            } else {
                if (!b.on) { b.p = Math.min(b.p, 0.25); b.ring = 0; }
                b.on = true;
                const smooth = 1 - Math.exp(-16 * dt);
                b.rank = lerp(b.rank, info.rank, smooth);
                b.df = lerp(b.df, info.df, smooth);
            }
        }

        const activeArr = [];
        for (const k in bm) {
            const b = bm[k];
            if (!locked[k]) b.on = false;
            if (b.on) {
                b.p = root.cfgShootMs === 0 ? 1 : Math.min(1, b.p + dt / shootDur);
                b.a = Math.min(1, b.a + dt * 13);
                b.ring = Math.min(1, b.ring + dt * 3.4);
            } else {
                b.a = Math.max(0, b.a - dt * 5.6);
                b.p = Math.max(0, b.p - dt * 2.2);
                if (b.a <= 0.008) { delete bm[k]; continue; }
            }
            b.sp = (b.sp + dt * 2.15) % 1.0;
            if (b.idx < list.length) activeArr.push(b);
        }

        // Sort strongest/primary beams into the 6 uniform slots
        activeArr.sort((a, b) => a.rank - b.rank);
        const z = Qt.vector4d(0, 0, 0, 0);
        const pOut = [z, z, z, z, z, z];
        const mOut = [z, z, z, z, z, z];
        let pConn = 0;
        const hier = root.cfgHier;
        const nOut = Math.min(6, activeArr.length);
        for (let i = 0; i < nOut; i++) {
            const b = activeArr[i];
            const s = list[b.idx];
            const rw = Math.pow(1 / (1 + b.rank * 0.62), hier);
            const str = Math.max(0, Math.min(1.5, b.a * b.df * rw));
            const ep = easeOutQuart(b.p);
            const ex = lerp(s.x, ptrX, ep);
            const ey = lerp(s.y, ptrY, ep);
            if (b.rank < 0.6) pConn = Math.max(pConn, ep * b.a);
            pOut[i] = Qt.vector4d(s.x, s.y, ex, ey);
            mOut[i] = Qt.vector4d(str, b.rank < 0.5 ? 1.0 : Math.max(0.0, 1.0 - b.rank * 0.35), b.sp, b.ring);
        }

        bPos0 = pOut[0]; bPos1 = pOut[1]; bPos2 = pOut[2]; bPos3 = pOut[3]; bPos4 = pOut[4]; bPos5 = pOut[5];
        bMeta0 = mOut[0]; bMeta1 = mOut[1]; bMeta2 = mOut[2]; bMeta3 = mOut[3]; bMeta4 = mOut[4]; bMeta5 = mOut[5];
        primaryConn = pConn;
    }

    onWidthChanged: if (width > 8 && height > 8) rebuildGrid()
    onHeightChanged: if (width > 8 && height > 8) rebuildGrid()
    onCfgStarCountChanged: if (width > 8 && height > 8) rebuildGrid()
    onActiveChanged: if (!active) { beamsMap = ({}); ptrPres = 0; ptrEver = false; clearBeamUniforms(); }
    onVisibleChanged: if (!visible) { beamsMap = ({}); ptrPres = 0; ptrEver = false; clearBeamUniforms(); }
    Component.onCompleted: if (width > 8 && height > 8) rebuildGrid()

    FrameAnimation {
        id: loop
        running: root.visible && root.active && root.cfgEnabled && !root.staticPreview && root.width > 8 && root.height > 8
        onTriggered: root.step(frameTime)
    }

    ShaderEffect {
        anchors.fill: parent
        property vector4d uSizeEdge: Qt.vector4d(Math.max(1, root.width), Math.max(1, root.height), root.cornerRadius, root.edge === "right" ? 1.0 : 0.0)
        property vector4d uParams: Qt.vector4d(root.simTime, root.cfgStarCount, root.gridCols, root.gridRows)
        property vector4d uStyle: Qt.vector4d(root.cfgGlow, root.cfgDrift, root.cfgComet ? 1.0 : 0.0, root.cfgWeb ? 1.0 : 0.0)
        property vector4d uFlags: Qt.vector4d(root.darkMode ? 0.0 : 1.0, root.liquidGlass ? 1.0 : 0.0, root.cfgRadius, root.cfgMaxBeams)
        property vector4d uMouse: Qt.vector4d(root.ptrX, root.ptrY, root.ptrPres, root.primaryConn)
        property color uBgTop: root.bgTop
        property color uBgBot: root.bgBot
        property color uAccent: root.accent
        property color uAccent2: root.accent2

        property vector4d bPos0: root.bPos0
        property vector4d bPos1: root.bPos1
        property vector4d bPos2: root.bPos2
        property vector4d bPos3: root.bPos3
        property vector4d bPos4: root.bPos4
        property vector4d bPos5: root.bPos5

        property vector4d bMeta0: root.bMeta0
        property vector4d bMeta1: root.bMeta1
        property vector4d bMeta2: root.bMeta2
        property vector4d bMeta3: root.bMeta3
        property vector4d bMeta4: root.bMeta4
        property vector4d bMeta5: root.bMeta5

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/star_constellation.frag.qsb"
    }
}
