import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Widgets
import "../../../"

// Real live miniature preview of all 6 Wallpaper Shortcut styles for Control Center -> Desktop
// (PanelPage.qml via ModuleStyleCards). Loads ONLY the single active style component from
// features/wallpaper/styles/ at 1280x720 scaled down, fed by up to 7 real wallpapers from the
// user's wallpaper directory at thumbnail decode scale. Zero timers, zero video, released on close.
Item {
    id: root
    property var widget: null   // { styleId: "triwing" | "orbital" | "vinyl" | "fan" | "cinema" | "stack" }

    implicitWidth: 448
    implicitHeight: 252
    width: implicitWidth
    height: implicitHeight

    readonly property string sid: (widget && widget.styleId) ? String(widget.styleId) : "triwing"
    readonly property bool isActive: visible && (!widget || widget.active !== false)
    readonly property string primaryMonitor: (Quickshell.cursorScreen && Quickshell.cursorScreen.name)
        ? Quickshell.cursorScreen.name
        : (Quickshell.screens.length ? Quickshell.screens[0].name : "")

    readonly property string wallDir: {
        const d = Config.getSetting("wallpaperDir", "")
            || Config.getSetting("wallpaper_dir", "")
            || Quickshell.env("WALLPAPER_DIR")
            || (Quickshell.env("HOME") + "/Pictures/Wallpapers");
        return String(d || "");
    }

    readonly property string currentBackdropPath: {
        const p = Wallpaper.getWallpaperPath(primaryMonitor);
        if (!p || /\.(mp4|mkv|mov|webm)$/i.test(p) || p.indexOf("000_") !== -1) {
            return Caching.getCacheDir("wallpaper") + "/current_wallpaper.png";
        }
        return p;
    }

    function toFileUrl(p) {
        if (!p) return "";
        const s = String(p);
        if (s.startsWith("file://")) return s;
        return "file://" + s.split("/").map(seg => encodeURIComponent(seg)).join("/");
    }

    function cleanTitle(fileName) {
        return String(fileName || "")
            .replace(/\.[^.]+$/, "")
            .replace(/[_-]+/g, " ")
            .trim() || "Wallpaper";
    }

    function styleUrlFor(id) {
        if (id === "orbital") return Qt.resolvedUrl("../../wallpaper/styles/HalfOrbitalStyle.qml");
        if (id === "vinyl")   return Qt.resolvedUrl("../../wallpaper/styles/VinylDeckStyle.qml");
        if (id === "fan")     return Qt.resolvedUrl("../../wallpaper/styles/CardFanStyle.qml");
        if (id === "cinema")  return Qt.resolvedUrl("../../wallpaper/styles/CinemaRibbonStyle.qml");
        if (id === "stack")   return Qt.resolvedUrl("../../wallpaper/styles/StackTossStyle.qml");
        return Qt.resolvedUrl("../../wallpaper/styles/TriWingStyle.qml");
    }

    property var previewItems: []

    function rebuildItems() {
        const list = [];
        const seen = {};

        function pushPath(fullPath, fileName) {
            if (!fullPath || seen[fullPath] || list.length >= 7) return;
            seen[fullPath] = true;
            const url = toFileUrl(fullPath);
            const name = fileName || String(fullPath).split("/").pop() || "Wallpaper";
            list.push({
                fileName: name,
                title: cleanTitle(name),
                filePath: fullPath,
                fileUrl: url,
                thumbUrl: url,
                fullUrl: url,
                posterUrl: url,
                isVideo: false,
                isAnserin: false
            });
        }

        // Put the user's current live wallpaper in the hero center slot first
        if (currentBackdropPath) {
            pushPath(currentBackdropPath, String(currentBackdropPath).split("/").pop());
        }

        // Fill remaining slots with real images from the user's wallpaper directory
        if (wallFolder.status === FolderListModel.Ready) {
            for (let i = 0; i < wallFolder.count && list.length < 7; i++) {
                const fPath = String(wallFolder.get(i, "filePath") || "");
                const fName = String(wallFolder.get(i, "fileName") || "");
                if (fPath) pushPath(fPath, fName);
            }
        }

        // Fallback to cached thumbnails if user has fewer than 5 local images
        if (list.length < 5 && thumbFolder.status === FolderListModel.Ready) {
            for (let j = 0; j < thumbFolder.count && list.length < 7; j++) {
                const tPath = String(thumbFolder.get(j, "filePath") || "");
                const tName = String(thumbFolder.get(j, "fileName") || "");
                if (tPath) pushPath(tPath, tName);
            }
        }

        previewItems = list;
        previewStage.dataRev++;
    }

    FolderListModel {
        id: wallFolder
        folder: root.isActive && root.wallDir ? root.toFileUrl(root.wallDir) : ""
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.avif", "*.bmp"]
        showDirs: false
        onStatusChanged: if (status === FolderListModel.Ready) root.rebuildItems()
        onCountChanged: if (status === FolderListModel.Ready) root.rebuildItems()
    }

    FolderListModel {
        id: thumbFolder
        folder: (root.isActive && root.previewItems.length < 5)
            ? root.toFileUrl(Caching.getCacheDir("thumbnails") + "/large")
            : ""
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp"]
        showDirs: false
        onStatusChanged: if (status === FolderListModel.Ready) root.rebuildItems()
    }

    Component.onCompleted: rebuildItems()
    onCurrentBackdropPathChanged: if (isActive) rebuildItems()
    onIsActiveChanged: if (isActive && previewItems.length === 0) rebuildItems()

    // Lightweight read-only stage contract matching ShortcutStage.qml for all 6 real styles
    QtObject {
        id: previewStage
        readonly property var hostWin: null
        readonly property bool active: root.isActive
        readonly property string styleId: root.sid
        readonly property real openProgress: 1.0
        readonly property string category: "Images"
        readonly property string colorFilter: ""
        readonly property bool colorFilterSupported: true
        readonly property bool isLight: ThemeBackend.base.r * 0.299 + ThemeBackend.base.g * 0.587 + ThemeBackend.base.b * 0.114 > 0.5
        readonly property real pixelScale: 0.45
        readonly property string playingFileName: ""
        readonly property bool userBrowsed: true
        readonly property int virtualPos: 0
        readonly property int lastStepDir: 0
        property int dataRev: 0

        readonly property var items: root.previewItems
        readonly property int itemCount: items ? items.length : 0
        readonly property int activeIndex: itemCount > 0 ? 0 : -1
        readonly property var currentItem: itemCount > 0 ? items[0] : null
        readonly property var categoryDefs: [
            { id: "Images",  label: "Images",  icon: "󰋩" },
            { id: "Video",   label: "Video",   icon: "󰐊" },
            { id: "Anserin", label: "Anserin", icon: "󰓎" },
            { id: "Fav",     label: "Fav",     icon: "󰋑" }
        ]

        function s(v) { return v; }
        function itemForVirtual(vIndex) {
            const n = itemCount;
            if (n <= 0) return null;
            const idx = ((vIndex % n) + n) % n;
            return items[idx] || null;
        }
        function isFavorite(fileName) { return false; }
        function toggleFavorite(fileName) {}
        function openSettings(fileName) {}
        function toggleVideoFor(item, videoOutput) {}
        function applyFromItem(item, sourceItem) {}
        function step(delta) {}
        function setCategory(cat) {}
        function pickColor(name) {}
    }

    ClippingRectangle {
        id: frame
        anchors.fill: parent
        radius: 13
        color: "#090b12"

        // Scaled 1280x720 real desktop + real Wallpaper Switcher style overlay
        Item {
            id: virtualDesktop
            width: 1280
            height: 720
            transformOrigin: Item.TopLeft
            scale: frame.width / 1280
            enabled: false

            // Real current desktop wallpaper backdrop (gives authentic look for every style)
            Image {
                anchors.fill: parent
                source: root.isActive && root.currentBackdropPath ? root.toFileUrl(root.currentBackdropPath) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                sourceSize.width: 480
                sourceSize.height: 270
            }

            // Subtle dark overlay scrim matching ShortcutStage (Half-Orbital paints its own backdrop)
            Rectangle {
                anchors.fill: parent
                visible: root.sid !== "orbital"
                color: Qt.rgba(0.03, 0.04, 0.07, 0.56)
            }

            // Real style component loaded strictly on demand (1 at a time)
            Loader {
                id: styleLoader
                anchors.fill: parent
                active: root.isActive && root.previewItems.length > 0
                asynchronous: false
                onActiveChanged: if (!active) setSource("")
                Component.onCompleted: syncStyle()
                function syncStyle() {
                    if (!root.isActive || root.previewItems.length === 0) {
                        setSource("");
                        return;
                    }
                    const u = root.styleUrlFor(root.sid);
                    if (source !== u) setSource(u, { stage: previewStage });
                }
            }

            Connections {
                target: root
                function onSidChanged() { styleLoader.syncStyle(); }
                function onIsActiveChanged() { styleLoader.syncStyle(); }
                function onPreviewItemsChanged() {
                    if (root.previewItems.length > 0 && styleLoader.source.toString() === "") {
                        styleLoader.syncStyle();
                    }
                }
            }
        }
    }
}
