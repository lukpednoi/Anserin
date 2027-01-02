import QtQuick
import "../../"
import "AsciiWaterfallSim.js" as Sim

// 3-Pass Static-Cached Pure-GPU Interactive ASCII Waterfall Valley wallpaper (.Anserin).
// Pass 0 (staticPass, live: false): bakes cliffs, pines, hillsides, bushes, bench & grand 26-cluster tree ONLY on state change (0% steady-state GPU).
// Pass 1 (fieldPass, live: isLive): O(1) static lookup + animated waterfall, mist, vines, pool ripples, 2 Anserin ducks & particles.
// Pass 2 (blitShader): fullscreen O(1) crisp ASCII glyph blit from 1024x64 POT PNG atlas.
// Zero Canvas / Zero Timer / Zero Process / Zero CursorTracker. Auto-pauses completely (0% CPU/GPU) on fullscreen/lock.
Item {
    id: root
    property var screen: null
    property string wallpaperId: "ascii-waterfall"
    property bool active: true
    property real pixelScale: 1.0

    readonly property var cfg: AnserinWallpapers.settingsFor(wallpaperId)
    readonly property var treePal: AnserinWallpapers.waterfallPresets[cfg.preset] || AnserinWallpapers.waterfallPresets.sakura
    readonly property bool isLive: active && visible
    readonly property bool shaderFailed: GraphicsInfo.api === GraphicsInfo.Software
        || atlasImage.status === Image.Error
        || staticPass.status === ShaderEffect.Error
        || fieldPass.status === ShaderEffect.Error
        || waterfallBlitShader.status === ShaderEffect.Error
    readonly property string screenName: screen ? screen.name : ""

    // Physical-pixel ASCII grid (default 4 px -> 480x245 crisp cells on 1920x1080@1.2x!)
    readonly property real physW: Math.max(1, root.width * Math.max(0.5, root.pixelScale))
    readonly property real physH: Math.max(1, root.height * Math.max(0.5, root.pixelScale))
    readonly property real cellW: Math.max(3, Number(root.cfg.cellSize) || 4)
    readonly property real cellH: Math.max(3.3, cellW * 1.10)
    readonly property int gridCols: Math.max(48, Math.round(physW / cellW))
    readonly property int gridRows: Math.max(28, Math.round(physH / cellH))
    readonly property real aspect: Math.max(0.5, root.width / Math.max(1, root.height))

    readonly property string quackBenchPath: Caching.anserinDir + "/assets/wallpapers/anserin/waterfall-quack-bench.ogg"
    readonly property string quackSwimPath: Caching.anserinDir + "/assets/wallpapers/anserin/waterfall-quack-swim.ogg"

    property real elapsed: 0.0
    property var _sim: Sim.createState()
    property int _benchTextIdx: 0
    property int _swimTextIdx: 0

    function _bakeStaticNow() {
        if (root.width <= 16 || root.height <= 16) return;
        const s = root._sim;
        staticPass.uEnv = Qt.vector4d(s.nightVal, s.winterVal, s.benchDuck.x, s.benchDuck.y);
        staticPass.uTreeLow = Qt.vector4d(s.curLow[0], s.curLow[1], s.curLow[2], 1.0);
        staticPass.uTreeMid = Qt.vector4d(s.curMid[0], s.curMid[1], s.curMid[2], 1.0);
        staticPass.uTreeHi  = Qt.vector4d(s.curHi[0],  s.curHi[1],  s.curHi[2],  1.0);
        fieldPass.uTreePetal = Qt.vector4d(s.curPetal[0], s.curPetal[1], s.curPetal[2], 1.0);
        staticSource.scheduleUpdate();
        if (!root.isLive) cellFieldSource.scheduleUpdate();
    }

    property int _lastActiveRipples: -1
    property bool _lastShootActive: true
    property real _lastQuackSum: -1.0

    function _syncDynamicUniforms() {
        const s = root._sim;
        const b = s.benchDuck;
        const sw = s.swimDuck;

        if (fieldPass.nightVal !== s.nightVal) fieldPass.nightVal = s.nightVal;
        if (fieldPass.winterVal !== s.winterVal) fieldPass.winterVal = s.winterVal;

        fieldPass.uBenchDuck = Qt.vector4d(b.x, b.y, b.hop, b.blinkDur > 0 ? 1.0 : 0.0);
        fieldPass.uSwimDuck = Qt.vector4d(sw.x, sw.y, sw.facing, Math.sin(root.elapsed * 3.2) * 0.48);
        fieldPass.uSwimDuckEx = Qt.vector4d(sw.hop, sw.blinkDur > 0 ? 1.0 : 0.0, sw.wakePhase, 0.0);

        const qSum = b.quackOpen + sw.quackOpen;
        if (qSum > 0.0 || root._lastQuackSum !== 0.0) {
            fieldPass.uDuckQuack = Qt.vector4d(b.quackOpen, sw.quackOpen, 0.0, 0.0);
            root._lastQuackSum = qSum;
        }

        if (s.shootStar.active || root._lastShootActive) {
            fieldPass.uShootStar = Qt.vector4d(s.shootStar.x, s.shootStar.y, s.shootStar.age, s.shootStar.active ? 1.0 : 0.0);
            root._lastShootActive = s.shootStar.active;
        }

        if (s.activeRipples > 0 || root._lastActiveRipples > 0) {
            const rs = s.ripples;
            fieldPass.activeRipples = s.activeRipples;
            fieldPass.uRip0 = Qt.vector4d(rs[0].x, rs[0].y, rs[0].age, rs[0].strength);
            fieldPass.uRip1 = Qt.vector4d(rs[1].x, rs[1].y, rs[1].age, rs[1].strength);
            fieldPass.uRip2 = Qt.vector4d(rs[2].x, rs[2].y, rs[2].age, rs[2].strength);
            fieldPass.uRip3 = Qt.vector4d(rs[3].x, rs[3].y, rs[3].age, rs[3].strength);
            fieldPass.uRip4 = Qt.vector4d(rs[4].x, rs[4].y, rs[4].age, rs[4].strength);
            fieldPass.uRip5 = Qt.vector4d(rs[5].x, rs[5].y, rs[5].age, rs[5].strength);
            root._lastActiveRipples = s.activeRipples;
        }
    }

    function _sceneToLocalX(sx) {
        return ((sx / Math.max(0.5, root.aspect)) + 0.5) * root.width;
    }

    function _sceneToLocalY(sy) {
        return sy * root.height;
    }

    function handleDesktopClick(localX, localY) {
        if (!root.isLive) return;
        const w = Math.max(1, root.width);
        const h = Math.max(1, root.height);
        const sx = (localX / w - 0.5) * root.aspect;
        const sy = localY / h;
        const showDucks = root.cfg.showDucks !== false;
        const nightFx = root.cfg.nightFx !== false;
        const hit = Sim.handleClick(root._sim, sx, sy, showDucks, nightFx);
        if (hit === "bench") {
            if (root.cfg.duckSound !== false) Sounds.play(root.quackBenchPath, 0.78);
            const texts = ["quack!", "quack ♪", "quack!"];
            const txt = texts[root._benchTextIdx++ % texts.length];
            benchPop.trigger(root._sceneToLocalX(root._sim.benchDuck.x + 0.018),
                             root._sceneToLocalY(root._sim.benchDuck.y - 0.025), txt);
        } else if (hit === "swim") {
            if (root.cfg.duckSound !== false) Sounds.play(root.quackSwimPath, 0.78);
            const texts = ["quaaack~", "quack!", "quack ~♪"];
            const txt = texts[root._swimTextIdx++ % texts.length];
            swimPop.trigger(root._sceneToLocalX(root._sim.swimDuck.x + root._sim.swimDuck.facing * 0.018),
                            root._sceneToLocalY(root._sim.swimDuck.y - 0.025), txt);
        }
        root._syncDynamicUniforms();
    }

    Component.onCompleted: {
        // Initialize sim immediately to saved config so first frame has zero color/day flash
        const c = root.cfg;
        const p = root.treePal;
        const s = root._sim;
        s.nightVal = c.timeMode === "night" ? 1.0 : (c.timeMode === "day" ? 0.0 : (Number(c.nightBlend) || 0.0));
        s.winterVal = c.seasonMode === "winter" ? 1.0 : 0.0;
        s.lastShowDucks = c.showDucks !== false;
        s.curLow   = [p.low.x,   p.low.y,   p.low.z];
        s.curMid   = [p.mid.x,   p.mid.y,   p.mid.z];
        s.curHi    = [p.hi.x,    p.hi.y,    p.hi.z];
        s.curPetal = [p.petal.x, p.petal.y, p.petal.z];
        _syncDynamicUniforms();
        Qt.callLater(_bakeStaticNow);
        if (c.duckSound !== false) {
            Sounds.preload(root.quackBenchPath);
            Sounds.preload(root.quackSwimPath);
        }
    }

    onGridColsChanged: Qt.callLater(_bakeStaticNow)
    onGridRowsChanged: Qt.callLater(_bakeStaticNow)
    onAspectChanged: Qt.callLater(_bakeStaticNow)
    onIsLiveChanged: if (isLive) Qt.callLater(_bakeStaticNow)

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
            const p = root.treePal;
            const timeMode = c.timeMode ? String(c.timeMode) : "day";
            const nightBlend = isNaN(Number(c.nightBlend)) ? 0.0 : Number(c.nightBlend);
            const seasonMode = c.seasonMode ? String(c.seasonMode) : "spring";
            const showDucks = c.showDucks !== false;
            const nightFx = c.nightFx !== false;
            const needBake = Sim.step(
                root._sim, dt, root.elapsed,
                timeMode, nightBlend, seasonMode, showDucks, nightFx,
                [p.low.x, p.low.y, p.low.z],
                [p.mid.x, p.mid.y, p.mid.z],
                [p.hi.x, p.hi.y, p.hi.z],
                [p.petal.x, p.petal.y, p.petal.z]
            );
            if (needBake) root._bakeStaticNow();
            root._syncDynamicUniforms();
        }
    }

    // Static 32-glyph isotropic ASCII atlas (1024x64 POT PNG, 0 Canvas overhead)
    Image {
        id: atlasImage
        source: "file://" + Caching.anserinDir + "/assets/wallpapers/anserin/ascii-waterfall-atlas.png"
        visible: false
        smooth: true
        mipmap: false
        cache: true
        onStatusChanged: if (status === Image.Error) console.warn("AsciiWaterfallWallpaper: atlasImage failed:", source)
    }

    // Pass 0: Cached static backdrop (cliffs, pines, hillsides, bushes, bench & grand 26-cluster tree)
    // live: false -> 0.0% GPU when steady; re-bakes ONLY via staticSource.scheduleUpdate()!
    ShaderEffect {
        id: staticPass
        width: root.gridCols
        height: root.gridRows
        blending: false

        property vector4d uGridAspect: Qt.vector4d(
            root.gridCols, root.gridRows, root.aspect,
            root.cfg.showDucks !== false ? 1.0 : 0.0
        )
        property vector4d uEnv: Qt.vector4d(0.0, 0.0, -0.172, 0.822)
        property vector4d uTreeLow: root.treePal.low
        property vector4d uTreeMid: root.treePal.mid
        property vector4d uTreeHi:  root.treePal.hi

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_waterfall_static.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiWaterfallWallpaper: staticPass failed:", log)
    }

    ShaderEffectSource {
        id: staticSource
        sourceItem: staticPass
        textureSize: Qt.size(root.gridCols, root.gridRows)
        live: false
        hideSource: true
        smooth: false
        mipmap: false
        visible: false
    }

    // Pass 1: Live dynamic cell-resolution shader (O(1) static lookup + waterfall/mist/vines/pool/ducks/particles)
    ShaderEffect {
        id: fieldPass
        width: root.gridCols
        height: root.gridRows
        blending: false

        property real nightVal: 0.0
        property real winterVal: 0.0
        property int activeRipples: 0

        property variant uStaticTex: staticSource
        property vector4d uGridAspect: Qt.vector4d(root.gridCols, root.gridRows, root.aspect, root.elapsed)
        property vector4d uEnvParams: Qt.vector4d(
            fieldPass.nightVal,
            fieldPass.winterVal,
            isNaN(Number(root.cfg.flowSpeed)) ? 1.0 : Number(root.cfg.flowSpeed),
            isNaN(Number(root.cfg.mist)) ? 1.0 : Number(root.cfg.mist)
        )
        property vector4d uFlags: Qt.vector4d(
            root.cfg.showDucks !== false ? 1.0 : 0.0,
            root.cfg.weather !== false ? 1.0 : 0.0,
            root.cfg.nightFx !== false ? 1.0 : 0.0,
            fieldPass.activeRipples
        )

        property vector4d uBenchDuck:  Qt.vector4d(-0.172, 0.822, 0.0, 0.0)
        property vector4d uSwimDuck:   Qt.vector4d(0.042, 0.826, -1.0, 0.0)
        property vector4d uSwimDuckEx: Qt.vector4d(0.0, 0.0, 0.0, 0.0)
        property vector4d uDuckQuack:  Qt.vector4d(0.0, 0.0, 0.0, 0.0)
        property vector4d uShootStar:  Qt.vector4d(0.24, 0.03, 0.0, 0.0)
        property vector4d uTreePetal:  root.treePal.petal

        property vector4d uRip0: Qt.vector4d(0, 0, 99, 0)
        property vector4d uRip1: Qt.vector4d(0, 0, 99, 0)
        property vector4d uRip2: Qt.vector4d(0, 0, 99, 0)
        property vector4d uRip3: Qt.vector4d(0, 0, 99, 0)
        property vector4d uRip4: Qt.vector4d(0, 0, 99, 0)
        property vector4d uRip5: Qt.vector4d(0, 0, 99, 0)

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_waterfall_field.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiWaterfallWallpaper: fieldPass failed:", log)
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
        id: waterfallBlitShader
        anchors.fill: parent

        property variant uCellTex: cellFieldSource
        property variant uAtlas: atlasImage
        property vector4d uGridParams: Qt.vector4d(
            root.gridCols, root.gridRows, 32.0,
            isNaN(Number(root.cfg.contrast)) ? 1.05 : Number(root.cfg.contrast)
        )

        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_waterfall_blit.frag.qsb"
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiWaterfallWallpaper: waterfallBlitShader failed:", log)
    }

    // Pooled floating "quack!" pill for Bench Duck (zero dynamic createObject, zero timers)
    Rectangle {
        id: benchPop
        property real baseX: 0
        property real baseY: 0
        property real floatOffset: 0
        x: Math.round(baseX - width / 2)
        y: Math.round(baseY - height - floatOffset)
        width: benchPopTxt.implicitWidth + 14
        height: benchPopTxt.implicitHeight + 6
        radius: height / 2
        color: Qt.rgba(0.055, 0.070, 0.125, 0.62)
        border.width: 1
        border.color: Qt.rgba(1.0, 0.83, 0.47, 0.55)
        opacity: 0
        visible: opacity > 0.01
        rotation: -3

        function trigger(px, py, txt) {
            benchPopAnim.stop();
            baseX = px;
            baseY = py;
            benchPopTxt.text = txt;
            floatOffset = 0;
            opacity = 0;
            benchPopAnim.restart();
        }

        Text {
            id: benchPopTxt
            anchors.centerIn: parent
            text: "quack!"
            color: "#fff6dc"
            font.family: "JetBrains Mono"
            font.pixelSize: Math.max(11, Math.round(Scaler.s(12)))
            font.weight: Font.DemiBold
        }

        ParallelAnimation {
            id: benchPopAnim
            NumberAnimation { target: benchPop; property: "floatOffset"; from: 0; to: 36; duration: 880; easing.type: Easing.OutCubic }
            SequentialAnimation {
                NumberAnimation { target: benchPop; property: "opacity"; from: 0; to: 1; duration: 130 }
                PauseAnimation { duration: 480 }
                NumberAnimation { target: benchPop; property: "opacity"; from: 1; to: 0; duration: 270 }
            }
        }
    }

    // Pooled floating "quaaack~" pill for Swimming Duck
    Rectangle {
        id: swimPop
        property real baseX: 0
        property real baseY: 0
        property real floatOffset: 0
        x: Math.round(baseX - width / 2)
        y: Math.round(baseY - height - floatOffset)
        width: swimPopTxt.implicitWidth + 14
        height: swimPopTxt.implicitHeight + 6
        radius: height / 2
        color: Qt.rgba(0.055, 0.070, 0.125, 0.62)
        border.width: 1
        border.color: Qt.rgba(0.57, 0.85, 1.0, 0.58)
        opacity: 0
        visible: opacity > 0.01
        rotation: 3

        function trigger(px, py, txt) {
            swimPopAnim.stop();
            baseX = px;
            baseY = py;
            swimPopTxt.text = txt;
            floatOffset = 0;
            opacity = 0;
            swimPopAnim.restart();
        }

        Text {
            id: swimPopTxt
            anchors.centerIn: parent
            text: "quaaack~"
            color: "#dff4ff"
            font.family: "JetBrains Mono"
            font.pixelSize: Math.max(11, Math.round(Scaler.s(12)))
            font.weight: Font.DemiBold
        }

        ParallelAnimation {
            id: swimPopAnim
            NumberAnimation { target: swimPop; property: "floatOffset"; from: 0; to: 36; duration: 880; easing.type: Easing.OutCubic }
            SequentialAnimation {
                NumberAnimation { target: swimPop; property: "opacity"; from: 0; to: 1; duration: 130 }
                PauseAnimation { duration: 480 }
                NumberAnimation { target: swimPop; property: "opacity"; from: 1; to: 0; duration: 270 }
            }
        }
    }
}
