pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

// Whole-desktop theme reveal. A still picture of every screen is laid over the desktop (DesktopReveal.qml), the
// desktop underneath changes (colours, wallpaper), then one circle cut into the picture grows from the click point
// (or the mouse) until the new look fills every screen. Nothing is loaded or running while idle.
//
// phase: idle → waiting (optional: the desktop stays live while new colours are made) → capturing (the picture is
// taken) → holding (picture on top; the queued changes run; waits for the new wallpaper/colours) → sweeping → idle.
Item {
    id: root

    property string phase: "idle"
    readonly property bool busy: phase !== "idle"
    readonly property bool covering: phase === "holding" || phase === "sweeping"
    property real originX: -1      // global logical px
    property real originY: -1
    property real radius: 0
    property real maxRadius: 1

    readonly property int sweepMs: 2000
    property var _actions: []
    property var _captured: ({})
    property bool _waitColors: false
    property bool _waitWallpaper: false
    property bool _colorsSeen: false
    property double _idleSince: 0     // when colour making last stopped
    property int _readyTicks: 0
    property real _markX: -1
    property real _markY: -1
    property double _markAt: 0
    property bool _useMarkWhenReady: false

    // Called on a click that will change the look: the reveal starts from where the mouse is now.
    function markHere() {
        _markAt = Date.now();
        _markX = -1;
        _markY = -1;
        markProc.running = false;
        markProc.running = true;
    }

    // Called when a known screen-global point (e.g. center of a wallpaper card) should be the reveal origin.
    function markPoint(gx, gy) {
        if (gx === undefined || gy === undefined || isNaN(gx) || isNaN(gy)) {
            markHere();
            return;
        }
        markProc.running = false;
        _useMarkWhenReady = false;
        _markX = gx;
        _markY = gy;
        _markAt = Date.now();
    }

    // Run `action` under the reveal. opts.wallpaper: a wallpaper is changing (wait until it is drawn);
    // opts.colors: new colours will follow (wait for them); opts.deferred: keep the desktop live until those colours
    // are ready and only then take the picture (no frozen screen while they are made).
    function run(action, opts) {
        opts = opts || {};
        if (Quickshell.screens.length === 0) { _call(action); return; }
        if (phase === "sweeping") {
            // a new change during the sweep: finish this one at once and start again
            _finish();
        }
        if (opts.wallpaper) _waitWallpaper = true;
        if (opts.colors) _waitColors = true;
        if (phase === "idle") {
            _actions = [action];
            _colorsSeen = false;
            _idleSince = Date.now();
            _readyTicks = 0;
            _pickOrigin();
            guardTimer.restart();
            if (opts.deferred && opts.colors) phase = "waiting";
            else _startCapture();
            return;
        }
        if (phase === "holding") { _call(action); _readyTicks = 0; return; }
        _actions = _actions.concat([action]);       // waiting / capturing: runs right after the picture is taken
    }

    // ThemeBackend: new colours arrived and were (or will be) committed by `commit`.
    function colorsArrived(commit) {
        run(commit, {});
        _colorsSeen = true;
        if (phase === "waiting") _startCapture();
    }

    // DesktopReveal: the picture of one screen is ready (ok = false when it could not be taken).
    function screenCaptured(name, ok) {
        if (phase !== "capturing") return;
        let next = Object.assign({}, _captured);
        next[name] = ok;
        _captured = next;
        if (Quickshell.screens.every(s => _captured[s.name] !== undefined)) _beginHold();
    }

    function _call(fn) {
        try { fn(); } catch (e) { console.warn("ThemeReveal: " + e); }
    }
    function _startCapture() {
        _captured = ({});
        phase = "capturing";
        captureTimeout.restart();
    }
    function _beginHold() {
        captureTimeout.stop();
        const anyOk = Quickshell.screens.some(s => _captured[s.name] === true);
        const queued = _actions;
        _actions = [];
        if (!anyOk) {
            // no picture: just change, no animation
            _finish();
            queued.forEach(_call);
            return;
        }
        phase = "holding";
        radius = 0;
        queued.forEach(_call);
        _readyTicks = 0;
    }
    // colours are being made: Matugen, or a still frame taken from a video wallpaper for it
    function _making() {
        if (Matugen.isRunning) return true;
        const engines = Wallpaper.engines || {};
        for (const k in engines) if (engines[k] && engines[k].makingColors === true) return true;
        return false;
    }
    function _ready() {
        if (_waitColors && !_colorsSeen && (_making() || Date.now() - _idleSince < 300)) return false;
        if (_waitWallpaper) {
            const engines = Wallpaper.engines || {};
            for (const k in engines) {
                const e = engines[k];
                if (e && e.mediaReady === false) return false;
            }
        }
        // apps that follow the theme get their colours after Matugen
        if (AppTheming.enabledIds.length > 0 && (Matugen.isRunning || AppTheming.busy)) return false;
        return true;
    }
    function _startSweep() {
        let far = 1;
        const ox = originX, oy = originY;
        for (const s of Quickshell.screens) {
            const xs = [s.x, s.x + s.width], ys = [s.y, s.y + s.height];
            for (const x of xs) for (const y of ys) far = Math.max(far, Math.hypot(x - ox, y - oy));
        }
        maxRadius = far + 28;
        radius = 0;
        phase = "sweeping";
        sweepAnim.restart();
    }
    function _finish() {
        sweepAnim.stop();
        captureTimeout.stop();
        guardTimer.stop();
        phase = "idle";
        radius = 0;
        _waitColors = false;
        _waitWallpaper = false;
        _colorsSeen = false;
        _useMarkWhenReady = false;
        _captured = ({});
        const left = _actions;
        _actions = [];
        left.forEach(_call);
    }
    function _pickOrigin() {
        if (_markAt > 0 && Date.now() - _markAt < 6000) {
            originX = _markX;          // -1 until markProc answers
            originY = _markY;
            _markAt = 0;
            if (originX < 0) _useMarkWhenReady = true;
            return;
        }
        _markAt = 0;
        originX = -1;
        originY = -1;
        cursorProc.running = false;
        cursorProc.running = true;
    }
    function _fallbackOrigin() {
        if (originX >= 0) return;
        const s = Quickshell.screens[0];
        originX = s ? s.x + s.width / 2 : 0;
        originY = s ? s.y + s.height / 2 : 0;
    }
    function _parse(text) {
        const p = String(text).trim().split(",");
        const x = parseFloat(p[0]), y = parseFloat(p[1]);
        return (p.length >= 2 && !isNaN(x) && !isNaN(y)) ? [x, y] : null;
    }

    Process {
        id: markProc
        command: ["hyprctl", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = root._parse(this.text);
                if (!p) return;
                root._markX = p[0];
                root._markY = p[1];
                if (root._useMarkWhenReady && root.busy) {
                    root._useMarkWhenReady = false;
                    root.originX = p[0];
                    root.originY = p[1];
                }
            }
        }
    }
    Process {
        id: cursorProc
        command: ["hyprctl", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = root._parse(this.text);
                if (p && root.busy) { root.originX = p[0]; root.originY = p[1]; }
            }
        }
    }

    // waiting / holding: check every frame whether the new look is ready (stops when idle)
    Timer {
        interval: 16
        repeat: true
        running: root.phase === "waiting" || root.phase === "holding"
        onTriggered: {
            if (root._making()) root._idleSince = Date.now();
            if (root.phase === "waiting") {
                // colours in, or nothing is making them any more (same colours as before)
                if (root._colorsSeen || Date.now() - root._idleSince >= 300) root._startCapture();
                return;
            }
            // two checks in a row ready: the new wallpaper has been drawn once under the picture
            root._readyTicks = root._ready() ? root._readyTicks + 1 : 0;
            if (root._readyTicks >= 2) { root._fallbackOrigin(); root._startSweep(); }
        }
    }
    // a picture that never comes (no screencopy): go on without it
    Timer {
        id: captureTimeout
        interval: 700
        onTriggered: root._beginHold()
    }
    // nothing may keep the screen covered: after 4 s it sweeps whatever is there; after 8 s it ends outright
    Timer {
        id: guardTimer
        interval: 4000
        onTriggered: {
            if (root.phase === "waiting") { root._startCapture(); restart(); return; }
            if (root.phase === "holding") { root._fallbackOrigin(); root._startSweep(); return; }
            if (root.phase === "capturing") { root._beginHold(); restart(); return; }
        }
    }

    NumberAnimation {
        id: sweepAnim
        target: root
        property: "radius"
        from: 0
        to: root.maxRadius
        duration: root.sweepMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.22, 0.0, 0.12, 1.0, 1.0, 1.0]
        onFinished: root._finish()
    }
}
