import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Qt.labs.folderlistmodel
import QtMultimedia
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../../"
import "../../ui"
import "."
import "WallpaperPickerLogic.js" as PickerLogic

Item {
    id: window
    visible: false
    width: Screen.width
    focus: true
    property bool embedded: false
    readonly property string shortcutStyle: {
        const s = String(Config.getSetting("theme.wallpaperStyle", "triwing") || "triwing");
        if (s === "orbital" || s === "vinyl" || s === "fan" || s === "cinema" || s === "stack") return s;
        return "triwing";
    }
    // Standalone wallpaper shortcut uses the new 6-style ShortcutStage; Left Panel (embedded) & Lock Picker keep legacy layouts untouched.
    readonly property bool useShortcutStage: !embedded && !forLock
    // the Orbit page always browses in three columns, whatever layout is saved for the other pickers
    readonly property bool gridLayout: embedded
    readonly property var activeView: gridLayout && gridLoader.item ? gridLoader.item.view : carousel
    readonly property var shortcutLocalModel: localProxyModel
    readonly property var shortcutVideoModel: videoProxyModel
    readonly property var shortcutAnserinModel: anserinProxyModel
    readonly property var shortcutPreviewPlayer: globalPreviewPlayer
    property bool _instantExit: false
    property bool _pendingCloseOnHold: false
    property bool _keepShortcutDuringReveal: false
    onGridLayoutChanged: resetPreviewPlayer()
    onActiveViewChanged: if (visible && activeView) {
        isFilterAnimating = true;
        filterAnimationTimer.restart();
        Qt.callLater(() => window.applyFilters(true));
    }
    readonly property string targetScreenName: window.Window.window && window.Window.window.screen ? window.Window.window.screen.name : ""
    readonly property var browseModel: displayModel
    readonly property var searchInput: filterBarBackground.searchInput
    property bool mediaApplyPending: false

    function s(val) {
        return Scaler.s(val);
    }

    readonly property string scriptDir: Caching.anserinDir + "/scripts/wallpaper"

    property string widgetArg: ""
    property string targetWallName: ""
    property bool initialFocusSet: false
    property int visibleItemCount: -1
    property int scrollAccum: 0
    property real scrollThreshold: window.s(45)

    property string currentFilter: "All"
    property string _lastFilter: "All"
    property string searchQuery: ""
    property bool isOnlineSearch: false
    property bool isSearchPaused: false
    property bool hasSearched: false
    property var colorMap: ({})
    property var bucketMap: ({})
    property var thumbLookup: ({})
    property var srcNameLookup: ({})
    property int cacheVersion: 0
    property int searchSessionId: 0

    property bool isDownloadingWallpaper: false
    property string currentDownloadName: ""

    property bool isApplying: false
    property bool isMonitorSelectorOpen: false
    property bool allowAddAnimation: false

    property bool isAnchorScrolling: false
    property bool _silentFilterChange: false
    property bool _refreshedForDisplay: false
    property string _lastFilterApplied: ""
    property int _lastProxyVersion: -1

    property var configSettings: Config.rawSettings
    property string srcDir: {
        let dummy = configSettings;
        return Config.getSetting("wallpaperDir", "") || Config.getSetting("wallpaper_dir", "") || Quickshell.env("WALLPAPER_DIR") || (Quickshell.env("HOME") + "/Pictures/Wallpapers");
    }

    onSrcDirChanged: {
        window.initialFocusSet = false;
        window.syncFromSrcModel();
        window.triggerIndexer();
    }

    Connections {
        target: Config
        function onSettingsLoaded() {
            let dir = Config.getSetting("wallpaperDir", "") || Config.getSetting("wallpaper_dir", "") || Quickshell.env("WALLPAPER_DIR") || (Quickshell.env("HOME") + "/Pictures/Wallpapers");
            if (dir && dir !== window.srcDir) {
                window.srcDir = dir;
            }
        }
    }

    Timer {
        id: focusTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (window.currentFilter === "Search" && !window.hasSearched) {
                if (typeof searchInput.forceInputFocus === "function") searchInput.forceInputFocus();
                else searchInput.forceActiveFocus();
            } else {
                window.activeView.forceActiveFocus();
            }
        }
    }

    Timer {
        id: anchorScrollTimer
        interval: 450
        onTriggered: window.isAnchorScrolling = false
    }

    readonly property real dynamicCacheBuffer: window.itemWidth * 3

    Timer {
        id: applyUnlockTimer
        interval: 150
        onTriggered: window.isApplying = false
    }

    property bool isStartup: srcModel.status === FolderListModel.Loading && localProxyModel.count === 0 && videoProxyModel.count === 0
    property bool isExiting: false
    property bool isReady: visible && !isExiting

    property var exitCallback: null

    function startExit(onFinished) {
        if (isExiting) return;
        isExiting = true;
        window._pendingCloseOnHold = false;
        shortcutCloseFallback.stop();
        exitCallback = onFinished;
        if (window._instantExit) {
            window._instantExit = false;
            let cb = window.exitCallback;
            window.exitCallback = null;
            if (cb) cb();
            return;
        }
        if (window.useShortcutStage) {
            shortcutExitAnim.restart();
            return;
        }
        exitAnim.restart();
    }

    SequentialAnimation {
        id: shortcutExitAnim
        running: false
        PauseAnimation { duration: 250 }
        ScriptAction {
            script: {
                if (window.exitCallback) {
                    let cb = window.exitCallback;
                    window.exitCallback = null;
                    cb();
                }
            }
        }
    }

    Timer {
        id: shortcutCloseFallback
        interval: 2500
        repeat: false
        onTriggered: {
            if (window._pendingCloseOnHold) {
                window._pendingCloseOnHold = false;
                window._closeAfterApply();
            }
        }
    }

    Connections {
        target: ThemeReveal
        enabled: window._pendingCloseOnHold || window._keepShortcutDuringReveal
        function onPhaseChanged() {
            if (ThemeReveal.phase === "idle") {
                window._keepShortcutDuringReveal = false;
            }
            if (ThemeReveal.phase === "holding" || ThemeReveal.phase === "sweeping" || ThemeReveal.phase === "idle") {
                if (window._pendingCloseOnHold) {
                    window._pendingCloseOnHold = false;
                    shortcutCloseFallback.stop();
                    window._closeAfterApply();
                }
            }
        }
    }

    function closeShortcutOverlay(instant) {
        if (typeof masterWindow !== "undefined" && masterWindow && typeof masterWindow.switchWidget === "function") {
            window._instantExit = Boolean(instant);
            masterWindow.switchWidget("hidden", "");
        }
    }

    function _closeAfterApply() {
        window.closeShortcutOverlay(true);
    }

    SequentialAnimation {
        id: exitAnim
        running: false
        ParallelAnimation {
            NumberAnimation { target: filterBarBackground; property: "anchors.topMargin"; to: window.s(-75); duration: 180; easing.type: Easing.InCubic }
            NumberAnimation { target: filterBarBackground; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.InQuad }
            NumberAnimation { target: window.activeView; property: "opacity"; to: 0.0; duration: 200; easing.type: Easing.InQuad }
            NumberAnimation { target: carousel; property: "anchors.margins"; to: window.s(45); duration: 200; easing.type: Easing.InCubic }
        }
        ScriptAction {
            script: {
                if (window.exitCallback) {
                    let cb = window.exitCallback;
                    window.exitCallback = null;
                    cb();
                }
            }
        }
    }

    property bool _rawSearchLoading: searchFolderModel.status === FolderListModel.Loading
    property bool isSearchActive: false
    Timer {
        id: searchActiveDebounce
        interval: 150
        onTriggered: window.isSearchActive = window._rawSearchLoading
    }
    on_RawSearchLoadingChanged: searchActiveDebounce.restart()

    property string lastSearchName: ""
    property bool isModelChanging: false
    property bool searchIndexRestored: false
    property bool trackerResolved: false

    property bool isScrollingBlocked: window.currentFilter === "Search" && window.hasSearched && window.isSearchActive && !window.isSearchPaused
    property bool jumpToLastOnFilterChange: false

    property var historyList: []
    property string recentMode: "applied"
    onRecentModeChanged: if (window.currentFilter === "History") window.applyFilters(true)
    property int _lastSearchFolderCount: 0

    readonly property var filterData: [
        { name: "All", hex: "", label: I18n.t("wallpaper.filters.all") },
        { name: "Favorites", hex: "", label: "" },
        { name: "History", hex: "", label: I18n.t("wallpaper.filters.history") },
        { name: "Video", hex: "", label: I18n.t("wallpaper.filters.vid") },
        { name: "Anserin", hex: "", label: I18n.t("wallpaper.filters.anserin", "Anserin") },
        { name: "Red", hex: "#FF4500", label: "" },
        { name: "Orange", hex: "#FFA500", label: "" },
        { name: "Yellow", hex: "#FFD700", label: "" },
        { name: "Green", hex: "#32CD32", label: "" },
        { name: "Blue", hex: "#1E90FF", label: "" },
        { name: "Purple", hex: "#8A2BE2", label: "" },
        { name: "Pink", hex: "#FF69B4", label: "" },
        { name: "Brown", hex: "#8B5A2B", label: "" },
        { name: "Black", hex: "#181818", label: "" },
        { name: "Gray", hex: "#A9A9A9", label: "" },
        { name: "White", hex: "#F0F0F0", label: "" }
    ]

    // embedded in a narrower panel, the colours get their own row so nothing has to be scrolled
    readonly property var filterButtons: embedded ? filterData.filter(entry => entry.hex === "") : filterData
    readonly property var filterColors: embedded ? filterData.filter(entry => entry.hex !== "") : []

    ListModel { id: monitorModel }

    Process {
        id: monitorDetector
        running: false
        command: ["bash", Caching.anserinDir + "/scripts/monitors_detect.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = this.text.trim().split("\n").map(s => s.trim()).filter(s => s.length > 0);
                window.updateMonitorsFromList(lines);
            }
        }
    }

    FileView {
        id: wallpaperHistoryReader
        path: Caching.getCacheDir("wallpaper") + "/history.txt"
        onLoaded: {
            let raw = typeof text === "function" ? text() : text;
            let lines = (raw || "").trim().split("\n").map(s => s.trim()).filter(s => s.length > 0);
            window.historyList = lines;
            if (window.currentFilter === "History" && window.recentMode === "applied") {
                if (!window.reorderHistory()) {
                    window.applyFilters(false);
                }
            }
        }
    }

    property var favoritesList: []
    property var favoriteKeys: ({})

    FileView {
        id: favoritesStore
        // user picks, so kept in state rather than the cache; no file until the first star
        path: Caching.stateDir + "/wallpaper-favorites.txt"
        printErrors: false
        onLoaded: {
            let raw = typeof text === "function" ? text() : text;
            window.setFavorites((raw || "").trim().split("\n").map(s => s.trim()).filter(s => s.length > 0), false);
            if (window.currentFilter === "Favorites") window.applyFilters(false);
        }
    }

    function setFavorites(list, persist) {
        let keys = {};
        for (let i = 0; i < list.length; i++) keys[window.getCleanBaseName(list[i])] = true;
        window.favoritesList = list;
        window.favoriteKeys = keys;
        if (persist) favoritesStore.setText(list.join("\n") + "\n");
    }

    property string removingFavoriteKey: ""
    property bool collapsingFavorite: false

    function indexOfDisplayed(key) {
        for (let i = 0; i < displayModel.count; i++) {
            if (window.getCleanBaseName(displayModel.get(i).fileName) === key) return i;
        }
        return -1;
    }

    Timer {
        id: favoriteRemoveTimer
        interval: window.collapsingFavorite ? 300 : 220
        onTriggered: {
            let idx = window.indexOfDisplayed(window.removingFavoriteKey);
            if (!window.collapsingFavorite && idx !== -1) {
                window.collapsingFavorite = true;
                if (displayModel.count > 1) window.activeView.currentIndex = idx < displayModel.count - 1 ? idx + 1 : idx - 1;
                favoriteRemoveTimer.restart();
                return;
            }
            if (idx !== -1) {
                displayModel.remove(idx);
                window.updateVisibleCount();
            }
            window.collapsingFavorite = false;
            window.removingFavoriteKey = "";
        }
    }

    function toggleFavorite(fileName) {
        let key = window.getCleanBaseName(fileName);
        if (!key) return;
        let list = window.favoritesList.filter(n => window.getCleanBaseName(n) !== key);
        if (list.length === window.favoritesList.length) {
            list.unshift(window.getCleanName(fileName));
        } else if (window.currentFilter === "Favorites") {
            if (window.removingFavoriteKey !== "") return;
            window.removingFavoriteKey = key;
            favoriteRemoveTimer.restart();
        }
        window.setFavorites(list, true);
    }

    Process {
        id: wallpaperDownloader
        running: false
        property string targetDestFile: ""
        property string targetTransition: "fade"

        onExited: (exitCode) => {
            window.isDownloadingWallpaper = false;
            if (exitCode === 0) {
                window.setWallpaperOnMonitors(targetDestFile, targetTransition);
                if (typeof Matugen !== "undefined" && typeof Matugen.generate === "function") {
                    Matugen.generate(targetDestFile);
                }
            }
        }
    }

    Process {
        id: videoSnapshotProcess
        running: false
        property string snapPath: Caching.getCacheDir("wallpaper") + "/current_wallpaper.png"

        onExited: (exitCode) => {
            if (typeof Matugen !== "undefined" && typeof Matugen.generate === "function") {
                Matugen.generate(snapPath);
            }
            window.mediaApplyPending = false;
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (window.visible) {
                window.loadMonitors();
            }
        }
    }

    MediaPlayer {
        id: globalPreviewPlayer
        audioOutput: AudioOutput { muted: true }
        loops: MediaPlayer.Infinite
    }

    function resetPreviewPlayer() {
        if (globalPreviewPlayer.playbackState === MediaPlayer.PlayingState) {
            globalPreviewPlayer.stop();
        }
        globalPreviewPlayer.source = "";
        globalPreviewPlayer.videoOutput = null;
    }

    Process {
        id: wallpaperMonitorTracker
        running: false
        command: [
            "bash",
            "-c",
            "cat '" + Caching.getCacheDir("wallpaper") + "/current_" + window.targetScreenName + "_name' 2>/dev/null || cat '" + Caching.getCacheDir("wallpaper") + "/current_default_name' 2>/dev/null || echo ''"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let activeWallpaper = this.text.trim();
                if (!activeWallpaper) {
                    let scName = window.targetScreenName;
                    activeWallpaper = Wallpaper.getWallpaper(scName);
                }
                window.trackerResolved = true;
                let newTarget = (window.widgetArg !== "") ? window.widgetArg : (activeWallpaper !== "" ? activeWallpaper : window.targetWallName);
                let targetChanged = (newTarget !== window.targetWallName);
                if (newTarget !== "") {
                    window.targetWallName = newTarget;
                }
                if (targetChanged || !window.initialFocusSet) {
                    window.initialFocusSet = false;
                    window.selectCurrentWallpaperTabAndFocus();
                }
            }
        }
    }

    function getCleanBaseName(name) { return PickerLogic.getCleanBaseName(name); }
    function getCleanName(name) { return PickerLogic.getCleanName(name); }
    function getOriginalFileName(safeFileName) { return PickerLogic.getOriginalFileName(safeFileName, window.srcNameLookup); }
    function isVideoTarget(name) { return PickerLogic.isVideoTarget(name, window.srcNameLookup, window.thumbLookup); }

    // Wallpapers can be sorted into the folder's Images and Videos subfolders. Once any is, new downloads go there too.
    readonly property bool sortedFolders: {
        const lk = window.thumbLookup || {};
        for (const k in lk) {
            const fp = lk[k] && lk[k].filePath ? String(lk[k].filePath) : "";
            if (fp.indexOf(window.srcDir + "/Images/") === 0 || fp.indexOf(window.srcDir + "/Videos/") === 0) return true;
        }
        return false;
    }
    function existingPath(safeFileName) {
        const l = window.thumbLookup[safeFileName] || window.thumbLookup[window.getCleanBaseName(safeFileName)];
        return l && l.filePath ? String(l.filePath) : "";
    }
    function newDownloadPath(safeFileName) {
        if (!window.sortedFolders) return window.srcDir + "/" + safeFileName;
        return window.srcDir + (/\.(mp4|mkv|mov|webm)$/i.test(safeFileName) ? "/Videos/" : "/Images/") + safeFileName;
    }

    function isDownloaded(safeFileName) { return PickerLogic.isDownloaded(safeFileName, window.srcNameLookup); }

    function loadMonitors() {
        monitorDetector.running = false;
        monitorDetector.running = true;
    }

    function updateMonitorsFromList(screenNames) {
        let selectionState = {};
        for (let i = 0; i < monitorModel.count; i++) {
            let item = monitorModel.get(i);
            selectionState[item.name] = item.selected;
        }

        monitorModel.clear();

        for (let i = 0; i < screenNames.length; i++) {
            let screenName = screenNames[i];
            if (!screenName) continue;

            let isSelected = selectionState.hasOwnProperty(screenName)
                ? selectionState[screenName]
                : true;

            monitorModel.append({
                "name": screenName,
                "selected": isSelected
            });
        }
    }

    function getMonitorOutputs() {
        if (monitorModel.count <= 1) return "all";

        let selected = [];
        for (let i = 0; i < monitorModel.count; i++) {
            if (monitorModel.get(i).selected) {
                selected.push(monitorModel.get(i).name);
            }
        }

        if (selected.length === 0) return "none";
        if (selected.length === monitorModel.count) return "all";

        return selected.join(",");
    }

    function setWallpaperOnMonitors(targetFile, transition) {
        let outputs = window.getMonitorOutputs();
        if (outputs === "none") return;

        if (outputs === "all") {
            Wallpaper.setWallpaper("all", targetFile, transition);
        } else {
            let monArr = outputs.split(",");
            for (let i = 0; i < monArr.length; i++) {
                Wallpaper.setWallpaper(monArr[i], targetFile, transition);
            }
        }
    }

    function reorderHistory() {
        if (window.currentFilter !== "History" || window.recentMode !== "applied" || displayModel.count === 0 || !window.targetWallName) {
            return false;
        }

        let cleanTarget = window.getCleanBaseName(window.targetWallName);
        let fullTarget = window.getCleanName(window.targetWallName);
        let foundIdx = -1;

        for (let i = 0; i < displayModel.count; i++) {
            let fn = displayModel.get(i).fileName;
            if (fn === window.targetWallName || window.getCleanName(fn) === fullTarget || window.getCleanBaseName(fn) === cleanTarget) {
                foundIdx = i;
                break;
            }
        }

        if (foundIdx === -1) {
            return false;
        }

        if (foundIdx === 0) {
            window.activeView.currentIndex = 0;
            return true;
        }

        let histItems = window.getHistoryItems();
        if (histItems.length !== displayModel.count) {
            return false;
        }

        let displaySet = {};
        for (let i = 0; i < displayModel.count; i++) {
            displaySet[displayModel.get(i).fileName] = true;
        }
        for (let i = 0; i < histItems.length; i++) {
            if (!displaySet[histItems[i].fileName]) {
                return false;
            }
        }

        displayModel.move(foundIdx, 0, 1);
        window.activeView.currentIndex = 0;
        return true;
    }

    // opened from Lock screen → Select (Wallpaper.pickForLock): a pick is the lock screen's background, then Select closes
    readonly property bool forLock: Wallpaper.pickForLock && !window.embedded
    // the room from the left the bar is centred in (the lock picker: the screen left of the Control Center); -1 = all
    property real barRoom: -1
    function applyForLock(safeFileName) {
        let path = "";
        if (window.currentFilter === "Search" && window.hasSearched) {
            if (!window.isDownloaded(safeFileName)) return;          // only results already downloaded have a file
            path = window.existingPath(safeFileName) || (window.srcDir + "/" + safeFileName);
        } else {
            let lookup = window.thumbLookup[safeFileName] || window.thumbLookup[window.getCleanBaseName(safeFileName)] || {};
            path = lookup.filePath || (window.srcDir + "/" + window.getOriginalFileName(safeFileName));
        }
        if (Wallpaper.lockPickInline) {
            // beside the Control Center (Main.qml's lock picker): the pick goes back to its Lock screen page, which
            // swaps it with its preview, and only this Select goes away
            let lookup = window.thumbLookup[safeFileName] || window.thumbLookup[window.getCleanBaseName(safeFileName)] || {};
            let picture = lookup.posterUrl || lookup.fileUrl || ("file://" + path);
            let card = window.activeView.currentItem;
            let host = window.Window.window ? window.Window.window.contentItem : null;
            let r = card && host ? card.mapToItem(host, 0, 0, card.width, card.height) : Qt.rect(0, 0, 0, 0);
            Wallpaper.lockPicked(path, r, picture);
            window.startExit(() => Wallpaper.closeLockPicker());
            return;
        }
        Wallpaper.setLockBackground(path);
        Wallpaper.pickForLock = false;
        window.startExit(() => Quickshell.execDetached(["bash", Caching.anserinDir + "/scripts/qs_manager.sh", "close"]));
    }

    function openAnserinSettings(safeFileName) {
        let lookup = window.thumbLookup[safeFileName] || window.thumbLookup[window.getCleanBaseName(safeFileName)] || {};
        let target = lookup.filePath || safeFileName;
        AnserinWallpapers.openSettings(target, window.targetScreenName);
    }

    function applyWallpaperFromShortcut(safeFileName, isVideo, gx, gy) {
        if (!safeFileName || window.isApplying) return;
        if (window.forLock) { window.applyForLock(safeFileName); return; }
        let outputs = window.getMonitorOutputs();
        if (outputs === "none") return;

        window._pendingCloseOnHold = true;
        window._keepShortcutDuringReveal = true;
        shortcutCloseFallback.restart();
        ThemeReveal.markPoint(gx, gy);
        window._applyWallpaperCore(safeFileName, isVideo, true);

        if (window._pendingCloseOnHold) {
            if (ThemeReveal.phase === "holding" || ThemeReveal.phase === "sweeping") {
                window._pendingCloseOnHold = false;
                shortcutCloseFallback.stop();
                window.closeShortcutOverlay(true);
            } else if (ThemeReveal.phase === "idle") {
                // Already active wallpaper (ThemeReveal skipped): close cleanly right away
                window._pendingCloseOnHold = false;
                window._keepShortcutDuringReveal = false;
                shortcutCloseFallback.stop();
                window.closeShortcutOverlay(false);
            }
        }
    }

    function applyWallpaper(safeFileName, isVideo) {
        window._applyWallpaperCore(safeFileName, isVideo, false);
    }

    function _applyWallpaperCore(safeFileName, isVideo, originAlreadyMarked) {
        if (!safeFileName || window.isApplying) return;
        if (window.forLock) { window.applyForLock(safeFileName); return; }

        let outputs = window.getMonitorOutputs();
        if (outputs === "none") return;

        window.isApplying = true;
        applyUnlockTimer.restart();
        if (!originAlreadyMarked) ThemeReveal.markHere();

        window.targetWallName = safeFileName;
        let realFileName = window.getOriginalFileName(safeFileName);

        const randomTransition = "";

        if (window.currentFilter === "History") {
            window.reorderHistory();
        }

        wallpaperHistoryReader.reload();

        if (window.currentFilter === "Search" && window.hasSearched) {
            let alreadyExists = window.isDownloaded(safeFileName);
            let destFile = (alreadyExists && window.existingPath(safeFileName)) || window.newDownloadPath(safeFileName);
            let mapFile = Caching.getCacheDir("wallpaper") + "/search_map.txt";

            if (alreadyExists) {
                window.setWallpaperOnMonitors(destFile, randomTransition);
                if (typeof Matugen !== "undefined" && typeof Matugen.generate === "function") {
                    Matugen.generate(destFile);
                }
            } else {
                window.isDownloadingWallpaper = true;
                window.currentDownloadName = safeFileName;

                let downloadScript =
                    "URL=$(awk -F'|' -v fname=\"$1\" '$1 == fname {print $2; exit}' \"$2\")\n" +
                    "if [ -n \"$URL\" ]; then\n" +
                    "  mkdir -p \"$(dirname \"$3\")\"\n" +
                    "  curl -s -L -A 'Mozilla/5.0' \"$URL\" -o \"$3.tmp\"\n" +
                    "  if file \"$3.tmp\" | grep -iq 'webp'; then\n" +
                    "    magick \"$3.tmp\" \"$3\" 2>/dev/null || convert \"$3.tmp\" \"$3\" 2>/dev/null || mv \"$3.tmp\" \"$3\"\n" +
                    "    rm -f \"$3.tmp\"\n" +
                    "  else\n" +
                    "    mv \"$3.tmp\" \"$3\"\n" +
                    "  fi\n" +
                    "  exit 0\n" +
                    "fi\n" +
                    "exit 1\n";

                wallpaperDownloader.targetDestFile = destFile;
                wallpaperDownloader.targetTransition = randomTransition;
                wallpaperDownloader.command = [
                    "bash", "-c", downloadScript, "_",
                    safeFileName, mapFile, destFile
                ];
                wallpaperDownloader.running = true;
            }
            return;
        }

        let lookup = window.thumbLookup[safeFileName] || window.thumbLookup[window.getCleanBaseName(safeFileName)] || {};
        let finalPath = lookup.filePath || (window.srcDir + "/" + realFileName);
        let posterPath = lookup.posterPath || "";
        let isAns = !!lookup.isAnserin || AnserinWallpapers.isAnserinPath(finalPath) || AnserinWallpapers.isAnserinPath(safeFileName);
        if (isAns) {
            let meta = AnserinWallpapers.findByPath(finalPath) || AnserinWallpapers.findByPath(safeFileName);
            if (meta && meta.filePath) finalPath = meta.filePath;
            if (!posterPath && meta && meta.previewPath) posterPath = meta.previewPath;
        }

        window.setWallpaperOnMonitors(finalPath, randomTransition);
        // Matugen + frame-0 video still extraction are owned cleanly by Wallpaper.setWallpaper / WallpaperEngine
        // (avoids duplicate Matugen.generate / ffmpeg races that caused a second theme flash on video switches).
    }

    QtObject {
        id: searchState
        property string query: ""
        property bool searched: false
        property string lastName: ""
        property int sessionId: 0

        readonly property string filePath: Caching.getCacheDir("wallpaper") + "/search_state.json"

        function save() {
            let data = JSON.stringify({
                query: searchState.query,
                searched: searchState.searched,
                lastName: searchState.lastName,
                sessionId: searchState.sessionId
            });
            Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" > \"$2\"", "_", data, filePath]);
        }
    }

    onIsSearchPausedChanged: {
        Quickshell.execDetached([
            window.scriptDir + "/search_control.sh",
            isSearchPaused ? "pause" : "run",
            Caching.getRunDir("wallpaper")
        ]);
    }

    function selectCurrentWallpaperTabAndFocus() {
        if (!window.targetWallName) {
            window.applyFilters(true);
            return;
        }

        let isAns = AnserinWallpapers.isAnserinPath(window.targetWallName);
        let isVid = !isAns && window.isVideoTarget(window.targetWallName);
        if (isAns) {
            if (window.currentFilter !== "Anserin") {
                window._silentFilterChange = true;
                window.currentFilter = "Anserin";
                window._silentFilterChange = false;
            }
        } else if (isVid) {
            if (window.currentFilter !== "Video") {
                window._silentFilterChange = true;
                window.currentFilter = "Video";
                window._silentFilterChange = false;
            }
        } else {
            if (window.currentFilter === "Video" || window.currentFilter === "Search" || window.currentFilter === "Anserin") {
                window._silentFilterChange = true;
                window.currentFilter = "All";
                window._silentFilterChange = false;
            } else if (window.currentFilter !== "All" && window.currentFilter !== "History" && window.currentFilter !== "Favorites") {
                let b = window.bucketMap[window.targetWallName] || window.bucketMap[window.getCleanName(window.targetWallName)] || window.bucketMap[window.getCleanBaseName(window.targetWallName)] || "";
                if (b && b !== window.currentFilter) {
                    window._silentFilterChange = true;
                    window.currentFilter = "All";
                    window._silentFilterChange = false;
                }
            }
        }
        window.applyFilters(true);
    }

    function refreshForDisplay() {
        window._refreshedForDisplay = true;
        if (!window.targetWallName) {
            let scName = window.targetScreenName;
            let current = (typeof Wallpaper !== "undefined") ? Wallpaper.getWallpaper(scName) : "";
            if (current) window.targetWallName = current;
        }
        window.initialFocusSet = false;
        window.trackerResolved = false;
        wallpaperMonitorTracker.running = false;
        wallpaperMonitorTracker.running = true;
        wallpaperHistoryReader.reload();
        window.isFilterAnimating = true;
        filterAnimationTimer.restart();

        if (window.currentFilter !== "Search") {
            if (displayModel.count === 0) {
                window.syncFromSrcModel();
            }
            window.selectCurrentWallpaperTabAndFocus();
        } else if (window.hasSearched) {
            window.searchIndexRestored = false;
            window.isSearchPaused = true;
            window.trySearchFocus();
            window.syncSearchModel();
        }
    }

    onVisibleChanged: {
        if (!visible) {
            if (!window.embedded) Wallpaper.pickForLock = false;
            window._refreshedForDisplay = false;
            window.isExiting = false;
            shortcutExitAnim.stop();
        shortcutCloseFallback.stop();
        window._pendingCloseOnHold = false;
        exitAnim.stop();
            window.initialFocusSet = false;
            window.allowAddAnimation = false;
            window.searchIndexRestored = false;
            window.isApplying = false;
            window.isMonitorSelectorOpen = false;
            window.resetPreviewPlayer();
            if (window.embedded) {
                indexerDebounceTimer.stop();
                indexProcess.running = false;
            }
            if (window.hasSearched) {
                window.isSearchPaused = true;
                searchState.query = searchInput.text;
                searchState.searched = window.hasSearched;
                searchState.lastName = window.lastSearchName;
                searchState.sessionId = window.searchSessionId;
                searchState.save();
                Quickshell.execDetached([
                    window.scriptDir + "/search_control.sh",
                    "pause",
                    Caching.getRunDir("wallpaper")
                ]);
            } else {
                searchState.save();
                Quickshell.execDetached([
                    window.scriptDir + "/search_control.sh",
                    "stop",
                    Caching.getRunDir("wallpaper")
                ]);
            }
        } else {
            window.isExiting = false;
            shortcutExitAnim.stop();
        shortcutCloseFallback.stop();
        window._pendingCloseOnHold = false;
        exitAnim.stop();
            window.loadMonitors();
            if (!window._refreshedForDisplay) {
                window.refreshForDisplay();
            } else if (displayModel.count > 0 && window.activeView.currentIndex >= 0) {
                window.activeView.positionViewAtIndex(window.activeView.currentIndex, ListView.Center);
            }
            focusTimer.restart();
        }
    }

    property bool isLoading: srcModel.status === FolderListModel.Loading ||
                             (window.currentFilter === "Search" && searchFolderModel.status === FolderListModel.Loading)

    property bool showSpinner: window.isDownloadingWallpaper ||
                               (window.currentFilter === "Search" && window.hasSearched && !window.isSearchPaused) ||
                               (window.currentFilter !== "Search" && window.isLoading)

    property string currentNotification: {
        if (window.isDownloadingWallpaper) return I18n.t("wallpaper.notifications.downloading");
        if (window.forLock) return "For the lock screen";
        if (window.currentFilter === "Search") {
            if (!window.hasSearched) return I18n.t("wallpaper.notifications.type_to_search");
            if (window.isSearchPaused) return I18n.t("wallpaper.notifications.search_paused");
            if (window.visibleItemCount === 0) return I18n.t("wallpaper.notifications.searching_ddg");
            return I18n.t("wallpaper.notifications.generating_thumbnails");
        }
        if (isLoading) return I18n.t("wallpaper.notifications.generating_thumbnails");
        if (window.visibleItemCount === 0) {
            if (window.currentFilter === "Anserin") return I18n.t("wallpaper.notifications.no_anserin_found", "No Anserin wallpapers yet");
            return I18n.t("wallpaper.notifications.no_wallpapers_found");
        }
        if (window.currentFilter === "All" || window.currentFilter === "History") return "";
        if (window.currentFilter === "Favorites") return I18n.t("wallpaper.notifications.favorites", "Favorites");
        if (window.currentFilter === "Video") return I18n.t("wallpaper.notifications.videos");
        if (window.currentFilter === "Anserin") return I18n.t("wallpaper.notifications.anserin", "Anserin");
        return window.currentFilter;
    }

    property bool showNotification: !window.isStartup && currentNotification !== ""

    onWidgetArgChanged: {
        if (widgetArg !== "") {
            targetWallName = widgetArg;
            initialFocusSet = false;
            selectCurrentWallpaperTabAndFocus();
        }
    }

    Timer {
        id: allowAddAnimationTimer
        interval: 300
        onTriggered: window.allowAddAnimation = true
    }

    function trySearchFocus() {
        if (window.searchIndexRestored || searchProxyModel.count === 0) return;
        if (window.lastSearchName === "") {
             window.searchIndexRestored = true;
             return;
        }
        window.applyFilters(true);
        window.searchIndexRestored = true;
    }

    function updateVisibleCount() {
        window.visibleItemCount = displayModel.count;
    }

    function triggerOnlineSearch() {
        if (searchInput.text.trim() === "" || window.isApplying) return;

        searchInput.focus = false;
        window.allowAddAnimation = false;
        window.isModelChanging = true;
        window.searchSessionId++;
        searchProxyModel.clear();
        displayModel.clear();
        window._lastSearchFolderCount = 0;
        window.lastSearchName = "";
        searchState.lastName = "";
        searchState.sessionId = window.searchSessionId;
        window.isModelChanging = false;

        window.searchIndexRestored = true;
        window.isOnlineSearch = true;
        window.hasSearched = true;
        window.visibleItemCount = 0;
        searchState.searched = true;
        searchState.query = searchInput.text.trim();
        searchState.save();
        window.isSearchPaused = false;
        window.searchQuery = searchInput.text.trim();
        window._lastFilter = window.currentFilter;
        window.currentFilter = "Search";

        let rawSearchDir = decodeURIComponent(window.searchDir.replace(/^file:\/\//, ""));
        let currentSession = window.searchSessionId;

        Quickshell.execDetached([
            window.scriptDir + "/trigger_search.sh",
            window.searchQuery,
            String(currentSession),
            rawSearchDir,
            Caching.getCacheDir("wallpaper"),
            Caching.getRunDir("wallpaper"),
            Caching.logDir,
            Caching.anserinDir + "/scripts/wallpaper/ddg_search.sh"
        ]);
        window.activeView.forceActiveFocus();
    }

    readonly property string homeDir: "file://" + Quickshell.env("HOME")
    readonly property string searchDir: "file://" + Caching.getCacheDir("wallpaper") + "/search_thumbs"

    readonly property real itemWidth: window.embedded ? Math.min(window.s(300), window.width / 2) : window.s(400)
    readonly property real itemHeight: itemWidth * 420 / 400
    readonly property real borderWidth: window.s(3)
    readonly property real spacing: window.s(10)
    readonly property real skewFactor: -0.35
    readonly property real selectedCenterOffset: (window.skewFactor * (window.itemHeight)) / 2 

    Timer { id: scrollThrottle; interval: 140 }
    property bool isFilterAnimating: false
    Timer { id: filterAnimationTimer; interval: 300; onTriggered: window.isFilterAnimating = false }
    property bool isItemAnimating: false
    Timer { id: itemAnimationTimer; interval: 400; onTriggered: window.isItemAnimating = false }

    function getHistoryItems() {
        let items = [];
        let seen = {};
        
        let listToUse = window.historyList.slice();
        let currentClean = window.getCleanBaseName(window.targetWallName);
        if (currentClean !== "") {
            let existingIdx = -1;
            for (let k = 0; k < listToUse.length; k++) {
                if (window.getCleanBaseName(listToUse[k]) === currentClean) {
                    existingIdx = k;
                    break;
                }
            }
            if (existingIdx !== -1) {
                listToUse.splice(existingIdx, 1);
            }
            listToUse.unshift(window.targetWallName);
        }

        for (let i = 0; i < listToUse.length; i++) {
            let hName = listToUse[i];
            let cleanH = window.getCleanBaseName(hName);
            if (!cleanH || seen[cleanH]) continue;

            let lookup = window.thumbLookup[cleanH] || window.thumbLookup[hName];
            if (lookup && lookup.fileName && !seen[lookup.fileName]) {
                items.push({
                    "fileName": lookup.fileName,
                    "filePath": lookup.filePath,
                    "fileUrl": String(lookup.fileUrl),
                    "posterPath": lookup.posterPath || "",
                    "posterUrl": String(lookup.posterUrl || ""),
                    "isVideo": !!lookup.isVideo,
                    "hex": lookup.hex || "#808080",
                    "bucket": "History"
                });
                seen[cleanH] = true;
                seen[lookup.fileName] = true;
            }
        }
        return items;
    }

    function getRecentlyAddedItems() {
        let entries = [];
        for (let i = 0; i < srcModel.count; i++) {
            let fn = srcModel.get(i, "fileName");
            if (fn) entries.push({ "name": String(fn), "time": +srcModel.get(i, "fileModified") });
        }
        entries.sort((a, b) => b.time - a.time);

        let items = [];
        let seen = {};
        for (let i = 0; i < entries.length; i++) {
            let name = entries[i].name;
            let lookup = window.thumbLookup[name] || window.thumbLookup[window.getCleanBaseName(name)];
            if (!lookup || !lookup.fileName || seen[lookup.fileName]) continue;
            seen[lookup.fileName] = true;
            items.push({
                "fileName": lookup.fileName,
                "filePath": lookup.filePath,
                "fileUrl": String(lookup.fileUrl),
                "posterPath": lookup.posterPath || "",
                "posterUrl": String(lookup.posterUrl || ""),
                "isVideo": !!lookup.isVideo,
                "hex": lookup.hex || "#808080",
                "bucket": "History"
            });
        }
        return items;
    }

    function getFavoriteItems() {
        let items = [];
        let seen = {};
        for (let i = 0; i < window.favoritesList.length; i++) {
            let name = window.favoritesList[i];
            let clean = window.getCleanBaseName(name);
            if (!clean || seen[clean]) continue;
            let lookup = window.thumbLookup[clean] || window.thumbLookup[name];
            if (!lookup || !lookup.fileName) continue;
            seen[clean] = true;
            items.push({
                "fileName": lookup.fileName,
                "filePath": lookup.filePath,
                "fileUrl": String(lookup.fileUrl),
                "posterPath": lookup.posterPath || "",
                "posterUrl": String(lookup.posterUrl || ""),
                "isVideo": !!lookup.isVideo,
                "hex": lookup.hex || "#808080",
                "bucket": "Favorites"
            });
        }
        return items;
    }

    function syncFromSrcModel() {
        if (srcModel.status !== FolderListModel.Ready || srcModel.count === 0) return;

        if ((localProxyModel.count > 0 || videoProxyModel.count > 0) &&
            srcModel.count === (localProxyModel.count + videoProxyModel.count)) {
            return;
        }

        let localItems = [];
        let videoItems = [];
        let seen = {};
        let newSrcLookup = Object.assign({}, window.srcNameLookup);
        let newThumbLookup = Object.assign({}, window.thumbLookup);
        let newColorMap = Object.assign({}, window.colorMap);
        let newBucketMap = Object.assign({}, window.bucketMap);

        for (let i = 0; i < srcModel.count; i++) {
            let fn = srcModel.get(i, "fileName");
            let fu = srcModel.get(i, "fileUrl");
            if (!fn) continue;
            let sFn = String(fn);
            if (seen[sFn]) continue;
            seen[sFn] = true;

            let sFu = String(fu);
            let clean = window.getCleanName(sFn);
            let base = window.getCleanBaseName(sFn);
            let isVid = window.isVideoTarget(sFn) || sFn.toLowerCase().match(/\.(mp4|mkv|mov|webm)$/) !== null;

            let cached = newThumbLookup[sFn] || newThumbLookup[clean] || newThumbLookup[base];
            let item = cached ? cached : {
                "fileName": sFn,
                "filePath": decodeURIComponent(sFu.replace("file://", "")),
                "fileUrl": sFu,
                "isVideo": isVid,
                "posterPath": "",
                "posterUrl": "",
                "hex": "#808080",
                "bucket": isVid ? "Video" : "Gray"
            };

            newSrcLookup[sFn] = sFn;
            newSrcLookup[clean] = sFn;
            newSrcLookup[base] = sFn;

            newThumbLookup[sFn] = item;
            newThumbLookup[clean] = item;
            newThumbLookup[base] = item;

            newColorMap[sFn] = item.hex;
            newBucketMap[sFn] = item.bucket;

            if (isVid) videoItems.push(item);
            else localItems.push(item);
        }

        window.srcNameLookup = newSrcLookup;
        window.thumbLookup = newThumbLookup;
        window.colorMap = newColorMap;
        window.bucketMap = newBucketMap;
        // Preserve *.Anserin entries in lookup maps after local index refresh
        for (let a = 0; a < anserinProxyModel.count; a++) {
            let ait = anserinProxyModel.get(a);
            if (!ait || !ait.fileName) continue;
            let aclean = window.getCleanName(ait.fileName);
            let abase = window.getCleanBaseName(ait.fileName);
            window.srcNameLookup[ait.fileName] = ait.fileName;
            window.srcNameLookup[aclean] = ait.fileName;
            window.srcNameLookup[abase] = ait.fileName;
            window.thumbLookup[ait.fileName] = ait;
            window.thumbLookup[aclean] = ait;
            window.thumbLookup[abase] = ait;
        }
        window.cacheVersion++;

        if (localProxyModel.count === 0 && videoProxyModel.count === 0) {
            const order = { "Red": 1, "Orange": 2, "Yellow": 3, "Green": 4, "Blue": 5, "Purple": 6, "Pink": 7, "Brown": 8, "Black": 9, "Gray": 10, "White": 11 };
            localItems.sort((a, b) => {
                let oA = order[a.bucket] || 10;
                let oB = order[b.bucket] || 10;
                if (oA !== oB) return oA - oB;
                return String(a.fileName).localeCompare(String(b.fileName));
            });
            videoItems.sort((a, b) => String(a.fileName).localeCompare(String(b.fileName)));
            if (localItems.length > 0) localProxyModel.append(localItems);
            if (videoItems.length > 0) videoProxyModel.append(videoItems);
            if (window.currentFilter !== "Search" && window.currentFilter !== "Anserin") {
                window.selectCurrentWallpaperTabAndFocus();
            }
        }
    }

    FolderListModel {
        id: srcModel
        folder: "file://" + window.srcDir
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.gif", "*.bmp", "*.mp4", "*.mkv", "*.mov", "*.webm", "*.JPG", "*.JPEG", "*.PNG", "*.WEBP", "*.GIF", "*.BMP", "*.MP4", "*.MKV", "*.MOV", "*.WEBM"]
        caseSensitive: true
        showDirs: false
        onCountChanged: {
            window.syncFromSrcModel();
            if (window.isDownloadingWallpaper && window.isDownloaded(window.currentDownloadName)) {
                window.isDownloadingWallpaper = false;
            }
            indexerDebounceTimer.restart();
        }
        onStatusChanged: {
            if (status === FolderListModel.Ready) {
                window.syncFromSrcModel();
                indexerDebounceTimer.restart();
            }
        }
    }

    Timer {
        id: indexerDebounceTimer
        interval: 150
        repeat: false
        onTriggered: window.triggerIndexer()
    }

    Process {
        id: searchStateReader
        running: false
        command: ["sh", "-c", "[ -f \"$1\" ] && cat \"$1\"", "_", Caching.getCacheDir("wallpaper") + "/search_state.json"]
        stdout: StdioCollector {
            onStreamFinished: {
                let trimmed = this.text ? this.text.trim() : "";
                if (trimmed.length > 0) {
                    try {
                        let data = JSON.parse(trimmed);
                        if (data && typeof data === "object") {
                            searchState.query = data.query || "";
                            searchState.searched = !!data.searched;
                            searchState.lastName = data.lastName || "";
                            searchState.sessionId = data.sessionId || 0;

                            if (searchState.searched) {
                                searchInput.text = searchState.query;
                                window.searchQuery = searchState.query;
                                window.hasSearched = true;
                                window.lastSearchName = searchState.lastName;
                                window.searchSessionId = searchState.sessionId;
                                window.isSearchPaused = true;
                            }
                        }
                    } catch(e) {}
                }
            }
        }
    }

    Process {
        id: indexDiskReader
        running: false
        command: ["cat", Caching.getCacheDir("wallpaper") + "/current_index.json"]
        stdout: StdioCollector {
            onStreamFinished: {
                let trimmed = this.text ? this.text.trim() : "";
                if (trimmed.length > 0) {
                    try {
                        let data = JSON.parse(trimmed);
                        if (data && data.srcDir === window.srcDir) {
                            window.loadIndexData(data);
                        }
                    } catch(e) {}
                }
            }
        }
    }

    Process {
        id: indexProcess
        objectName: "wallpaper-indexer"
        running: false
        // Anserin core's indexer (also makes the thumbnails) once it is built, else the Python one; same index
        command: (CoreTools.core ? [CoreTools.wallpaperBin, "index"] : ["python3", window.scriptDir + "/indexer.py"]).concat([
            window.srcDir,
            Caching.getCacheDir("wallpaper"),
            Caching.getRunDir("wallpaper")
        ])
        stdout: StdioCollector {
            onStreamFinished: {
                let trimmed = this.text ? this.text.trim() : "";
                if (trimmed.length > 0) {
                    try {
                        let data = JSON.parse(trimmed);
                        window.loadIndexData(data);
                    } catch(e) {}
                }
            }
        }
    }

    function triggerIndexer() {
        if (window.embedded && !window.visible) return;
        if (indexProcess.running) {
            indexProcess.running = false;
        }
        indexProcess.running = true;
    }

    function syncAnserinModel() {
        const list = AnserinWallpapers.items || [];
        let newSrcLookup = Object.assign({}, window.srcNameLookup);
        let newThumbLookup = Object.assign({}, window.thumbLookup);
        anserinProxyModel.clear();
        for (let i = 0; i < list.length; i++) {
            const it = list[i];
            if (!it || !it.fileName) continue;
            const row = {
                "fileName": String(it.fileName),
                "filePath": String(it.filePath || ""),
                "fileUrl": String(it.previewUrl || ""),
                "posterPath": String(it.previewPath || ""),
                "posterUrl": String(it.previewUrl || ""),
                "isVideo": false,
                "isAnserin": true,
                "hex": String(it.accent || "#5ef5e8"),
                "bucket": "Anserin"
            };
            const clean = window.getCleanName(row.fileName);
            const base = window.getCleanBaseName(row.fileName);
            newSrcLookup[row.fileName] = row.fileName;
            newSrcLookup[clean] = row.fileName;
            newSrcLookup[base] = row.fileName;
            newThumbLookup[row.fileName] = row;
            newThumbLookup[clean] = row;
            newThumbLookup[base] = row;
            anserinProxyModel.append(row);
        }
        window.srcNameLookup = newSrcLookup;
        window.thumbLookup = newThumbLookup;
        window.cacheVersion++;
        if (window.currentFilter === "Anserin") {
            window.applyFilters(true);
        }
    }

    Connections {
        target: AnserinWallpapers
        function onItemsChanged() { window.syncAnserinModel(); }
    }

    function itemsEqualToModel(model, newItems) { return PickerLogic.itemsEqualToModel(model, newItems); }

    function loadIndexData(data) {
        if (!data || !data.items) return;

        let localItems = [];
        let videoItems = [];
        let seen = {};
        let newSrcLookup = {};
        let newThumbLookup = {};
        let newColorMap = {};
        let newBucketMap = {};

        for (let i = 0; i < data.items.length; i++) {
            let item = data.items[i];
            if (!item || !item.fileName) continue;
            if (item.bucket === "Monochrome") item.bucket = "Gray";
            let fname = String(item.fileName);
            if (seen[fname]) continue;
            seen[fname] = true;

            let clean = window.getCleanName(fname);
            let base = window.getCleanBaseName(fname);

            newSrcLookup[fname] = fname;
            newSrcLookup[clean] = fname;
            newSrcLookup[base] = fname;

            newThumbLookup[fname] = item;
            newThumbLookup[clean] = item;
            newThumbLookup[base] = item;

            newColorMap[fname] = item.hex || "#808080";
            newBucketMap[fname] = item.bucket || "Gray";

            let isVid = !!item.isVideo || window.isVideoTarget(fname) || fname.toLowerCase().match(/\.(mp4|mkv|mov|webm)$/) !== null;

            if (isVid) {
                item.isVideo = true;
                item.bucket = "Video";
                videoItems.push(item);
            } else {
                item.isVideo = false;
                localItems.push(item);
            }
        }

        const order = { "Red": 1, "Orange": 2, "Yellow": 3, "Green": 4, "Blue": 5, "Purple": 6, "Pink": 7, "Brown": 8, "Black": 9, "Gray": 10, "White": 11 };
        localItems.sort((a, b) => {
            let oA = order[a.bucket] || 10;
            let oB = order[b.bucket] || 10;
            if (oA !== oB) return oA - oB;
            return String(a.fileName).localeCompare(String(b.fileName));
        });
        videoItems.sort((a, b) => String(a.fileName).localeCompare(String(b.fileName)));

        let localChanged = !window.itemsEqualToModel(localProxyModel, localItems);
        let videoChanged = !window.itemsEqualToModel(videoProxyModel, videoItems);

        if (!localChanged && !videoChanged) return;

        window.srcNameLookup = newSrcLookup;
        window.thumbLookup = newThumbLookup;
        window.colorMap = newColorMap;
        window.bucketMap = newBucketMap;
        // Preserve *.Anserin entries in lookup maps after local index refresh
        for (let a = 0; a < anserinProxyModel.count; a++) {
            let ait = anserinProxyModel.get(a);
            if (!ait || !ait.fileName) continue;
            let aclean = window.getCleanName(ait.fileName);
            let abase = window.getCleanBaseName(ait.fileName);
            window.srcNameLookup[ait.fileName] = ait.fileName;
            window.srcNameLookup[aclean] = ait.fileName;
            window.srcNameLookup[abase] = ait.fileName;
            window.thumbLookup[ait.fileName] = ait;
            window.thumbLookup[aclean] = ait;
            window.thumbLookup[abase] = ait;
        }
        window.cacheVersion++;

        window.isModelChanging = true;
        let wasAllowing = window.allowAddAnimation;
        window.allowAddAnimation = false;

        if (localChanged) {
            localProxyModel.clear();
            if (localItems.length > 0) localProxyModel.append(localItems);
        }
        if (videoChanged) {
            videoProxyModel.clear();
            if (videoItems.length > 0) videoProxyModel.append(videoItems);
        }
        if (videoItems.length > 0) Wallpaper.registerPosters(videoItems);

        if (window.currentFilter !== "Search" && window.currentFilter !== "Anserin") {
            window.selectCurrentWallpaperTabAndFocus();
        }

        if (wasAllowing) allowAddAnimationTimer.restart();
        window.isModelChanging = false;
    }

    function stepToNextValidIndex(direction) {
        if (displayModel.count === 0) return;
        window.initialFocusSet = true;

        let nextIdx = window.activeView.currentIndex + direction;
        if (nextIdx >= 0 && nextIdx < displayModel.count) {
            window.activeView.currentIndex = nextIdx;
        }
    }

    function cycleFilter(direction) {
        let currentIdx = -1;
        let allFilterNames = window.filterData.map(f => f.name).concat(["Search"]);
        for (let i = 0; i < allFilterNames.length; i++) {
            if (allFilterNames[i] === window.currentFilter) { currentIdx = i; break; }
        }
        if (currentIdx !== -1) {
            let nextIdx = (currentIdx + direction + allFilterNames.length) % allFilterNames.length;
            window.setFilter(allFilterNames[nextIdx]);
        }
    }

    function scrollToAnchor(filter) {
        if (filter === "All") {
            if (displayModel.count > 0) window.activeView.currentIndex = 0;
            return;
        }
        for (let i = 0; i < displayModel.count; i++) {
            if (displayModel.get(i).bucket === filter) {
                window.activeView.currentIndex = i;
                return;
            }
        }
    }

    function setFilter(newFilter) {
        if (window.isApplying || (window.currentFilter === newFilter && !window._silentFilterChange)) return;
        if (window._silentFilterChange) return;

        let localModes = ["All", "Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Pink", "Brown", "Black", "Gray", "White"];
        let isAnchorSwitch = localModes.indexOf(window.currentFilter) !== -1 && localModes.indexOf(newFilter) !== -1;

        window.allowAddAnimation = false;

        let returningFromSearch = (window.currentFilter === "Search" && newFilter !== "Search");
        window._lastFilter = window.currentFilter;
        window.currentFilter = newFilter;

        if (newFilter === "History") {
            wallpaperHistoryReader.reload();
        }

        Qt.callLater(() => {
            if (newFilter === "Search" && !window.hasSearched) {
                if (typeof searchInput.forceInputFocus === "function") searchInput.forceInputFocus();
                else searchInput.forceActiveFocus();
            } else {
                window.activeView.forceActiveFocus();
            }
            if (isAnchorSwitch) {
                window.isAnchorScrolling = true;
                anchorScrollTimer.restart();
                window.scrollToAnchor(newFilter);
            } else {
                window.isModelChanging = true;
                window.isFilterAnimating = true; filterAnimationTimer.restart();
                if (returningFromSearch) window.searchIndexRestored = false;
                window.applyFilters(true);
                window.isModelChanging = false;
            }
        });
    }

    function applyFilters(forceSnap) {
        let sourceModel = window.activeModel;

        window.isModelChanging = true;
        window.resetPreviewPlayer();

        let focusName = (window.currentFilter === "Search" && window.hasSearched && !window.trackerResolved) ? window.lastSearchName : window.targetWallName;
        let cleanTarget = window.getCleanBaseName(focusName);
        let fullTarget = window.getCleanName(focusName);

        let localModes = ["All", "Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Pink", "Brown", "Black", "Gray", "White"];
        let isLocalMode = localModes.indexOf(window.currentFilter) !== -1;
        let wasLocalMode = localModes.indexOf(window._lastFilterApplied) !== -1;

        let canReuseDisplay = false;
        if (displayModel.count > 0 && window._lastProxyVersion === window.cacheVersion) {
            if (isLocalMode && wasLocalMode) {
                canReuseDisplay = true;
            } else if (window.currentFilter === window._lastFilterApplied && window.currentFilter !== "History" && window.currentFilter !== "Favorites") {
                canReuseDisplay = true;
            }
        }

        if (canReuseDisplay) {
            let targetIndex = -1;
            let anchorIndex = -1;

            if (cleanTarget !== "") {
                for (let i = 0; i < displayModel.count; i++) {
                    let it = displayModel.get(i);
                    let fn = it ? (it.fileName || "") : "";
                    if (fn && (fn === focusName || fn === fullTarget || window.getCleanName(fn) === fullTarget || window.getCleanBaseName(fn) === cleanTarget)) {
                        targetIndex = i;
                        break;
                    }
                }
            }

            if (isLocalMode && window.currentFilter !== "All") {
                for (let i = 0; i < displayModel.count; i++) {
                    let it = displayModel.get(i);
                    if (it && it.bucket === window.currentFilter) {
                        anchorIndex = i;
                        break;
                    }
                }
            }

            let indexToFocus = targetIndex !== -1 ? targetIndex : (anchorIndex !== -1 ? anchorIndex : (window.activeView.currentIndex >= 0 && window.activeView.currentIndex < displayModel.count ? window.activeView.currentIndex : 0));
            window.jumpToLastOnFilterChange = false;

            if (indexToFocus !== -1 && displayModel.count > 0) {
                window.activeView.currentIndex = indexToFocus;
                if (forceSnap) {
                    window.activeView.positionViewAtIndex(indexToFocus, ListView.Center);
                }

                if (targetIndex !== -1 || cleanTarget === "") {
                    window.initialFocusSet = true;
                }

                if (indexToFocus >= 0 && indexToFocus < displayModel.count && isLocalMode) {
                    let bucket = displayModel.get(indexToFocus).bucket || "All";
                    if (indexToFocus === 0) bucket = "All";
                    if (window.currentFilter !== bucket && localModes.indexOf(bucket) !== -1) {
                        window._silentFilterChange = true;
                        window.currentFilter = bucket;
                        window._silentFilterChange = false;
                    }
                }

                if (window.currentFilter === "Search") window.searchIndexRestored = true;
                allowAddAnimationTimer.restart();
            }

            window._lastFilterApplied = window.currentFilter;
            window.isModelChanging = false;
            return;
        }

        let newItems = [];
        let seenNames = {};
        let firstValidIndex = -1;
        let lastValidIndex = -1;
        let targetIndex = -1;
        let anchorIndex = -1;

        if (isLocalMode) {
            for (let i = 0; i < localProxyModel.count; i++) {
                let it = localProxyModel.get(i);
                if (!it || !it.fileName) continue;
                let fname = it.fileName;
                if (seenNames[fname]) continue;
                seenNames[fname] = true;

                let bucket = it.bucket || "Gray";
                newItems.push({
                    "fileName": fname,
                    "filePath": it.filePath || "",
                    "fileUrl": String(it.fileUrl),
                    "posterPath": it.posterPath || "",
                    "posterUrl": String(it.posterUrl || ""),
                    "isVideo": false,
                    "hex": it.hex || "#808080",
                    "bucket": bucket
                });

                let currentIndex = newItems.length - 1;
                if (firstValidIndex === -1) firstValidIndex = currentIndex;
                lastValidIndex = currentIndex;

                if (targetIndex === -1 && cleanTarget !== "") {
                    if (fname === focusName || fname === fullTarget || window.getCleanName(fname) === fullTarget || window.getCleanBaseName(fname) === cleanTarget) {
                        targetIndex = currentIndex;
                    }
                }

                if (anchorIndex === -1 && bucket === window.currentFilter) {
                    anchorIndex = currentIndex;
                }
            }
        } else if (window.currentFilter === "History" || window.currentFilter === "Favorites") {
            let histItems = window.currentFilter !== "History" ? window.getFavoriteItems() : (window.recentMode === "added" ? window.getRecentlyAddedItems() : window.getHistoryItems());
            for (let h = 0; h < histItems.length; h++) {
                let fname = histItems[h].fileName;
                if (!fname || seenNames[fname]) continue;
                seenNames[fname] = true;

                newItems.push({
                    "fileName": fname,
                    "filePath": histItems[h].filePath || "",
                    "fileUrl": histItems[h].fileUrl,
                    "posterPath": histItems[h].posterPath || "",
                    "posterUrl": histItems[h].posterUrl || "",
                    "isVideo": !!histItems[h].isVideo,
                    "hex": histItems[h].hex || "#808080",
                    "bucket": window.currentFilter
                });

                let currentIndex = newItems.length - 1;
                if (firstValidIndex === -1) firstValidIndex = currentIndex;
                lastValidIndex = currentIndex;

                if (targetIndex === -1 && cleanTarget !== "") {
                    if (fname === focusName || fname === fullTarget || window.getCleanName(fname) === fullTarget || window.getCleanBaseName(fname) === cleanTarget) {
                        targetIndex = currentIndex;
                    }
                }
            }
        } else if (window.currentFilter === "Search" || window.currentFilter === "Video" || window.currentFilter === "Anserin") {
            if (sourceModel && sourceModel.count > 0) {
                for (let i = 0; i < sourceModel.count; i++) {
                    let it = sourceModel.get(i);
                    let fname = it ? (it.fileName || "") : "";
                    if (!fname || seenNames[fname]) continue;
                    seenNames[fname] = true;

                    newItems.push({
                        "fileName": fname,
                        "filePath": it.filePath || "",
                        "fileUrl": String(it.fileUrl),
                        "posterPath": it.posterPath || "",
                        "posterUrl": String(it.posterUrl || ""),
                        "isVideo": !!it.isVideo,
                        "isAnserin": !!it.isAnserin || AnserinWallpapers.isAnserinPath(it.filePath || fname),
                        "hex": it.hex || "#808080",
                        "bucket": window.currentFilter
                    });

                    let currentIndex = newItems.length - 1;
                    if (firstValidIndex === -1) firstValidIndex = currentIndex;
                    lastValidIndex = currentIndex;

                    if (targetIndex === -1 && cleanTarget !== "") {
                        if (fname === focusName || fname === fullTarget || window.getCleanName(fname) === fullTarget || window.getCleanBaseName(fname) === cleanTarget) {
                            targetIndex = currentIndex;
                        }
                    }
                }
            }
        }

        let isIdentical = (displayModel.count === newItems.length);
        if (isIdentical && newItems.length > 0) {
            let mid = Math.floor(newItems.length / 2);
            let last = newItems.length - 1;
            let d0 = displayModel.get(0);
            let dMid = displayModel.get(mid);
            let dLast = displayModel.get(last);
            if (!d0 || !dMid || !dLast ||
                d0.fileName !== newItems[0].fileName ||
                d0.posterUrl !== newItems[0].posterUrl ||
                dMid.fileName !== newItems[mid].fileName ||
                dLast.fileName !== newItems[last].fileName) {
                isIdentical = false;
            } else {
                for (let i = 0; i < newItems.length; i++) {
                    let d = displayModel.get(i);
                    if (!d ||
                        d.fileName !== newItems[i].fileName ||
                        d.fileUrl !== newItems[i].fileUrl ||
                        d.posterUrl !== newItems[i].posterUrl ||
                        d.bucket !== newItems[i].bucket) {
                        isIdentical = false;
                        break;
                    }
                }
            }
        }

        if (!isIdentical) {
            displayModel.clear();
            if (newItems.length > 0) {
                displayModel.append(newItems);
            }
            window.updateVisibleCount();
        }

        window._lastFilterApplied = window.currentFilter;
        window._lastProxyVersion = window.cacheVersion;

        if (window.currentFilter === "History" && window.recentMode === "added") targetIndex = firstValidIndex;
        let indexToFocus = targetIndex !== -1 ? targetIndex : (window.jumpToLastOnFilterChange && lastValidIndex !== -1 ? lastValidIndex : (displayModel.count > 0 ? (window.activeView.currentIndex >= 0 && window.activeView.currentIndex < displayModel.count ? window.activeView.currentIndex : 0) : -1));
        window.jumpToLastOnFilterChange = false;

        if (localModes.indexOf(window.currentFilter) !== -1 && anchorIndex !== -1 && targetIndex === -1 && forceSnap) {
             indexToFocus = anchorIndex;
        }

        if (indexToFocus !== -1 && displayModel.count > 0) {
            window.activeView.currentIndex = indexToFocus;
            if (forceSnap) {
                if (!isIdentical) {
                    window.activeView.forceLayout();
                }
                window.activeView.positionViewAtIndex(indexToFocus, ListView.Center);
            }

            if (targetIndex !== -1 || cleanTarget === "") {
                window.initialFocusSet = true;
            }

            if (indexToFocus >= 0 && indexToFocus < displayModel.count && localModes.indexOf(window.currentFilter) !== -1) {
                let bucket = displayModel.get(indexToFocus).bucket || "All";
                if (indexToFocus === 0) bucket = "All";
                if (window.currentFilter !== bucket && localModes.indexOf(bucket) !== -1) {
                    window._silentFilterChange = true;
                    window.currentFilter = bucket;
                    window._silentFilterChange = false;
                }
            }

            if (window.currentFilter === "Search") window.searchIndexRestored = true;
            allowAddAnimationTimer.restart();
        } else if (window.currentFilter === "Search") {
            window.searchIndexRestored = true;
        }

        window.isModelChanging = false;
    }

    Shortcut { sequence: "Left"; enabled: !window.useShortcutStage && !window.gridLayout && window.visible && !AnserinWallpapers.settingsOpen && !searchInput.hasFocus && !window.isScrollingBlocked && !window.isApplying; onActivated: window.stepToNextValidIndex(-1) }
    Shortcut { sequence: "Right"; enabled: !window.useShortcutStage && !window.gridLayout && window.visible && !AnserinWallpapers.settingsOpen && !searchInput.hasFocus && !window.isScrollingBlocked && !window.isApplying; onActivated: window.stepToNextValidIndex(1) }
    Shortcut {
        sequence: "Return"
        enabled: !window.useShortcutStage && !window.gridLayout && window.visible && !AnserinWallpapers.settingsOpen && !searchInput.hasFocus && !window.isScrollingBlocked && !window.isApplying
        onActivated: {
            if (window.activeView.currentIndex >= 0 && window.activeView.currentIndex < displayModel.count) {
                let item = displayModel.get(window.activeView.currentIndex);
                if (item && item.fileName) window.applyWallpaper(String(item.fileName), !!item.isVideo);
            }
        }
    }
    Shortcut {
        sequence: "F"
        enabled: !window.useShortcutStage && window.visible && !AnserinWallpapers.settingsOpen && !searchInput.hasFocus && !window.isScrollingBlocked && !window.isApplying && window.currentFilter !== "Search"
        onActivated: {
            if (window.activeView.currentIndex >= 0 && window.activeView.currentIndex < displayModel.count) {
                let item = displayModel.get(window.activeView.currentIndex);
                if (item && item.fileName) window.toggleFavorite(String(item.fileName));
            }
        }
    }
    Shortcut { sequence: "Tab"; enabled: !window.useShortcutStage && window.visible && !AnserinWallpapers.settingsOpen && !window.isApplying; onActivated: window.cycleFilter(1) }
    Shortcut { sequence: "Backtab"; enabled: !window.useShortcutStage && window.visible && !AnserinWallpapers.settingsOpen && !window.isApplying; onActivated: window.cycleFilter(-1) }

    ListModel { id: localProxyModel }
    ListModel { id: videoProxyModel }
    ListModel { id: anserinProxyModel }
    ListModel { id: searchProxyModel }
    ListModel { id: displayModel }
    readonly property var activeModel: window.currentFilter === "Search" ? searchProxyModel : (window.currentFilter === "Video" ? videoProxyModel : (window.currentFilter === "Anserin" ? anserinProxyModel : localProxyModel))

    function syncSearchModel() {
        let currentPrefix = "ddg_" + window.searchSessionId + "_";

        if (searchFolderModel.count < window._lastSearchFolderCount) {
            window.isModelChanging = true;
            searchProxyModel.clear();
            displayModel.clear();
            window.isModelChanging = false;
        }
        window._lastSearchFolderCount = searchFolderModel.count;

        let existingProxyNames = {};
        for (let i = 0; i < searchProxyModel.count; i++) {
            let item = searchProxyModel.get(i);
            if (item && item.fileName) existingProxyNames[item.fileName] = true;
        }

        let existingDisplayNames = {};
        if (window.currentFilter === "Search") {
            for (let i = 0; i < displayModel.count; i++) {
                let item = displayModel.get(i);
                if (item && item.fileName) existingDisplayNames[item.fileName] = true;
            }
        }

        let batchProxy = [];
        let batchDisplay = [];

        for (let i = 0; i < searchFolderModel.count; i++) {
            let fn = searchFolderModel.get(i, "fileName");
            let fu = searchFolderModel.get(i, "fileUrl");
            if (fn === undefined || String(fn).length === 0 || String(fn) === "search_map.txt") continue;

            let sFn = String(fn);
            if (window.hasSearched && !sFn.startsWith(currentPrefix)) continue;
            if (existingProxyNames[sFn]) continue;

            let item = { "fileName": sFn, "filePath": decodeURIComponent(String(fu).replace("file://", "")), "fileUrl": String(fu), "posterPath": "", "posterUrl": "", "isVideo": false, "hex": "#808080", "bucket": "Search" };

            batchProxy.push(item);
            existingProxyNames[sFn] = true;

            if (window.currentFilter === "Search" && !existingDisplayNames[sFn]) {
                batchDisplay.push(item);
                existingDisplayNames[sFn] = true;
            }
        }

        if (batchProxy.length > 0) {
            searchProxyModel.append(batchProxy);
        }

        if (window.currentFilter === "Search" && batchDisplay.length > 0) {
            let isFirstBatch = displayModel.count === 0;
            displayModel.append(batchDisplay);
            window.updateVisibleCount();

            if (isFirstBatch) {
                window.activeView.forceLayout();
                window.activeView.currentIndex = 0;
                window.activeView.positionViewAtIndex(0, ListView.Center);
            }
        }
    }

    FolderListModel {
        id: searchFolderModel
        folder: window.searchDir
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.gif", "*.bmp", "*.mp4", "*.mkv", "*.mov", "*.webm", "*.JPG", "*.JPEG", "*.PNG", "*.WEBP", "*.GIF", "*.BMP", "*.MP4", "*.MKV", "*.MOV", "*.WEBM"]
        caseSensitive: true
        showDirs: false
        sortField: FolderListModel.Name
        onCountChanged: window.syncSearchModel()
        onStatusChanged: { if (status === FolderListModel.Ready) window.syncSearchModel() }
    }

    function handleBrowserIndexChanged(currentIndex) {
        window.isItemAnimating = true; itemAnimationTimer.restart();
    
        if (window.currentFilter === "Search") {
            if (!window.isModelChanging && window.hasSearched && window.searchIndexRestored) {
                if (currentIndex >= 0 && currentIndex < displayModel.count) {
                    let fname = displayModel.get(currentIndex).fileName;
                    if (fname !== undefined && fname !== "") { window.lastSearchName = String(fname); searchState.lastName = String(fname); }
                }
            }
        } else {
            let localModes = ["All", "Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Pink", "Brown", "Black", "Gray", "White"];
            if (!window.isModelChanging && !window.isFilterAnimating && !window.isAnchorScrolling && localModes.indexOf(window.currentFilter) !== -1) {
                if (currentIndex >= 0 && currentIndex < displayModel.count) {
                    let bucket = displayModel.get(currentIndex).bucket || "All";
                    if (currentIndex === 0) bucket = "All";
                    if (window.currentFilter !== bucket && localModes.indexOf(bucket) !== -1) {
                        window._silentFilterChange = true;
                        window.currentFilter = bucket;
                        window._silentFilterChange = false;
                    }
                }
            }
        }
    }

    function removeFailedWallpaper(fn) {
        if (!fn) return;
        for (let i = displayModel.count - 1; i >= 0; i--) {
            if (displayModel.get(i).fileName === fn) displayModel.remove(i);
        }
        window.updateVisibleCount();
        if (window.activeView.currentIndex >= displayModel.count) {
            window.activeView.currentIndex = Math.max(0, displayModel.count - 1);
        }
        for (let i = searchProxyModel.count - 1; i >= 0; i--) {
            if (searchProxyModel.get(i).fileName === fn) searchProxyModel.remove(i);
        }
        for (let i = localProxyModel.count - 1; i >= 0; i--) {
            if (localProxyModel.get(i).fileName === fn) localProxyModel.remove(i);
        }
        for (let i = videoProxyModel.count - 1; i >= 0; i--) {
            if (videoProxyModel.get(i).fileName === fn) videoProxyModel.remove(i);
        }
        for (let i = anserinProxyModel.count - 1; i >= 0; i--) {
            if (anserinProxyModel.get(i).fileName === fn) anserinProxyModel.remove(i);
        }
    }

    ListView {
        id: carousel
        objectName: "wallpaper-carousel"
        visible: !window.useShortcutStage && !window.gridLayout
        anchors.fill: parent
        opacity: window.isReady ? 1.0 : 0.0
        anchors.margins: window.isReady ? 0 : window.s(40)
        Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        Behavior on anchors.margins { NumberAnimation { duration: 650; easing.type: Easing.OutQuint } }

        spacing: 0; orientation: ListView.Horizontal; clip: false
        interactive: !window.isScrollingBlocked && !window.isApplying
        cacheBuffer: window.dynamicCacheBuffer
        reuseItems: true

        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: (width / 2) - ((window.itemWidth * 1.5 + window.s(4)) / 2) + window.selectedCenterOffset
        preferredHighlightEnd: (width / 2) + ((window.itemWidth * 1.5 + window.s(4)) / 2) + window.selectedCenterOffset

        highlightMoveDuration: (window.isFilterAnimating || window.isModelChanging) ? 0 : 400
        focus: true

        onCurrentIndexChanged: if (visible && window.activeView === carousel) window.handleBrowserIndexChanged(currentIndex)

        add: Transition {
            enabled: window.allowAddAnimation && !window.isModelChanging && !window.isFilterAnimating && !(window.currentFilter === "Search" && window.hasSearched && !window.isSearchPaused)
            NumberAnimation { properties: "x,y"; duration: 400; easing.type: Easing.OutCubic }
        }
        addDisplaced: Transition {
            enabled: window.allowAddAnimation && !window.isModelChanging && !window.isFilterAnimating && !(window.currentFilter === "Search" && window.hasSearched && !window.isSearchPaused)
            NumberAnimation { properties: "x,y"; duration: 400; easing.type: Easing.OutCubic }
        }
        move: Transition {
            enabled: !window.isModelChanging && !window.isFilterAnimating && !(window.currentFilter === "Search" && window.hasSearched && !window.isSearchPaused)
            NumberAnimation { properties: "x,y"; duration: 400; easing.type: Easing.OutCubic }
        }
        moveDisplaced: Transition {
            enabled: !window.isModelChanging && !window.isFilterAnimating && !(window.currentFilter === "Search" && window.hasSearched && !window.isSearchPaused)
            NumberAnimation { properties: "x,y"; duration: 400; easing.type: Easing.OutCubic }
        }
        remove: Transition {
            enabled: window.allowAddAnimation && !window.isModelChanging && !window.isFilterAnimating && !(window.currentFilter === "Search" && window.hasSearched && !window.isSearchPaused)
            NumberAnimation { properties: "x,y"; duration: 400; easing.type: Easing.OutCubic }
        }
        removeDisplaced: Transition {
            enabled: window.allowAddAnimation && !window.isModelChanging && !window.isFilterAnimating && !(window.currentFilter === "Search" && window.hasSearched && !window.isSearchPaused)
            NumberAnimation { properties: "x,y"; duration: 400; easing.type: Easing.OutCubic }
        }
        displaced: Transition {
            enabled: window.allowAddAnimation && !window.isModelChanging && !window.isFilterAnimating && !(window.currentFilter === "Search" && window.hasSearched && !window.isSearchPaused)
            NumberAnimation { properties: "x,y"; duration: 400; easing.type: Easing.OutCubic }
        }

        header: Item { width: Math.max(0, (window.activeView.width / 2) - ((window.itemWidth * 1.5) / 2) + window.selectedCenterOffset) }
        footer: Item { width: Math.max(0, (window.activeView.width / 2) - ((window.itemWidth * 1.5) / 2) - window.selectedCenterOffset) }
        model: (window.useShortcutStage || window.gridLayout) ? null : displayModel

        MouseArea {
            anchors.fill: parent; acceptedButtons: Qt.NoButton
            onWheel: (wheel) => {
                if (window.isScrollingBlocked || window.isApplying || scrollThrottle.running) { wheel.accepted = true; return; }
                let dx = wheel.angleDelta.x; let dy = wheel.angleDelta.y;
                let delta = Math.abs(dx) > Math.abs(dy) ? dx : dy;
                scrollAccum += delta;
                if (Math.abs(scrollAccum) >= scrollThreshold) {
                    window.stepToNextValidIndex(scrollAccum > 0 ? -1 : 1); scrollAccum = 0; scrollThrottle.start();
                }
                wheel.accepted = true;
            }
        }

        delegate: WallpaperCarouselCard {
            hostWin: window
            previewPlayer: globalPreviewPlayer
            itemIndex: index
            safeFileName: fileName !== undefined ? String(fileName) : ""
            itemFileUrl: fileUrl !== undefined ? String(fileUrl) : ""
            itemPosterUrl: posterUrl !== undefined ? String(posterUrl) : ""
            itemIsVideoRaw: model.isVideo
        }
    }

    WallpaperFilterBar {
        id: filterBarBackground
        visible: !window.useShortcutStage
        hostWin: window
        monitorListModel: monitorModel
        searchStateObj: searchState
    }

    // New 6-style 60 FPS Shortcut Stage (loaded strictly on demand when standalone shortcut is open;
    // stays mounted during the 250 ms exit glide animation, and defers teardown while ThemeReveal.busy
    // so destroying 4K textures / delegates never hitches the ThemeReveal circle sweep — 0% GPU while hidden)
    Loader {
        id: shortcutLoader
        anchors.fill: parent
        z: 50
        active: window.useShortcutStage && (window.visible || window._keepShortcutDuringReveal)
        visible: window.visible
        source: active ? Qt.resolvedUrl("ShortcutStage.qml") : ""
        onLoaded: {
            if (!item) return;
            item.hostWin = window;
            item.styleId = Qt.binding(() => window.shortcutStyle);
            item.active = Qt.binding(() => window.useShortcutStage && (window.visible || window._keepShortcutDuringReveal));
            item.stageOpen = Qt.binding(() => window.useShortcutStage && window.visible && !window.isExiting);
        }
    }
    Component.onCompleted: {
        Quickshell.execDetached(["bash", "-c", 'mkdir -p "$1"', "_", decodeURIComponent(window.searchDir.replace("file://", ""))]);
        searchStateReader.running = true;
        indexDiskReader.running = true;
        window.syncAnserinModel();
        AnserinWallpapers.refresh();
        window.syncFromSrcModel();
        window.triggerIndexer();

        if (visible) {
            window.loadMonitors();
            window.refreshForDisplay();
            focusTimer.restart();
        }
    }

    Component.onDestruction: {
        resetPreviewPlayer();
        shortcutExitAnim.stop();
        shortcutCloseFallback.stop();
        window._pendingCloseOnHold = false;
        exitAnim.stop();
        focusTimer.stop();
        anchorScrollTimer.stop();
        applyUnlockTimer.stop();
        favoriteRemoveTimer.stop();
        searchActiveDebounce.stop();
        allowAddAnimationTimer.stop();
        scrollThrottle.stop();
        filterAnimationTimer.stop();
        itemAnimationTimer.stop();
        indexerDebounceTimer.stop();
        monitorDetector.running = false;
        wallpaperMonitorTracker.running = false;
        indexProcess.running = false;
        displayModel.clear();
        localProxyModel.clear();
        videoProxyModel.clear();
        anserinProxyModel.clear();
        searchProxyModel.clear();
    }

    Loader {
        id: gridLoader
        anchors.fill: parent
        anchors.topMargin: filterBarBackground.y + filterBarBackground.height + window.s(12)
        active: !window.useShortcutStage && window.gridLayout && window.visible
        sourceComponent: WallpaperGrid { browser: window }
    }
}
