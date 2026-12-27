pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

Item {
    id: root

    signal wallpaperChanged(string screenName, string path, string transition)
    signal playbackChanged(string screenName, string state)
    signal wallpaperCleared(string screenName)

    // Lock screen → Select (Control's board page and the Settings window) opens Select Wallpaper for the lock screen:
    // while this is on, a pick there becomes the lock screen's background (lockscreen.backgroundMode "custom") and the
    // desktop and the theme stay as they are. Select turns it off when it closes.
    property bool pickForLock: false
    function openForLock() {
        pickForLock = true;
        Quickshell.execDetached(["bash", Caching.anserinDir + "/scripts/qs_manager.sh", "toggle", "wallpaper"]);
    }
    // From Control → Theme → Lock screen the Control Center stays open: Select comes up beside it in the main window
    // (Main.qml's lock picker) and a pick is sent back (lockPicked: the file, the card's place in the window, a picture
    // of it) for the page's swap, instead of Select setting it and closing everything.
    property bool lockPickInline: false
    signal lockPicked(string path, rect card, string picture)
    function openForLockHere() { pickForLock = true; lockPickInline = true; }
    function closeLockPicker() { lockPickInline = false; pickForLock = false; }
    function setLockBackground(path) {
        if (!path || !path.startsWith("/")) return;
        Config.updateJsonBulk({ "lockscreen.backgroundMode": "custom", "lockscreen.customBackground": path });
    }

    property var screenWallpapers: ({})
    property var screenWallpaperPaths: ({})
    property var engines: ({})
    property bool videoBridgeReady: false
    property string videoBridgeError: ""
    property var _posterMap: ({})
    property double _posterLastScanMs: 0

    FileView {
        id: posterIndexFile
        path: Caching.getCacheDir("wallpaper") + "/current_index.json"
        preload: false
        blockAllReads: true
        printErrors: false
    }

    function _refreshPosterMap() {
        const now = Date.now();
        if (now - root._posterLastScanMs < 2000) return;
        root._posterLastScanMs = now;
        try {
            posterIndexFile.reload();
            const raw = posterIndexFile.text();
            if (!raw) return;
            const items = JSON.parse(raw).items || [];
            const next = Object.assign({}, root._posterMap);
            for (let i = 0; i < items.length; i++) {
                const it = items[i];
                if (!it || !it.filePath) continue;
                const fp = String(it.filePath).trim();
                const pp = String(it.posterPath || "").trim();
                if (pp !== "") next[fp] = pp;
            }
            root._posterMap = next;
        } catch (e) {}
    }

    function registerPoster(videoPath, posterPath) {
        const vp = String(videoPath || "").replace(/^file:\/\//, "").trim();
        const pp = String(posterPath || "").replace(/^file:\/\//, "").trim();
        if (vp === "" || pp === "") return;
        if (root._posterMap[vp] === pp) return;
        const next = Object.assign({}, root._posterMap);
        next[vp] = pp;
        root._posterMap = next;
    }

    function registerPosters(entries) {
        if (!entries || entries.length === undefined) return;
        let next = null;
        for (let i = 0; i < entries.length; i++) {
            const it = entries[i];
            if (!it) continue;
            const vp = String(it.filePath || "").replace(/^file:\/\//, "").trim();
            const pp = String(it.posterPath || it.poster || "").replace(/^file:\/\//, "").trim();
            if (vp !== "" && pp !== "" && root._posterMap[vp] !== pp) {
                if (!next) next = Object.assign({}, root._posterMap);
                next[vp] = pp;
            }
        }
        if (next) root._posterMap = next;
    }

    function posterPathFor(videoPath) {
        const clean = String(videoPath || "").replace(/^file:\/\//, "").trim();
        if (clean === "") return "";
        if (root._posterMap[clean]) return String(root._posterMap[clean]);
        root._refreshPosterMap();
        return root._posterMap[clean] ? String(root._posterMap[clean]) : "";
    }

    function shuffle(screen) {
        if (shuffleProcess.running) return;
        const name = screen ? screen.name : "all";
        const directory = Config.getSetting("wallpaperDir", "") || Config.getSetting("wallpaper_dir", "") || Quickshell.env("WALLPAPER_DIR") || Quickshell.env("HOME") + "/Pictures/Wallpapers";
        shuffleProcess.screenName = name;
        shuffleProcess.command = ["python3", Caching.anserinDir + "/scripts/wallpaper/shuffle.py", directory, getWallpaperPath(name)];
        shuffleProcess.running = true;
    }
    Process {
        id: shuffleProcess
        property string screenName: "all"
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (path) root.setWallpaper(shuffleProcess.screenName, path, "");
            }
        }
        stderr: StdioCollector { onStreamFinished: { if (text.trim()) console.warn("Wallpaper shuffle: " + text.trim()); } }
    }

    function ensureVideoBridge() {
        if (!videoBridgeReady && !videoBridgeBuild.running) videoBridgeBuild.running = true;
    }
    Process {
        id: videoBridgeBuild
        command: ["python3", Caching.anserinDir + "/scripts/build-glass-video.py"]
        stderr: StdioCollector { id: videoBridgeErrors }
        onExited: code => {
            root.videoBridgeReady = code === 0;
            root.videoBridgeError = code === 0 ? "" : videoBridgeErrors.text.trim();
            if (code !== 0) console.warn("Glass video: " + root.videoBridgeError);
        }
    }

    function registerEngine(screenName, engine) {
        if (!screenName) return;
        let next = Object.assign({}, engines);
        next[screenName] = engine;
        engines = next;
    }
    function unregisterEngine(screenName, engine) {
        if (engines[screenName] !== engine) return;
        let next = Object.assign({}, engines);
        delete next[screenName];
        engines = next;
    }

    // The change runs under ThemeReveal: one circle brings in the new wallpaper and its colours together. With
    // Matugen colours from a picture, those are made first while the desktop stays as it is.
    function setWallpaper(screenName: string, path: string, transition: string): void {
        const emit = () => root.wallpaperChanged(screenName, path, transition || "");
        const clean = String(path || "").replace(/^file:\/\//, "").trim();
        if (clean === "") { emit(); return; }
        // already showing it: nothing to reveal
        const engines = Object.keys(root.engines).filter(k => screenName === "all" || k === screenName).map(k => root.engines[k]);
        if (engines.length > 0 && engines.every(e => e && e.currentWallpaperPath === clean)) { emit(); return; }
        const isVid = /\.(mp4|mkv|mov|webm)$/i.test(clean);
        const isAnserin = AnserinWallpapers.isAnserinPath(clean);
        const matugen = Matugen.isMatugenTheme();
        const vidPoster = isVid ? root.posterPathFor(clean) : "";
        const matugenSrc = isAnserin ? AnserinWallpapers.previewPathFor(clean) : (isVid ? vidPoster : clean);
        const hasImmediateColors = matugen && matugenSrc !== "";
        if (hasImmediateColors) Matugen.generate(matugenSrc);
        ThemeReveal.run(emit, { wallpaper: true, colors: matugen, deferred: hasImmediateColors });
    }

    function getWallpaper(screenName: string): string {
        if (!screenName || screenName === "") {
            let keys = Object.keys(root.screenWallpapers);
            return keys.length > 0 ? root.screenWallpapers[keys[0]] : "";
        }
        return root.screenWallpapers[screenName] || "";
    }

    function getWallpaperPath(screenName: string): string {
        if (!screenName || screenName === "") {
            let keys = Object.keys(root.screenWallpaperPaths);
            return keys.length > 0 ? root.screenWallpaperPaths[keys[0]] : "";
        }
        return root.screenWallpaperPaths[screenName] || "";
    }

    function setPlayback(screenName: string, state: string): void {
        root.playbackChanged(screenName, state);
    }

    function clearWallpaper(screenName: string): void {
        root.wallpaperCleared(screenName);
    }

    IpcHandler {
        target: "wallpaper"

        function setWallpaper(screenName: string, path: string, transition: string): void {
            root.setWallpaper(screenName, path, transition);
        }

        function getWallpaper(screenName: string): string {
            return root.getWallpaper(screenName);
        }

        function getWallpaperPath(screenName: string): string {
            return root.getWallpaperPath(screenName);
        }

        function setPlayback(screenName: string, state: string): void {
            root.setPlayback(screenName, state);
        }

        function clearWallpaper(screenName: string): void {
            root.clearWallpaper(screenName);
        }
    }
}
