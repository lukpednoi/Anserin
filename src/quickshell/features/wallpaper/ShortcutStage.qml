import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Quickshell.Hyprland
import "../../"
import "../../ui"
import "."

// Clean 60 FPS Wallpaper Shortcut Overlay host.
// Manages the 4 categories (Images, Video, Anserin, Fav), 11-color bar, keyboard/wheel input,
// and lazy-loads ONLY the active style component from ./styles/ via Loader.setSource().
Item {
    id: stageRoot
    anchors.fill: parent

    property var hostWin: null
    property string styleId: "triwing"   // triwing | orbital | vinyl | fan | cinema | stack
    property bool active: false          // stays true during exit glide animation; false unloads style
    property bool stageOpen: false       // true while open, false during exit animation

    // Smooth open & close animation driver (0.0 -> 1.0 on open, 1.0 -> 0.0 on close)
    property bool _animReady: false
    property real openProgress: _animReady ? 1.0 : 0.0
    Behavior on openProgress {
        NumberAnimation {
            duration: stageRoot._animReady ? 280 : 200
            easing.type: stageRoot._animReady ? Easing.OutQuart : Easing.InCubic
        }
    }
    onStageOpenChanged: {
        if (stageOpen) {
            _animReady = false;
            Qt.callLater(() => { if (stageRoot.stageOpen) stageRoot._animReady = true; });
        } else {
            stopVideoPreview();
            _animReady = false;
        }
    }

    // State
    property string category: "Images"   // Images | Video | Anserin | Fav
    property string colorFilter: ""      // "" or one of WallpaperColorBar.groups[].name
    property var items: []
    property int virtualPos: 0
    property int lastStepDir: 0
    property int dataRev: 0
    property string playingFileName: ""
    property bool userBrowsed: false

    readonly property int itemCount: items ? items.length : 0
    readonly property int activeIndex: itemCount > 0 ? (((virtualPos % itemCount) + itemCount) % itemCount) : -1
    readonly property var currentItem: (activeIndex >= 0 && activeIndex < itemCount) ? items[activeIndex] : null
    readonly property bool isOrbital: styleId === "orbital"
    readonly property bool colorFilterSupported: category !== "Anserin" && category !== "Video"
    readonly property bool isLight: ThemeBackend.base.r * 0.299 + ThemeBackend.base.g * 0.587 + ThemeBackend.base.b * 0.114 > 0.5
    readonly property real pixelScale: {
        const scr = hostWin && hostWin.Window.window ? hostWin.Window.window.screen : null;
        const m = scr ? Hyprland.monitorFor(scr) : null;
        return m && m.scale > 0 ? m.scale : 1.0;
    }

    readonly property var categoryDefs: [
        { id: "Images",  label: "Images",  icon: "󰋩" },
        { id: "Video",   label: "Video",   icon: "󰐊" },
        { id: "Anserin", label: "Anserin", icon: "󰓎" },
        { id: "Fav",     label: "Fav",     icon: "󰋑" }
    ]

    function s(v) { return hostWin ? hostWin.s(v) : Scaler.s(v); }

    function isFavorite(fileName) {
        if (!hostWin || !hostWin.favoriteKeys || !fileName) return false;
        return hostWin.favoriteKeys[hostWin.getCleanBaseName(fileName)] === true;
    }

    function toggleFavorite(fileName) {
        if (!hostWin || !fileName) return;
        hostWin.toggleFavorite(fileName);
        Qt.callLater(rebuildItems);
    }

    function openSettings(fileName) {
        if (!hostWin || !fileName) return;
        stopVideoPreview();
        hostWin.openAnserinSettings(fileName);
    }

    function stopVideoPreview() {
        playingFileName = "";
        if (hostWin && typeof hostWin.resetPreviewPlayer === "function") {
            hostWin.resetPreviewPlayer();
        }
    }

    function toggleVideoFor(item, videoOutput) {
        if (!hostWin || !item || !item.isVideo || !videoOutput) return;
        const player = hostWin.shortcutPreviewPlayer;
        if (!player) return;
        if (playingFileName === item.fileName) {
            stopVideoPreview();
            return;
        }
        stopVideoPreview();
        player.videoOutput = videoOutput;
        player.source = item.filePath !== "" ? pathToFileUrl(item.filePath) : item.fileUrl;
        playingFileName = item.fileName;
        player.play();
    }

    function itemForVirtual(vIndex) {
        const n = itemCount;
        if (n <= 0) return null;
        const idx = ((vIndex % n) + n) % n;
        return items[idx] || null;
    }

    function cleanDisplayTitle(fileName, isAnserin) {
        if (!fileName) return "";
        if (isAnserin) {
            const meta = AnserinWallpapers.findByPath(fileName);
            if (meta && meta.name) return String(meta.name);
        }
        let base = hostWin ? hostWin.getCleanBaseName(fileName) : String(fileName);
        base = base.replace(/\.[^.]+$/, "").replace(/[_-]+/g, " ").trim();
        return base.length > 0 ? base : String(fileName);
    }

    function pathToFileUrl(p) {
        if (!p) return "";
        const s = String(p);
        if (s.startsWith("file://")) return s;
        return "file://" + encodeURI(s).replace(/#/g, "%23").replace(/\?/g, "%3F");
    }

    function formatEntry(raw, forceVideo, forceAnserin) {
        if (!raw || !raw.fileName) return null;
        const fn = String(raw.fileName);
        const fPath = String(raw.filePath || "");
        const isAns = forceAnserin || !!raw.isAnserin || AnserinWallpapers.isAnserinPath(fPath || fn);
        const isVid = !isAns && (forceVideo || !!raw.isVideo || /\.(mp4|mkv|mov|webm)$/i.test(fPath || fn));
        const lu = (hostWin && hostWin.thumbLookup) ? (hostWin.thumbLookup[fn] || hostWin.thumbLookup[hostWin.getCleanBaseName(fn)] || null) : null;
        const resolvedPath = fPath !== "" ? fPath : String(lu && lu.filePath ? lu.filePath : "");
        const fUrl = String(raw.fileUrl || (lu && lu.fileUrl ? lu.fileUrl : ""));
        const luThumb = String(raw.thumbUrl || (lu && lu.thumbUrl ? lu.thumbUrl : ""));
        let poster = String(raw.posterUrl || (lu && lu.posterUrl ? lu.posterUrl : ""));
        if (isAns && !poster) {
            const p = AnserinWallpapers.previewPathFor(resolvedPath || fn);
            if (p) poster = pathToFileUrl(p);
        }
        const thumbUrl = isAns
            ? poster
            : (isVid ? poster : (luThumb || fUrl || pathToFileUrl(resolvedPath)));
        const fullUrl = isAns
            ? poster
            : (isVid ? poster : (resolvedPath !== "" ? pathToFileUrl(resolvedPath) : (fUrl || luThumb)));
        return {
            fileName: fn,
            title: cleanDisplayTitle(fn, isAns),
            filePath: resolvedPath,
            fileUrl: fUrl,
            thumbUrl: thumbUrl,
            fullUrl: fullUrl,
            posterUrl: poster,
            isVideo: isVid,
            isAnserin: isAns,
            hex: String(raw.hex || (lu && lu.hex ? lu.hex : "") || ThemeBackend.mauve),
            bucket: String(raw.bucket || (lu && lu.bucket ? lu.bucket : "") || "")
        };
    }

    function resolveActiveTargetName() {
        if (!hostWin) return "";
        if (hostWin.targetWallName && hostWin.targetWallName !== "") return String(hostWin.targetWallName);
        const scr = hostWin.targetScreenName || "";
        const liveName = Wallpaper.getWallpaper(scr);
        if (liveName && liveName !== "") return String(liveName);
        const livePath = Wallpaper.getWallpaperPath(scr);
        if (livePath && livePath !== "") {
            const slash = livePath.lastIndexOf("/");
            return slash >= 0 ? livePath.substring(slash + 1) : livePath;
        }
        return "";
    }

    function syncInitialTarget() {
        if (!hostWin) return;
        const target = resolveActiveTargetName();
        if (target !== "") {
            const cleanTarget = hostWin.getCleanBaseName(target);
            if (AnserinWallpapers.isAnserinPath(target) || AnserinWallpapers.findByPath(target)) {
                category = "Anserin";
            } else if (hostWin.isVideoTarget(target) || /\.(mp4|mkv|mov|webm)$/i.test(target)) {
                category = "Video";
            } else if (hostWin.shortcutVideoModel) {
                let inVid = false;
                for (let i = 0; i < hostWin.shortcutVideoModel.count; i++) {
                    const it = hostWin.shortcutVideoModel.get(i);
                    if (it && (it.fileName === target || hostWin.getCleanBaseName(it.fileName) === cleanTarget)) {
                        inVid = true;
                        break;
                    }
                }
                category = inVid ? "Video" : "Images";
            } else {
                category = "Images";
            }
        }
        colorFilter = "";
        rebuildItems(target);
    }

    function rebuildItems(preserveFile) {
        if (!hostWin) { items = []; return; }
        const keepName = preserveFile ? String(preserveFile) : (currentItem ? currentItem.fileName : (hostWin.targetWallName || ""));
        let out = [];
        let seen = {};

        if (category === "Images") {
            const m = hostWin.shortcutLocalModel;
            if (m) {
                for (let i = 0; i < m.count; i++) {
                    const e = formatEntry(m.get(i), false, false);
                    if (e && !e.isVideo && !e.isAnserin && !seen[e.fileName]) {
                        seen[e.fileName] = true;
                        out.push(e);
                    }
                }
            }
        } else if (category === "Video") {
            const m = hostWin.shortcutVideoModel;
            if (m) {
                for (let i = 0; i < m.count; i++) {
                    const e = formatEntry(m.get(i), true, false);
                    if (e && !seen[e.fileName]) {
                        seen[e.fileName] = true;
                        out.push(e);
                    }
                }
            }
        } else if (category === "Anserin") {
            const m = hostWin.shortcutAnserinModel;
            if (m) {
                for (let i = 0; i < m.count; i++) {
                    const e = formatEntry(m.get(i), false, true);
                    if (e && !seen[e.fileName]) {
                        seen[e.fileName] = true;
                        out.push(e);
                    }
                }
            }
        } else if (category === "Fav") {
            const favs = hostWin.getFavoriteItems ? hostWin.getFavoriteItems() : [];
            for (let i = 0; i < favs.length; i++) {
                const e = formatEntry(favs[i], !!favs[i].isVideo, !!favs[i].isAnserin);
                if (e && !seen[e.fileName]) {
                    seen[e.fileName] = true;
                    out.push(e);
                }
            }
        }

        // Optional 11-color bucket filter (same bucket names as WallpaperColorBar.groups)
        if (colorFilter !== "") {
            const filtered = out.filter(it => it.bucket === colorFilter);
            out = filtered;
        }

        items = out;
        let nextIdx = 0;
        if (keepName !== "" && out.length > 0) {
            const cleanKeep = hostWin.getCleanBaseName(keepName);
            for (let i = 0; i < out.length; i++) {
                if (out[i].fileName === keepName || hostWin.getCleanBaseName(out[i].fileName) === cleanKeep) {
                    nextIdx = i;
                    break;
                }
            }
        }
        lastStepDir = 0;
        virtualPos = nextIdx;
        dataRev++;
    }

    function setCategory(cat) {
        if (category === cat) return;
        stopVideoPreview();
        userBrowsed = true;
        category = cat;
        if (!colorFilterSupported) colorFilter = "";
        Sounds.playSfx("reusables/clickbutton/click.wav");
        rebuildItems("");
    }

    function pickColor(colorName) {
        if (!colorFilterSupported) return;
        stopVideoPreview();
        userBrowsed = true;
        colorFilter = (colorFilter === colorName) ? "" : colorName;
        Sounds.playSfx("reusables/clickbutton/click.wav");
        rebuildItems("");
    }

    function step(delta) {
        if (!stageOpen || itemCount <= 1) return;
        stopVideoPreview();
        lastStepDir = delta > 0 ? 1 : -1;
        virtualPos += lastStepDir;
        if (!userBrowsed) userBrowsed = true;
    }

    function applyFromItem(itemObj, sourceItem) {
        if (!hostWin || !itemObj || !itemObj.fileName || hostWin.isApplying) return;
        stopVideoPreview();
        let gx = -1, gy = -1;
        const win = hostWin.Window.window;
        if (sourceItem && win) {
            const pt = sourceItem.mapToItem(win.contentItem, sourceItem.width / 2, sourceItem.height / 2);
            const scr = win.screen;
            gx = (scr ? scr.x : 0) + pt.x;
            gy = (scr ? scr.y : 0) + pt.y;
        }
        hostWin.applyWallpaperFromShortcut(itemObj.fileName, !!itemObj.isVideo, gx, gy);
    }

    function applyCurrent() {
        if (!currentItem) return;
        const target = styleLoader.item && typeof styleLoader.item.activeCardItem === "function"
            ? styleLoader.item.activeCardItem()
            : styleLoader;
        applyFromItem(currentItem, target);
    }

    function closeSelf() {
        if (!hostWin) return;
        stopVideoPreview();
        if (typeof hostWin.closeShortcutOverlay === "function") {
            hostWin.closeShortcutOverlay(false);
        }
    }

    // Sync active style URL strictly on demand (drops QML component when closed!)
    function styleUrlFor(id) {
        if (id === "orbital") return Qt.resolvedUrl("styles/HalfOrbitalStyle.qml");
        if (id === "vinyl")   return Qt.resolvedUrl("styles/VinylDeckStyle.qml");
        if (id === "fan")     return Qt.resolvedUrl("styles/CardFanStyle.qml");
        if (id === "cinema")  return Qt.resolvedUrl("styles/CinemaRibbonStyle.qml");
        if (id === "stack")   return Qt.resolvedUrl("styles/StackTossStyle.qml");
        return Qt.resolvedUrl("styles/TriWingStyle.qml");
    }

    function syncStyleLoader() {
        if (!stageRoot.active) {
            styleLoader.setSource("");
            return;
        }
        const u = styleUrlFor(stageRoot.styleId);
        if (styleLoader.source !== u) {
            styleLoader.setSource(u, { stage: stageRoot });
        }
    }

    onActiveChanged: {
        if (active) {
            userBrowsed = false;
            syncInitialTarget();
            syncStyleLoader();
        } else {
            stopVideoPreview();
            userBrowsed = false;
            _animReady = false;
            syncStyleLoader();
        }
    }
    onStyleIdChanged: syncStyleLoader()

    Timer {
        id: modelSyncDebounce
        interval: 40
        repeat: false
        onTriggered: {
            if (!stageRoot.active) return;
            if (!stageRoot.userBrowsed) stageRoot.syncInitialTarget();
            else stageRoot.rebuildItems();
        }
    }

    Connections {
        target: stageRoot.hostWin
        enabled: stageRoot.active && stageRoot.hostWin !== null
        function onCacheVersionChanged() { modelSyncDebounce.restart(); }
        function onTargetWallNameChanged() { if (!stageRoot.userBrowsed) modelSyncDebounce.restart(); }
        function onFavoriteKeysChanged() { if (stageRoot.category === "Fav") modelSyncDebounce.restart(); }
    }
    Connections {
        target: (stageRoot.hostWin && stageRoot.hostWin.shortcutLocalModel) ? stageRoot.hostWin.shortcutLocalModel : null
        enabled: stageRoot.active && stageRoot.category === "Images"
        function onCountChanged() { modelSyncDebounce.restart(); }
    }
    Connections {
        target: (stageRoot.hostWin && stageRoot.hostWin.shortcutVideoModel) ? stageRoot.hostWin.shortcutVideoModel : null
        enabled: stageRoot.active && stageRoot.category === "Video"
        function onCountChanged() { modelSyncDebounce.restart(); }
    }
    Connections {
        target: (stageRoot.hostWin && stageRoot.hostWin.shortcutAnserinModel) ? stageRoot.hostWin.shortcutAnserinModel : null
        enabled: stageRoot.active && stageRoot.category === "Anserin"
        function onCountChanged() { modelSyncDebounce.restart(); }
    }

    // Full-screen subtle backdrop scrim (hidden in Half-Orbital where real desktop / live preview fills screen)
    Rectangle {
        anchors.fill: parent
        color: stageRoot.isLight ? Qt.rgba(226 / 255, 231 / 255, 242 / 255, 0.74) : Qt.rgba(8 / 255, 10 / 255, 15 / 255, 0.72)
        opacity: stageRoot.isOrbital ? 0.0 : stageRoot.openProgress
    }

    // Click empty backdrop to close + Wheel to navigate smoothly (60 FPS, throttled cleanly)
    property real wheelAccum: 0
    Timer { id: wheelCooldown; interval: 115; repeat: false }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: stageRoot.closeSelf()
        onWheel: (ev) => {
            if (!stageRoot.stageOpen || wheelCooldown.running) { ev.accepted = true; return; }
            const d = Math.abs(ev.angleDelta.x) > Math.abs(ev.angleDelta.y) ? ev.angleDelta.x : ev.angleDelta.y;
            stageRoot.wheelAccum += d;
            if (Math.abs(stageRoot.wheelAccum) >= 40) {
                stageRoot.step(stageRoot.wheelAccum > 0 ? -1 : 1);
                stageRoot.wheelAccum = 0;
                wheelCooldown.restart();
            }
            ev.accepted = true;
        }
    }

    // Lazy-loaded active style stage (1 of 6) with crisp open/close glide+scale animation
    Loader {
        id: styleLoader
        anchors.fill: parent
        z: 10
        asynchronous: false
        opacity: stageRoot.isOrbital ? 1.0 : stageRoot.openProgress
        scale: stageRoot.isOrbital ? 1.0 : (0.92 + 0.08 * stageRoot.openProgress)
        transformOrigin: Item.Center
        transform: Translate { y: stageRoot.isOrbital ? 0 : (1.0 - stageRoot.openProgress) * 24 }
        onLoaded: if (item) item.stage = stageRoot
    }

    // ── Top Control Bar (4 Categories ONLY + 11-Color Bar; hidden in Half-Orbital) ──
    Rectangle {
        id: topBar
        visible: !stageRoot.isOrbital
        z: 30
        opacity: stageRoot.openProgress
        transform: Translate { y: (1.0 - stageRoot.openProgress) * -34 }
        anchors.top: parent.top
        anchors.topMargin: Math.round(stageRoot.s(36))
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(catRow.implicitWidth + Math.round(stageRoot.s(24)), Math.round(stageRoot.s(416)))
        height: barCol.implicitHeight + Math.round(stageRoot.s(18))
        radius: Math.min(ThemeBackend.borderRadius, 18)
        color: topBarGlass.active ? "transparent" : (stageRoot.isLight ? Qt.rgba(248 / 255, 250 / 255, 254 / 255, 0.90) : Qt.rgba(16 / 255, 18 / 255, 25 / 255, 0.88))
        border.width: 1
        border.color: stageRoot.isLight ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.11)

        WallpaperBlur {
            id: topBarGlass
            anchors.fill: parent
            radius: parent.radius
            z: -1
        }

        Column {
            id: barCol
            anchors.centerIn: parent
            width: parent.width - Math.round(stageRoot.s(20))
            spacing: Math.round(stageRoot.s(8))

            Row {
                id: catRow
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Math.round(stageRoot.s(6))

                Repeater {
                    model: stageRoot.categoryDefs
                    delegate: Rectangle {
                        id: catPill
                        required property var modelData
                        readonly property bool selected: stageRoot.category === modelData.id
                        height: Math.round(stageRoot.s(34))
                        width: catContent.implicitWidth + Math.round(stageRoot.s(24))
                        radius: Math.round(stageRoot.s(11))
                        color: selected
                            ? ThemeBackend.mauve
                            : (catMa.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0)
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Row {
                            id: catContent
                            anchors.centerIn: parent
                            spacing: Math.round(stageRoot.s(6))

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: catPill.modelData.icon
                                font.family: ThemeBackend.iconFont
                                font.pixelSize: Math.round(stageRoot.s(13))
                                color: catPill.selected ? ThemeBackend.crust : ThemeBackend.subtext0
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: catPill.modelData.label
                                font.family: ThemeBackend.fontFamily
                                font.pixelSize: Math.round(stageRoot.s(12))
                                font.weight: catPill.selected ? Font.DemiBold : Font.Medium
                                color: catPill.selected ? ThemeBackend.crust : (catMa.containsMouse ? ThemeBackend.text : ThemeBackend.subtext0)
                            }
                        }

                        MouseArea {
                            id: catMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: stageRoot.setCategory(catPill.modelData.id)
                        }
                    }
                }
            }

            // 11-Color Smooth Gradient Bar (click active color again to clear — NO clear chip! Dimmed on Video/Anserin)
            WallpaperColorBar {
                width: parent.width
                height: Math.round(stageRoot.s(22))
                current: stageRoot.colorFilterSupported ? stageRoot.colorFilter : ""
                active: stageRoot.stageOpen && stageRoot.colorFilterSupported && !(stageRoot.hostWin && stageRoot.hostWin.isApplying)
                opacity: stageRoot.colorFilterSupported ? 1.0 : 0.24
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                scaler: stageRoot.s
                onPicked: (name) => stageRoot.pickColor(name)
            }
        }
    }

    // ── Minimal Bottom Title & Thin Accent Progress Bar (Zero Hint Text!) ──
    Column {
        id: bottomMeta
        visible: !stageRoot.isOrbital && stageRoot.itemCount > 0
        z: 30
        opacity: stageRoot.openProgress
        transform: Translate { y: (1.0 - stageRoot.openProgress) * 26 }
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(stageRoot.s(36))
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Math.round(stageRoot.s(8))

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: stageRoot.currentItem ? stageRoot.currentItem.title : ""
            width: Math.min(implicitWidth, Math.round(stageRoot.width * 0.52))
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            font.family: ThemeBackend.fontFamily
            font.pixelSize: Math.round(stageRoot.s(18))
            font.weight: Font.Bold
            color: stageRoot.isLight ? ThemeBackend.text : ThemeBackend.onScrim
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(stageRoot.s(220))
            height: 3
            radius: 2
            color: stageRoot.isLight ? Qt.rgba(0, 0, 0, 0.16) : Qt.rgba(1, 1, 1, 0.22)
            clip: true

            Rectangle {
                height: parent.height
                radius: 2
                width: stageRoot.itemCount > 0 ? Math.max(8, parent.width * ((stageRoot.activeIndex + 1) / stageRoot.itemCount)) : 0
                color: ThemeBackend.mauve
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }
        }
    }

    // Empty category subtle icon-only fallback (no wordy sentence)
    Text {
        visible: stageRoot.itemCount === 0 && stageRoot.active
        anchors.centerIn: parent
        z: 25
        text: "󰋩"
        font.family: ThemeBackend.iconFont
        font.pixelSize: Math.round(stageRoot.s(42))
        color: ThemeBackend.subtext1
        opacity: 0.45
    }

    // Keyboard navigation
    readonly property bool shortcutsActive: stageRoot.stageOpen && !AnserinWallpapers.settingsOpen
    Shortcut { sequence: "Left";   enabled: stageRoot.shortcutsActive; onActivated: stageRoot.step(-1) }
    Shortcut { sequence: "Right";  enabled: stageRoot.shortcutsActive; onActivated: stageRoot.step(1) }
    Shortcut { sequence: "A";      enabled: stageRoot.shortcutsActive; onActivated: stageRoot.step(-1) }
    Shortcut { sequence: "D";      enabled: stageRoot.shortcutsActive; onActivated: stageRoot.step(1) }
    Shortcut { sequence: "Return"; enabled: stageRoot.shortcutsActive; onActivated: stageRoot.applyCurrent() }
    Shortcut { sequence: "Space";  enabled: stageRoot.shortcutsActive; onActivated: stageRoot.applyCurrent() }
    Shortcut {
        sequence: "F"
        enabled: stageRoot.shortcutsActive && stageRoot.currentItem !== null
        onActivated: stageRoot.toggleFavorite(stageRoot.currentItem.fileName)
    }
    Shortcut {
        sequence: "Tab"
        enabled: stageRoot.shortcutsActive
        onActivated: {
            const ids = ["Images", "Video", "Anserin", "Fav"];
            const next = (ids.indexOf(stageRoot.category) + 1) % ids.length;
            stageRoot.setCategory(ids[next]);
        }
    }
    Shortcut {
        sequence: "Backtab"
        enabled: stageRoot.shortcutsActive
        onActivated: {
            const ids = ["Images", "Video", "Anserin", "Fav"];
            const prev = (ids.indexOf(stageRoot.category) - 1 + ids.length) % ids.length;
            stageRoot.setCategory(ids[prev]);
        }
    }
}
