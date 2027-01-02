import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import QtMultimedia
import "../../"

ShellRoot {
    id: globalRoot

    Variants {
        id: root
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: barWindow

                required property var modelData
                screen: modelData

                WlrLayershell.namespace: "wallpaper-bg"
                WlrLayershell.layer: WlrLayer.Background

                focusable: false
                exclusionMode: ExclusionMode.Ignore
                color: "#0a0a0f"

                anchors { top: true; bottom: true; left: true; right: true }

                readonly property string wpCacheDir: Caching.getCacheDir("wallpaper")
                readonly property string wpStatePath: wpCacheDir + "/current_" + barWindow.screen.name
                readonly property string wpCopyDir: wpCacheDir + "/copy_" + barWindow.screen.name
                readonly property string wpSnapshotPath: wpCacheDir + "/current_wallpaper.png"
                readonly property string wpMonitorSnapshotPath: wpCacheDir + "/current_wallpaper_" + barWindow.screen.name + ".png"

                property string currentWallpaperPath: ""
                property string originalFileName: ""
                property int activeLayer: 0
                property string pathA: ""
                property string posterA: ""
                property bool isVideoA: false
                property bool isAnserinA: false
                property string pathB: ""
                property string posterB: ""
                property bool isVideoB: false
                property bool isAnserinB: false
                property bool playbackPaused: false
                property int _fsRev: 0
                readonly property bool anserinPaused: {
                    void barWindow._fsRev;
                    if (barWindow.playbackPaused || Config.sessionLocked) return true;
                    if (ScreenEdges.fullscreen(barWindow.screen)) return true;
                    if (barWindow.screen) {
                        for (const ws of Hyprland.workspaces.values) {
                            if (ws && ws.active && ws.monitor && ws.monitor.name === barWindow.screen.name && ws.hasFullscreen) {
                                return true;
                            }
                        }
                    }
                    return false;
                }
                Connections {
                    target: Hyprland
                    function onRawEvent(ev) {
                        if (!ev) return;
                        const n = ev.name;
                        if (n === "fullscreen" || n === "workspace" || n === "workspacev2"
                                || n === "focusedmon" || n === "closewindow"
                                || n === "movewindow" || n === "movewindowv2") {
                            barWindow._fsRev++;
                        }
                    }
                }
                readonly property var videoSinkA: videoLoaderA.item ? videoLoaderA.item.videoSink : null
                readonly property var videoSinkB: videoLoaderB.item ? videoLoaderB.item.videoSink : null

                property int transitionDuration: 1000
                property real transitionProgress: 1.0
                property bool isPreloading: false
                property int activeTransitionType: 0
                property bool wipeIsVertical: false
                property int swipeDirection: 0
                property real transitionSeed: 0.0
                property real transitionOriginX: 0.5
                property real transitionOriginY: 0.5
                property bool isInitialLoad: true
                // the monitor's real scale (1.2 on a 1.2 monitor); Screen.devicePixelRatio is a whole number (2 there),
                // which decoded pictures at twice the screen's pixels
                readonly property real pixelScale: {
                    const m = Hyprland.monitorFor(barWindow.screen);
                    return m && m.scale > 0 ? m.scale : 1;
                }
                // ThemeReveal waits for these before its circle sweeps: the new wallpaper is actually rendered on GPU.
                // For live videos (Option 1A): cached poster backs VideoOutput (0% black flash), and we wait up to
                // ~300 ms for the first decoded video frame so fast videos open live immediately while heavy 4K videos
                // sweep cleanly onto the crisp poster and swap straight into live video once decoded.
                readonly property bool softwareGraphics: scene.GraphicsInfo.api === GraphicsInfo.Software
                property bool blackFallbackA: false
                property bool blackFallbackB: false
                property int _asciiProbeRetries: 0
                property string _asciiProbePath: ""
                property string _asciiProbeVerifiedPath: ""
                property int _asciiProbeLayer: -1

                onPathAChanged: { blackFallbackA = false; if (activeLayer === 0) { _resetAsciiProbe(); _scheduleAsciiProbe(900); } }
                onPathBChanged: { blackFallbackB = false; if (activeLayer === 1) { _resetAsciiProbe(); _scheduleAsciiProbe(900); } }
                onActiveLayerChanged: { _resetAsciiProbe(); _scheduleAsciiProbe(900); }
                onIsAnserinAChanged: if (!isAnserinA) blackFallbackA = false
                onIsAnserinBChanged: if (!isAnserinB) blackFallbackB = false
                onAnserinPausedChanged: if (!anserinPaused) _scheduleAsciiProbe(900)

                function _resetAsciiProbe() {
                    asciiProbeTimer.stop();
                    barWindow._asciiProbeRetries = 0;
                    barWindow._asciiProbeVerifiedPath = "";
                }

                function _scheduleAsciiProbe(delayMs) {
                    const isA = barWindow.activeLayer === 0;
                    const isAns = isA ? barWindow.isAnserinA : barWindow.isAnserinB;
                    const p = isA ? barWindow.pathA : barWindow.pathB;
                    const fb = isA ? barWindow.blackFallbackA : barWindow.blackFallbackB;
                    if (!isAns || p === "" || fb || barWindow.softwareGraphics || barWindow.anserinPaused) return;
                    if (typeof ThemeReveal !== "undefined" && ThemeReveal.covering) return;
                    if (barWindow._asciiProbeVerifiedPath === p) return;
                    const ldr = isA ? anserinLoaderA : anserinLoaderB;
                    if (ldr.status !== Loader.Ready || ldr.item === null) return;
                    asciiProbeTimer.interval = delayMs || 900;
                    asciiProbeTimer.restart();
                }

                Connections {
                    target: ThemeReveal
                    function onCoveringChanged() {
                        if (!ThemeReveal.covering) barWindow._scheduleAsciiProbe(900);
                    }
                }

                Timer {
                    id: asciiProbeTimer
                    interval: 900
                    repeat: false
                    onTriggered: {
                        const isA = barWindow.activeLayer === 0;
                        const isAns = isA ? barWindow.isAnserinA : barWindow.isAnserinB;
                        const targetPath = isA ? barWindow.pathA : barWindow.pathB;
                        const fb = isA ? barWindow.blackFallbackA : barWindow.blackFallbackB;
                        if (!isAns || targetPath === "" || fb || barWindow.softwareGraphics || barWindow.anserinPaused) return;
                        if (barWindow.transitionProgress < 1.0) { barWindow._scheduleAsciiProbe(700); return; }
                        if (typeof ThemeReveal !== "undefined" && ThemeReveal.covering) return;
                        if (barWindow._asciiProbeVerifiedPath === targetPath) return;
                        if (asciiProbeProc.running) { barWindow._scheduleAsciiProbe(500); return; }
                        const ldr = isA ? anserinLoaderA : anserinLoaderB;
                        if (ldr.status !== Loader.Ready || !ldr.item || !ldr.item.visible || ldr.item.width <= 16 || ldr.item.height <= 16) return;
                        if (ldr.item.shaderFailed === true) return;
                        const targetLayer = isA ? 0 : 1;
                        const safeMon = String(barWindow.screen ? barWindow.screen.name : "mon").replace(/[^A-Za-z0-9._-]/g, "_");
                        const ppmPath = Caching.getRunDir("tmp") + "/ascii_probe_" + safeMon + ".ppm";
                        barWindow._asciiProbePath = targetPath;
                        barWindow._asciiProbeLayer = targetLayer;
                        ldr.item.grabToImage(function(res) {
                            if (!res || barWindow.currentWallpaperPath !== targetPath) return;
                            if (!res.saveToFile(ppmPath)) return;
                            asciiProbeProc.ppmPath = ppmPath;
                            asciiProbeProc.running = false;
                            asciiProbeProc.running = true;
                        }, Qt.size(32, 18));
                    }
                }

                Process {
                    id: asciiProbeProc
                    running: false
                    property string ppmPath: ""
                    command: [
                        "python3", "-c",
                        "import os, sys\np = sys.argv[1]\ntry:\n    d = open(p, 'rb').read()\nfinally:\n    try: os.unlink(p)\n    except OSError: pass\ni, toks = 0, []\nwhile len(toks) < 4 and i < len(d):\n    while i < len(d) and d[i] in b' \\t\\r\\n': i += 1\n    if i < len(d) and d[i] == 35:\n        while i < len(d) and d[i] != 10: i += 1\n        continue\n    j = i\n    while j < len(d) and d[j] not in b' \\t\\r\\n': j += 1\n    toks.append(d[i:j]); i = j\nif i < len(d) and d[i] in b' \\t\\r\\n': i += 1\nbody = d[i:]\nprint(max(body) if (len(toks) == 4 and toks[0] == b'P6' and body) else -1)\n",
                        ppmPath
                    ]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            const layerPath = barWindow._asciiProbeLayer === 0 ? barWindow.pathA : barWindow.pathB;
                            if (barWindow.currentWallpaperPath !== barWindow._asciiProbePath || layerPath !== barWindow._asciiProbePath) return;
                            const maxVal = parseInt(this.text.trim(), 10);
                            if (isNaN(maxVal) || maxVal < 0) return;
                            if (maxVal > 2) {
                                barWindow._asciiProbeVerifiedPath = barWindow._asciiProbePath;
                                barWindow._asciiProbeRetries = 0;
                                return;
                            }
                            if (barWindow._asciiProbeRetries < 1) {
                                barWindow._asciiProbeRetries++;
                                barWindow._scheduleAsciiProbe(1200);
                            } else {
                                console.warn("WallpaperEngine: ASCII wallpaper rendered black frame (" + barWindow._asciiProbePath + ", api=" + scene.GraphicsInfo.api + ", maxRGB=" + maxVal + "); switching to preview fallback");
                                if (barWindow._asciiProbeLayer === 0) barWindow.blackFallbackA = true;
                                else if (barWindow._asciiProbeLayer === 1) barWindow.blackFallbackB = true;
                            }
                        }
                    }
                }
                readonly property bool mediaReady: {
                    if (barWindow.isPreloading || barWindow.transitionProgress < 1.0) return false;
                    const vid = barWindow.activeLayer === 0 ? barWindow.isVideoA : barWindow.isVideoB;
                    if (vid) {
                        const ldr = barWindow.activeLayer === 0 ? videoLoaderA : videoLoaderB;
                        if (ldr.status !== Loader.Ready || ldr.item === null) return false;
                        if (ldr.item.frameRendered === true) return true;
                        if (ldr.item.revealReady === true) {
                            const poster = barWindow.activeLayer === 0 ? barWindow.posterA : barWindow.posterB;
                            const img = barWindow.activeLayer === 0 ? imgA : imgB;
                            return poster === "" || img.status !== Image.Loading;
                        }
                        return false;
                    }
                    const ans = barWindow.activeLayer === 0 ? barWindow.isAnserinA : barWindow.isAnserinB;
                    if (ans) {
                        if (barWindow.softwareGraphics) {
                            const img = barWindow.activeLayer === 0 ? imgA : imgB;
                            return img.source.toString() === "" || img.status !== Image.Loading;
                        }
                        const ldr = barWindow.activeLayer === 0 ? anserinLoaderA : anserinLoaderB;
                        return ldr.status === Loader.Ready || ldr.status === Loader.Error;
                    }
                    const img = barWindow.activeLayer === 0 ? imgA : imgB;
                    return img.source.toString() === "" || img.status !== Image.Loading;
                }
                readonly property bool makingColors: videoSnapshotProcess.running

                Component.onCompleted: {
                    Wallpaper.registerEngine(screen ? screen.name : "", barWindow);
                    restorePoller.running = true;
                }
                Component.onDestruction: {
                    asciiProbeTimer.stop();
                    asciiProbeProc.running = false;
                    Wallpaper.unregisterEngine(screen ? screen.name : "", barWindow);
                }

                onCurrentWallpaperPathChanged: {
                    if (barWindow.screen && barWindow.screen.name) {
                        let map = Object.assign({}, Wallpaper.screenWallpaperPaths);
                        map[barWindow.screen.name] = currentWallpaperPath;
                        Wallpaper.screenWallpaperPaths = map;
                    }
                }

                onOriginalFileNameChanged: {
                    if (barWindow.screen && barWindow.screen.name) {
                        let map = Object.assign({}, Wallpaper.screenWallpapers);
                        map[barWindow.screen.name] = originalFileName;
                        Wallpaper.screenWallpapers = map;
                    }
                }

                Connections {
                    target: Wallpaper

                    function onWallpaperChanged(screenName, path, transition) {
                        if (screenName === "all" || screenName === barWindow.screen.name)
                            barWindow.changeWallpaper(path, transition);
                    }

                    function onPlaybackChanged(screenName, state) {
                        if (screenName === "all" || screenName === barWindow.screen.name) {
                            if (state === "pause") {
                                barWindow.playbackPaused = true;
                                barWindow.stopA();
                                barWindow.stopB();
                            } else if (state === "play") {
                                barWindow.playbackPaused = false;
                                if (barWindow.activeLayer === 0 && barWindow.isVideoA) barWindow.playA();
                                if (barWindow.activeLayer === 1 && barWindow.isVideoB) barWindow.playB();
                            }
                        }
                    }

                    function onWallpaperCleared(screenName) {
                        if (screenName === "all" || screenName === barWindow.screen.name) {
                            barWindow.currentWallpaperPath = "";
                            barWindow.pathA = "";
                            barWindow.posterA = "";
                            barWindow.pathB = "";
                            barWindow.posterB = "";
                            barWindow.isVideoA = false;
                            barWindow.isAnserinA = false;
                            barWindow.blackFallbackA = false;
                            barWindow.isVideoB = false;
                            barWindow.isAnserinB = false;
                            barWindow.blackFallbackB = false;
                            barWindow._resetAsciiProbe();
                            barWindow.originalFileName = "";
                            barWindow.stopA();
                            barWindow.stopB();
                            Quickshell.execDetached(["bash", "-c", "rm -f '" + barWindow.wpStatePath + "' '" + barWindow.wpStatePath + "_name'"]);
                        }
                    }
                }

                Process {
                    id: restorePoller
                    running: false
                    command: [
                        "bash", "-c",
                        "F1='" + barWindow.wpStatePath + "'; F2='" + barWindow.wpStatePath + "_name'; [ -f \"$F1\" ] && cat \"$F1\" || true; echo '---SPLIT---'; [ -f \"$F2\" ] && cat \"$F2\" || true"
                    ]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            let parts = this.text.split("---SPLIT---");
                            let savedPath = parts[0] ? parts[0].trim() : "";
                            let savedName = parts[1] ? parts[1].trim() : "";
                            if (savedPath !== "") {
                                barWindow.originalFileName = savedName;
                                barWindow._loadNew(savedPath, false);
                                if (barWindow.isVideo(savedPath)) {
                                    const vidPoster = Wallpaper.posterPathFor(savedPath);
                                    if (vidPoster !== "") {
                                        Quickshell.execDetached(["bash", "-c",
                                            "[ -f \"$1\" ] && cp -f \"$1\" \"$2.tmp.$$\" && mv -f \"$2.tmp.$$\" \"$2\" && cp -f \"$2\" \"$3.tmp.$$\" && mv -f \"$3.tmp.$$\" \"$3\"",
                                            "_", vidPoster, barWindow.wpSnapshotPath, barWindow.wpMonitorSnapshotPath
                                        ]);
                                    } else {
                                        videoSnapshotProcess.targetPath = savedPath;
                                        videoSnapshotProcess.running = false;
                                        videoSnapshotProcess.running = true;
                                    }
                                }
                                if (savedName !== "") {
                                    let histFile = barWindow.wpCacheDir + "/history.txt";
                                    Quickshell.execDetached(["bash", "-c",
                                        "HIST=\"$1\"; if [ -f \"$HIST\" ]; then if [ \"$(head -n 1 \"$HIST\" 2>/dev/null)\" != \"$2\" ]; then grep -v -F -x \"$2\" \"$HIST\" > \"$HIST.tmp\" 2>/dev/null || true; printf '%s\n' \"$2\" | cat - \"$HIST.tmp\" > \"$HIST\"; rm -f \"$HIST.tmp\"; fi; else printf '%s\n' \"$2\" > \"$HIST\"; fi",
                                        "_", histFile, savedName
                                    ]);
                                }
                            } else {
                                // nothing saved for this screen yet (new install): use one of Anserin's own
                                defaultWallpaperProcess.running = true;
                            }
                        }
                    }
                }

                Process {
                    id: defaultWallpaperProcess
                    running: false
                    command: ["bash", Caching.anserinDir + "/scripts/wallpaper/default-wallpaper.sh",
                        Config.getSetting("wallpaperDir", "") || Config.getSetting("wallpaper_dir", "")
                            || Quickshell.env("WALLPAPER_DIR") || (Quickshell.env("HOME") + "/Pictures/Wallpapers"),
                        Caching.anserinDir + "/assets/wallpapers"]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            let path = this.text.trim();
                            if (path !== "" && barWindow.currentWallpaperPath === "") barWindow.changeWallpaper(path, "fade");
                        }
                    }
                }

                // Fast single-frame snapshot for Matugen + WallpaperBlur fallback (scaled <=1600px for instant decode)
                Process {
                    id: videoSnapshotProcess
                    running: false
                    property string targetPath: ""
                    command: [
                        "bash", "-c",
                        "ffmpeg -y -hide_banner -loglevel error -ss 00:00:01 -i \"$1\" -frames:v 1 -vf \"scale='min(1600,iw)':-2\" -q:v 2 \"$2\" 2>/dev/null || ffmpeg -y -hide_banner -loglevel error -i \"$1\" -frames:v 1 -vf \"scale='min(1600,iw)':-2\" -q:v 2 \"$2\" 2>/dev/null; cp -f \"$2\" \"$3\" 2>/dev/null || true",
                        "_",
                        targetPath,
                        barWindow.wpSnapshotPath,
                        barWindow.wpMonitorSnapshotPath
                    ]
                    onExited: exitCode => {
                        if (exitCode === 0 && typeof Matugen !== "undefined" && typeof Matugen.generate === "function") {
                            Matugen.generate(barWindow.wpSnapshotPath, "", "", true);
                        }
                    }
                }

                function isVideo(p) {
                    let lp = p.toLowerCase();
                    return lp.endsWith(".mp4") || lp.endsWith(".mkv") ||
                           lp.endsWith(".mov") || lp.endsWith(".webm");
                }

                function isAnserin(p) {
                    return AnserinWallpapers.isAnserinPath(p);
                }

                function isSupportedMedia(p) {
                    if (!p) return false;
                    let lp = p.toLowerCase();
                    return lp.endsWith(".jpg") || lp.endsWith(".jpeg") || lp.endsWith(".png") ||
                           lp.endsWith(".webp") || lp.endsWith(".gif") || lp.endsWith(".bmp") ||
                           lp.endsWith(".avif") || barWindow.isVideo(p) || barWindow.isAnserin(p);
                }

                function playA() {
                    if (videoLoaderA.item && typeof videoLoaderA.item.play === "function") {
                        videoLoaderA.item.play();
                    }
                }

                function stopA() {
                    if (videoLoaderA.item && typeof videoLoaderA.item.stop === "function") {
                        videoLoaderA.item.stop();
                    }
                }

                function playB() {
                    if (videoLoaderB.item && typeof videoLoaderB.item.play === "function") {
                        videoLoaderB.item.play();
                    }
                }

                function stopB() {
                    if (videoLoaderB.item && typeof videoLoaderB.item.stop === "function") {
                        videoLoaderB.item.stop();
                    }
                }

                function _cleanupInactiveLayer() {
                    if (barWindow.activeLayer === 0) {
                        barWindow.stopB();
                        barWindow.pathB = "";
                        barWindow.posterB = "";
                        barWindow.isVideoB = false;
                        barWindow.isAnserinB = false;
                    } else {
                        barWindow.stopA();
                        barWindow.pathA = "";
                        barWindow.posterA = "";
                        barWindow.isVideoA = false;
                        barWindow.isAnserinA = false;
                    }
                }

                function triggerTransition() {
                    barWindow.isPreloading = false;
                    if (ThemeReveal.covering) {
                        transitionAnim.stop();
                        barWindow.transitionProgress = 1.0;
                        barWindow._cleanupInactiveLayer();
                        return;
                    }
                    transitionAnim.restart();
                }

                function _loadNew(path, force) {
                    if (!path) return;
                    if (!force && path === barWindow.currentWallpaperPath) return;

                    let cleanPath = String(path).trim();
                    let vid = barWindow.isVideo(cleanPath);
                    let ans = barWindow.isAnserin(cleanPath);
                    let vidPoster = vid ? Wallpaper.posterPathFor(cleanPath) : "";

                    let slash = cleanPath.lastIndexOf("/");
                    let filename = cleanPath.substring(slash + 1);
                    if (!filename.startsWith("wallpaper.")) {
                        barWindow.originalFileName = filename;
                    }

                    if (barWindow.isInitialLoad) {
                        barWindow.isInitialLoad = false;
                        barWindow.transitionProgress = 1.0;
                        barWindow.isPreloading = false;
                        if (barWindow.activeLayer === 1) {
                            barWindow.pathA = cleanPath;
                            barWindow.posterA = vidPoster;
                            barWindow.isVideoA = vid;
                            barWindow.isAnserinA = ans;
                            barWindow.activeLayer = 0;
                            if (vid) barWindow.playA();
                        } else {
                            barWindow.pathB = cleanPath;
                            barWindow.posterB = vidPoster;
                            barWindow.isVideoB = vid;
                            barWindow.isAnserinB = ans;
                            barWindow.activeLayer = 1;
                            if (vid) barWindow.playB();
                        }
                        barWindow.currentWallpaperPath = cleanPath;
                        return;
                    }

                    transitionAnim.stop();
                    barWindow.transitionProgress = 0.0;
                    barWindow.isPreloading = true;

                    if (barWindow.activeLayer === 1) {
                        barWindow.pathA = cleanPath;
                        barWindow.posterA = vidPoster;
                        barWindow.isVideoA = vid;
                        barWindow.isAnserinA = ans;
                        barWindow.activeLayer = 0;
                        if (vid) {
                            barWindow.playA();
                            if (ThemeReveal.covering) barWindow.triggerTransition();
                        } else {
                            barWindow.triggerTransition();
                        }
                    } else {
                        barWindow.pathB = cleanPath;
                        barWindow.posterB = vidPoster;
                        barWindow.isVideoB = vid;
                        barWindow.isAnserinB = ans;
                        barWindow.activeLayer = 1;
                        if (vid) {
                            barWindow.playB();
                            if (ThemeReveal.covering) barWindow.triggerTransition();
                        } else {
                            barWindow.triggerTransition();
                        }
                    }

                    barWindow.currentWallpaperPath = cleanPath;
                }

                function changeWallpaper(path, ttype) {
                    if (!path) return;

                    barWindow.isInitialLoad = false;

                    // ThemeReveal's circle is the transition now: under its still picture the switch is instant;
                    // outside a reveal (first wallpaper on a new install) a short fade
                    barWindow.activeTransitionType = 0;
                    barWindow.transitionDuration = ThemeReveal.covering ? 1 : 600;
                    barWindow.transitionOriginX = 0.5;
                    barWindow.transitionOriginY = 0.5;

                    let cleanPath = String(path).trim();
                    let slash = cleanPath.lastIndexOf("/");
                    let origName = cleanPath.substring(slash + 1);
                    let dot = cleanPath.lastIndexOf(".");
                    let ext = (dot !== -1 && dot > slash) ? cleanPath.substring(dot) : "";
                    let dest = wpCopyDir + "/wallpaper" + ext;
                    let histFile = wpCacheDir + "/history.txt";
                    let vid = barWindow.isVideo(cleanPath);
                    let ans = barWindow.isAnserin(cleanPath);
                    let vidPoster = vid ? Wallpaper.posterPathFor(cleanPath) : "";
                    let snapSrc = ans ? AnserinWallpapers.previewPathFor(cleanPath) : (vid ? vidPoster : cleanPath);
                    let snapshotPath = barWindow.wpSnapshotPath;
                    let monSnapshotPath = barWindow.wpMonitorSnapshotPath;
                    Quickshell.execDetached(["bash", "-c",
                        "mkdir -p \"$1\""
                        + " && printf '%s' \"$2\" > \"$3\""
                        + " && printf '%s' \"$4\" > \"${3}_name\""
                        + " && { [ \"$9\" = \"1\" ] || [ ! -f \"$2\" ] || cp -f \"$2\" \"$5\"; }"
                        + " && { [ -z \"${10}\" ] || [ ! -f \"${10}\" ] || { cp -f \"${10}\" \"$6.tmp.$$\" && mv -f \"$6.tmp.$$\" \"$6\" && cp -f \"$6\" \"$7.tmp.$$\" && mv -f \"$7.tmp.$$\" \"$7\"; }; }"
                        + " && ( HIST=\"$8\"; if [ -f \"$HIST\" ]; then grep -v -F -x \"$4\" \"$HIST\" > \"$HIST.tmp\" 2>/dev/null || true; printf '%s\n' \"$4\" | cat - \"$HIST.tmp\" > \"$HIST\"; rm -f \"$HIST.tmp\"; else printf '%s\n' \"$4\" > \"$HIST\"; fi )",
                        "_",
                        wpCopyDir,
                        cleanPath,
                        wpStatePath,
                        origName,
                        dest,
                        snapshotPath,
                        monSnapshotPath,
                        histFile,
                        vid ? "1" : "",
                        snapSrc
                    ]);

                    if (vid && vidPoster === "") {
                        // Fallback for unindexed external video without cached poster
                        videoSnapshotProcess.targetPath = cleanPath;
                        videoSnapshotProcess.running = false;
                        videoSnapshotProcess.running = true;
                    } else {
                        videoSnapshotProcess.running = false;
                        if (snapSrc !== "" && !ThemeReveal.covering) {
                            // Outside ThemeReveal (e.g. direct IPC): still generate Matugen colours.
                            // Under ThemeReveal.covering, Wallpaper.setWallpaper already triggered Matugen.generate once;
                            // skipping the duplicate call avoids a second synchronous 112 KB JSON parse on the GUI thread.
                            if (typeof Matugen !== "undefined" && typeof Matugen.generate === "function") {
                                Matugen.generate(snapSrc);
                            }
                        }
                    }

                    barWindow._loadNew(cleanPath, true);
                }

                function handleDrop(drop) {
                    let raw = "";
                    if (drop.hasUrls && drop.urls.length > 0) {
                        raw = drop.urls[0].toString();
                    } else if (drop.hasText && drop.text.length > 0) {
                        let lines = drop.text.trim().split("\n");
                        raw = lines[0].trim();
                    }
                    if (!raw) return;

                    let cleanPath = decodeURIComponent(raw.replace(/^file:\/\//, "")).trim();
                    if (!barWindow.isSupportedMedia(cleanPath)) return;

                    ThemeReveal.markHere();
                    Wallpaper.setWallpaper(barWindow.screen.name, cleanPath, "");
                }

                NumberAnimation {
                    id: transitionAnim
                    target: barWindow
                    property: "transitionProgress"
                    from: 0.0
                    to: 1.0
                    duration: barWindow.transitionDuration
                    easing.type: Easing.InOutCubic

                    onFinished: {
                        barWindow._cleanupInactiveLayer();
                    }
                }

                Component {
                    id: videoLayerCompA
                    Item {
                        id: vidWrapA
                        anchors.fill: parent
                        property bool frameRendered: false
                        property bool revealReady: false
                        function _armTimers() {
                            presentDelayA.stop();
                            vidWrapA.frameRendered = false;
                            vidWrapA.revealReady = false;
                            if (playerA.source.toString() !== "") {
                                if (barWindow.posterA !== "") revealBudgetA.restart();
                                else revealBudgetA.stop();
                                fallbackReadyA.restart();
                            } else {
                                revealBudgetA.stop();
                                fallbackReadyA.stop();
                            }
                        }
                        Component.onCompleted: _armTimers()
                        function play() {
                            if (playerA.playbackState !== MediaPlayer.PlayingState) playerA.play();
                        }
                        function stop() {
                            presentDelayA.stop();
                            revealBudgetA.stop();
                            fallbackReadyA.stop();
                            playerA.stop();
                        }
                        function _checkReady() {
                            if (frameRendered) return;
                            const sink = videoOutputA.videoSink;
                            const hasSize = sink && sink.videoSize && sink.videoSize.width > 0 && sink.videoSize.height > 0;
                            if (hasSize && playerA.playbackState === MediaPlayer.PlayingState && playerA.position > 0) {
                                if (!presentDelayA.running) presentDelayA.restart();
                            }
                        }
                        readonly property var videoSink: videoOutputA.videoSink

                        Timer {
                            id: presentDelayA
                            interval: 32
                            repeat: false
                            onTriggered: {
                                revealBudgetA.stop();
                                fallbackReadyA.stop();
                                vidWrapA.frameRendered = true;
                                vidWrapA.revealReady = true;
                                if (barWindow.isPreloading && barWindow.activeLayer === 0) barWindow.triggerTransition();
                            }
                        }

                        // Option 1A: when backed by cached poster, allow ThemeReveal to sweep after 300 ms
                        // even if a heavy 4K video is still warming up (poster shows with 0% black flash).
                        Timer {
                            id: revealBudgetA
                            interval: 300
                            repeat: false
                            onTriggered: {
                                vidWrapA.revealReady = true;
                                if (barWindow.isPreloading && barWindow.activeLayer === 0) barWindow.triggerTransition();
                            }
                        }

                        Timer {
                            id: fallbackReadyA
                            interval: 1800
                            repeat: false
                            onTriggered: {
                                vidWrapA.frameRendered = true;
                                vidWrapA.revealReady = true;
                                if (barWindow.isPreloading && barWindow.activeLayer === 0) barWindow.triggerTransition();
                            }
                        }

                        Connections {
                            target: videoOutputA.videoSink
                            function onVideoSizeChanged() { vidWrapA._checkReady(); }
                        }

                        MediaPlayer {
                            id: playerA
                            objectName: "wallpaper-player-a"
                            source: barWindow.isVideoA && barWindow.pathA ? "file://" + barWindow.pathA : ""
                            videoOutput: videoOutputA
                            loops: MediaPlayer.Infinite
                            onSourceChanged: vidWrapA._armTimers()
                            onPlaybackStateChanged: vidWrapA._checkReady()
                            onPositionChanged: (pos) => { if (pos > 0) vidWrapA._checkReady(); }
                            onMediaStatusChanged: {
                                if ((mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia) && barWindow.activeLayer === 0 && barWindow.isVideoA && !barWindow.playbackPaused) {
                                    vidWrapA.play();
                                }
                            }
                        }

                        VideoOutput {
                            id: videoOutputA
                            anchors.fill: parent
                            fillMode: VideoOutput.PreserveAspectCrop
                            opacity: vidWrapA.frameRendered ? 1.0 : 0.001
                        }
                    }
                }

                Component {
                    id: videoLayerCompB
                    Item {
                        id: vidWrapB
                        anchors.fill: parent
                        property bool frameRendered: false
                        property bool revealReady: false
                        function _armTimers() {
                            presentDelayB.stop();
                            vidWrapB.frameRendered = false;
                            vidWrapB.revealReady = false;
                            if (playerB.source.toString() !== "") {
                                if (barWindow.posterB !== "") revealBudgetB.restart();
                                else revealBudgetB.stop();
                                fallbackReadyB.restart();
                            } else {
                                revealBudgetB.stop();
                                fallbackReadyB.stop();
                            }
                        }
                        Component.onCompleted: _armTimers()
                        function play() {
                            if (playerB.playbackState !== MediaPlayer.PlayingState) playerB.play();
                        }
                        function stop() {
                            presentDelayB.stop();
                            revealBudgetB.stop();
                            fallbackReadyB.stop();
                            playerB.stop();
                        }
                        function _checkReady() {
                            if (frameRendered) return;
                            const sink = videoOutputB.videoSink;
                            const hasSize = sink && sink.videoSize && sink.videoSize.width > 0 && sink.videoSize.height > 0;
                            if (hasSize && playerB.playbackState === MediaPlayer.PlayingState && playerB.position > 0) {
                                if (!presentDelayB.running) presentDelayB.restart();
                            }
                        }
                        readonly property var videoSink: videoOutputB.videoSink

                        Timer {
                            id: presentDelayB
                            interval: 32
                            repeat: false
                            onTriggered: {
                                revealBudgetB.stop();
                                fallbackReadyB.stop();
                                vidWrapB.frameRendered = true;
                                vidWrapB.revealReady = true;
                                if (barWindow.isPreloading && barWindow.activeLayer === 1) barWindow.triggerTransition();
                            }
                        }

                        Timer {
                            id: revealBudgetB
                            interval: 300
                            repeat: false
                            onTriggered: {
                                vidWrapB.revealReady = true;
                                if (barWindow.isPreloading && barWindow.activeLayer === 1) barWindow.triggerTransition();
                            }
                        }

                        Timer {
                            id: fallbackReadyB
                            interval: 1800
                            repeat: false
                            onTriggered: {
                                vidWrapB.frameRendered = true;
                                vidWrapB.revealReady = true;
                                if (barWindow.isPreloading && barWindow.activeLayer === 1) barWindow.triggerTransition();
                            }
                        }

                        Connections {
                            target: videoOutputB.videoSink
                            function onVideoSizeChanged() { vidWrapB._checkReady(); }
                        }

                        MediaPlayer {
                            id: playerB
                            objectName: "wallpaper-player-b"
                            source: barWindow.isVideoB && barWindow.pathB ? "file://" + barWindow.pathB : ""
                            videoOutput: videoOutputB
                            loops: MediaPlayer.Infinite
                            onSourceChanged: vidWrapB._armTimers()
                            onPlaybackStateChanged: vidWrapB._checkReady()
                            onPositionChanged: (pos) => { if (pos > 0) vidWrapB._checkReady(); }
                            onMediaStatusChanged: {
                                if ((mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia) && barWindow.activeLayer === 1 && barWindow.isVideoB && !barWindow.playbackPaused) {
                                    vidWrapB.play();
                                }
                            }
                        }

                        VideoOutput {
                            id: videoOutputB
                            anchors.fill: parent
                            fillMode: VideoOutput.PreserveAspectCrop
                            opacity: vidWrapB.frameRendered ? 1.0 : 0.001
                        }
                    }
                }

                Item {
                    id: scene
                    anchors.fill: parent
                    clip: true

                    Item {
                        id: layerA
                        width: parent.width
                        height: parent.height

                        readonly property bool isIncoming: barWindow.activeLayer === 0
                        readonly property real p: barWindow.transitionProgress

                        z: isIncoming ? 2 : 1
                        visible: isIncoming || p < 1.0

                        opacity: {
                            if (barWindow.isPreloading && isIncoming) return 0.0;
                            return isIncoming ? p : 1.0 - p;
                        }

                        readonly property bool showPosterA: barWindow.isVideoA && barWindow.posterA !== "" && !(videoLoaderA.item && videoLoaderA.item.frameRendered)
                        readonly property bool anserinFallbackA: barWindow.isAnserinA && (barWindow.softwareGraphics || barWindow.blackFallbackA || anserinLoaderA.status === Loader.Error || (anserinLoaderA.item !== null && anserinLoaderA.item.shaderFailed === true))
                        onAnserinFallbackAChanged: {
                            if (anserinFallbackA && barWindow.softwareGraphics) {
                                console.warn("WallpaperEngine: software graphics backend detected; falling back to preview for:", barWindow.pathA);
                            }
                        }

                        Image {
                            id: imgA
                            anchors.fill: parent
                            source: {
                                if (barWindow.isAnserinA) {
                                    if (!layerA.anserinFallbackA) return "";
                                    const prev = AnserinWallpapers.previewPathFor(barWindow.pathA);
                                    return prev !== "" ? "file://" + prev : "";
                                }
                                if (barWindow.isVideoA) return barWindow.posterA !== "" ? "file://" + barWindow.posterA : "";
                                return barWindow.pathA ? "file://" + barWindow.pathA : "";
                            }
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            visible: (!barWindow.isVideoA && !barWindow.isAnserinA && barWindow.pathA !== "") || layerA.showPosterA || layerA.anserinFallbackA
                            cache: true
                            sourceSize.width: (barWindow.isVideoA || barWindow.isAnserinA) ? 0 : (parent.width > 0 ? Math.ceil(parent.width * barWindow.pixelScale) : 0)
                            sourceSize.height: (barWindow.isVideoA || barWindow.isAnserinA) ? 0 : (parent.height > 0 ? Math.ceil(parent.height * barWindow.pixelScale) : 0)
                        }

                        Loader {
                            id: videoLoaderA
                            anchors.fill: parent
                            active: barWindow.isVideoA && barWindow.pathA !== ""
                            asynchronous: false
                            sourceComponent: videoLayerCompA
                            visible: barWindow.isVideoA
                            onLoaded: {
                                if (item && barWindow.activeLayer === 0 && barWindow.isVideoA && !barWindow.playbackPaused) {
                                    item.play();
                                }
                            }
                        }

                        Loader {
                            id: anserinLoaderA
                            anchors.fill: parent
                            active: barWindow.isAnserinA && barWindow.pathA !== "" && !barWindow.softwareGraphics && !barWindow.blackFallbackA
                            visible: barWindow.isAnserinA && !layerA.anserinFallbackA
                            source: {
                                if (!active) return "";
                                const eng = AnserinWallpapers.engineFor(barWindow.pathA);
                                if (eng === "ascii-scorpion") return Qt.resolvedUrl("AsciiScorpionWallpaper.qml");
                                if (eng === "ascii-blackhole") return Qt.resolvedUrl("AsciiBlackHoleWallpaper.qml");
                                if (eng === "ascii-koipond") return Qt.resolvedUrl("AsciiKoiPondWallpaper.qml");
                                if (eng === "ascii-waterfall") return Qt.resolvedUrl("AsciiWaterfallWallpaper.qml");
                                if (eng === "ascii-spider") return Qt.resolvedUrl("AsciiSpiderWallpaper.qml");
                                return Qt.resolvedUrl("AsciiEyeWallpaper.qml");
                            }
                            onStatusChanged: {
                                if (status === Loader.Error) {
                                    console.warn("WallpaperEngine: failed to load Anserin wallpaper:", source, barWindow.pathA);
                                }
                            }
                            onLoaded: {
                                if (!item) return;
                                item.screen = barWindow.screen;
                                item.wallpaperId = Qt.binding(() => AnserinWallpapers.idFor(barWindow.pathA));
                                item.pixelScale = Qt.binding(() => barWindow.pixelScale);
                                item.active = Qt.binding(() => barWindow.isAnserinA && !barWindow.anserinPaused && (barWindow.activeLayer === 0 || barWindow.transitionProgress < 1.0));
                                barWindow._scheduleAsciiProbe(900);
                            }
                        }
                    }

                    Item {
                        id: layerB
                        width: parent.width
                        height: parent.height

                        readonly property bool isIncoming: barWindow.activeLayer === 1
                        readonly property real p: barWindow.transitionProgress

                        z: isIncoming ? 2 : 1
                        visible: isIncoming || p < 1.0

                        opacity: {
                            if (barWindow.isPreloading && isIncoming) return 0.0;
                            return isIncoming ? p : 1.0 - p;
                        }

                        readonly property bool showPosterB: barWindow.isVideoB && barWindow.posterB !== "" && !(videoLoaderB.item && videoLoaderB.item.frameRendered)
                        readonly property bool anserinFallbackB: barWindow.isAnserinB && (barWindow.softwareGraphics || barWindow.blackFallbackB || anserinLoaderB.status === Loader.Error || (anserinLoaderB.item !== null && anserinLoaderB.item.shaderFailed === true))
                        onAnserinFallbackBChanged: {
                            if (anserinFallbackB && barWindow.softwareGraphics) {
                                console.warn("WallpaperEngine: software graphics backend detected; falling back to preview for:", barWindow.pathB);
                            }
                        }

                        Image {
                            id: imgB
                            anchors.fill: parent
                            source: {
                                if (barWindow.isAnserinB) {
                                    if (!layerB.anserinFallbackB) return "";
                                    const prev = AnserinWallpapers.previewPathFor(barWindow.pathB);
                                    return prev !== "" ? "file://" + prev : "";
                                }
                                if (barWindow.isVideoB) return barWindow.posterB !== "" ? "file://" + barWindow.posterB : "";
                                return barWindow.pathB ? "file://" + barWindow.pathB : "";
                            }
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            visible: (!barWindow.isVideoB && !barWindow.isAnserinB && barWindow.pathB !== "") || layerB.showPosterB || layerB.anserinFallbackB
                            cache: true
                            sourceSize.width: (barWindow.isVideoB || barWindow.isAnserinB) ? 0 : (parent.width > 0 ? Math.ceil(parent.width * barWindow.pixelScale) : 0)
                            sourceSize.height: (barWindow.isVideoB || barWindow.isAnserinB) ? 0 : (parent.height > 0 ? Math.ceil(parent.height * barWindow.pixelScale) : 0)
                        }

                        Loader {
                            id: videoLoaderB
                            anchors.fill: parent
                            active: barWindow.isVideoB && barWindow.pathB !== ""
                            asynchronous: false
                            sourceComponent: videoLayerCompB
                            visible: barWindow.isVideoB
                            onLoaded: {
                                if (item && barWindow.activeLayer === 1 && barWindow.isVideoB && !barWindow.playbackPaused) {
                                    item.play();
                                }
                            }
                        }

                        Loader {
                            id: anserinLoaderB
                            anchors.fill: parent
                            active: barWindow.isAnserinB && barWindow.pathB !== "" && !barWindow.softwareGraphics && !barWindow.blackFallbackB
                            visible: barWindow.isAnserinB && !layerB.anserinFallbackB
                            source: {
                                if (!active) return "";
                                const eng = AnserinWallpapers.engineFor(barWindow.pathB);
                                if (eng === "ascii-scorpion") return Qt.resolvedUrl("AsciiScorpionWallpaper.qml");
                                if (eng === "ascii-blackhole") return Qt.resolvedUrl("AsciiBlackHoleWallpaper.qml");
                                if (eng === "ascii-koipond") return Qt.resolvedUrl("AsciiKoiPondWallpaper.qml");
                                if (eng === "ascii-waterfall") return Qt.resolvedUrl("AsciiWaterfallWallpaper.qml");
                                if (eng === "ascii-spider") return Qt.resolvedUrl("AsciiSpiderWallpaper.qml");
                                return Qt.resolvedUrl("AsciiEyeWallpaper.qml");
                            }
                            onStatusChanged: {
                                if (status === Loader.Error) {
                                    console.warn("WallpaperEngine: failed to load Anserin wallpaper:", source, barWindow.pathB);
                                }
                            }
                            onLoaded: {
                                if (!item) return;
                                item.screen = barWindow.screen;
                                item.wallpaperId = Qt.binding(() => AnserinWallpapers.idFor(barWindow.pathB));
                                item.pixelScale = Qt.binding(() => barWindow.pixelScale);
                                item.active = Qt.binding(() => barWindow.isAnserinB && !barWindow.anserinPaused && (barWindow.activeLayer === 1 || barWindow.transitionProgress < 1.0));
                                barWindow._scheduleAsciiProbe(900);
                            }
                        }
                    }

                }

                DropArea {
                    anchors.fill: parent

                    onEntered: drag => {
                        if (drag.hasUrls || drag.hasText) {
                            if (typeof drag.acceptProposedAction === "function") {
                                drag.acceptProposedAction();
                            } else if (typeof drag.accept === "function") {
                                drag.accept();
                            }
                            drag.accepted = true;
                        }
                    }

                    onDropped: drop => {
                        barWindow.handleDrop(drop);
                        if (typeof drop.acceptProposedAction === "function") {
                            drop.acceptProposedAction();
                        } else if (typeof drop.accept === "function") {
                            drop.accept();
                        }
                        drop.accepted = true;
                    }

                    MouseArea {
                        id: desktopMouse
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton | Qt.LeftButton

                        // the box being drawn, above the windows; it takes no input and exists only while drawing
                        LazyLoader {
                            active: desktopMouse.drawing
                            PanelWindow {
                                screen: barWindow.screen
                                WlrLayershell.namespace: "anserin-infterm-box"
                                WlrLayershell.layer: WlrLayer.Overlay
                                exclusionMode: ExclusionMode.Ignore
                                focusable: false
                                color: "transparent"
                                anchors { top: true; bottom: true; left: true; right: true }
                                mask: Region {}
                                Rectangle {
                                    x: desktopMouse.drawBox.x; y: desktopMouse.drawBox.y
                                    width: desktopMouse.drawBox.width; height: desktopMouse.drawBox.height
                                    radius: ThemeBackend.clampedBorderRadius
                                    color: Qt.alpha(ThemeBackend.overlay0, 0.18)
                                    border.width: 2
                                    border.color: Qt.alpha(ThemeBackend.overlay1, 0.75)
                                }
                            }
                        }
                        property point pressPoint: Qt.point(0, 0)
                        property point lastPoint: Qt.point(0, 0)
                        property bool panning: false
                        property bool panAllowed: false
                        property bool anserinHeld: false
                        // inf desktop: a box drawn with the right button opens a terminal of that size (drawn on an overlay)
                        property bool drawAllowed: false
                        property bool drawing: false
                        property bool drew: false
                        property rect drawBox: Qt.rect(0, 0, 0, 0)
                        property real scrollRemainder: 0
                        onWheel: wheel => {
                            // inf desktop: C++ plugin owns wheel zoom; suppress Scrollable Tiling wheel here
                            if (TerminalAppearance.infiniteActive) {
                                wheel.accepted = true;
                                return;
                            }
                            if (!TerminalAppearance.scrollableEnabled) {
                                scrollRemainder = 0;
                                wheel.accepted = false;
                                return;
                            }
                            scrollRemainder += wheel.angleDelta.y || wheel.angleDelta.x;
                            if (Math.abs(scrollRemainder) >= 120) {
                                TerminalAppearance.scrollPage(scrollRemainder < 0 ? 1 : -1, barWindow.screen.name);
                                scrollRemainder = 0;
                            }
                            wheel.accepted = true;
                        }
                        onPressed: mouse => {
                            pressPoint = lastPoint = Qt.point(mouse.x, mouse.y);
                            panning = false;
                            drew = false;
                            // When the native C++ inf-zoom plugin is active, it owns canvas pan/drag and right-drag spawn;
                            // keep only normal right-click menu on the empty desktop at 100%.
                            const useNativeZoom = !TerminalAppearance.infMaintenance;
                            panAllowed = !useNativeZoom && mouse.button === Qt.LeftButton && TerminalAppearance.infiniteActive;
                            drawAllowed = !useNativeZoom && mouse.button === Qt.RightButton && TerminalAppearance.infiniteActive;
                            if (mouse.button === Qt.LeftButton && ((barWindow.activeLayer === 0 && barWindow.isAnserinA) || (barWindow.activeLayer === 1 && barWindow.isAnserinB))) {
                                anserinHeld = true;
                                AnserinWallpapers.triggerDesktopPress(barWindow.screen ? barWindow.screen.name : "", mouse.x, mouse.y);
                            } else {
                                anserinHeld = false;
                            }
                        }
                        onPositionChanged: mouse => {
                            lastPoint = Qt.point(mouse.x, mouse.y);
                            if (drawAllowed && (pressedButtons & Qt.RightButton)) {
                                if (!drawing && Math.hypot(mouse.x - pressPoint.x, mouse.y - pressPoint.y) < 4) return;
                                if (!drawing) DesktopMenuController.hide();
                                drawing = true;
                                drawBox = Qt.rect(Math.min(pressPoint.x, mouse.x), Math.min(pressPoint.y, mouse.y),
                                                  Math.abs(mouse.x - pressPoint.x), Math.abs(mouse.y - pressPoint.y));
                                return;
                            }
                            if (!panAllowed || !(pressedButtons & Qt.LeftButton)) return;
                            if (panning || Math.hypot(mouse.x - pressPoint.x, mouse.y - pressPoint.y) < 4) return;
                            // from here inf desktop's Lua pans the canvas (cursor hidden, no edge stop) until release
                            panning = true;
                            if (anserinHeld) {
                                anserinHeld = false;
                                AnserinWallpapers.triggerDesktopRelease(barWindow.screen ? barWindow.screen.name : "", mouse.x, mouse.y, true);
                            }
                            DesktopMenuController.hide();
                            TerminalAppearance.panBegin(barWindow.screen.name);
                        }
                        onReleased: mouse => {
                            panAllowed = false;
                            TerminalAppearance.panEnd();
                            if (anserinHeld) {
                                anserinHeld = false;
                                AnserinWallpapers.triggerDesktopRelease(barWindow.screen ? barWindow.screen.name : "", mouse.x, mouse.y, false);
                            }
                            if (drawing) {
                                drew = true;
                                TerminalAppearance.spawnTerminal(barWindow.screen.x + drawBox.x, barWindow.screen.y + drawBox.y, drawBox.width, drawBox.height);
                            }
                            drawing = false;
                            drawAllowed = false;
                        }
                        onCanceled: {
                            panAllowed = false;
                            drawAllowed = false;
                            drawing = false;
                            if (anserinHeld) {
                                anserinHeld = false;
                                AnserinWallpapers.triggerDesktopRelease(barWindow.screen ? barWindow.screen.name : "", lastPoint.x, lastPoint.y, true);
                            }
                            TerminalAppearance.panEnd();
                        }
                        onClicked: mouse => {
                            if (panning || drew) return;
                            // right-click on the desktop: its menu (Open Redactor, Restart desktop, Lock screen)
                            if (mouse.button === Qt.RightButton) DesktopMenuController.toggle(barWindow.screen, mouse.x, mouse.y, "desktop");
                            else {
                                DesktopMenuController.hide();
                                if ((barWindow.activeLayer === 0 && barWindow.isAnserinA) || (barWindow.activeLayer === 1 && barWindow.isAnserinB)) {
                                    AnserinWallpapers.triggerBlink();
                                    AnserinWallpapers.triggerDesktopClick(barWindow.screen ? barWindow.screen.name : "", mouse.x, mouse.y);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
