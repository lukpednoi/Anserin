import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../../"
import "../../ui"
import "."

// Horizon style for Wallpaper: current wallpaper hero at top, Pictures / Live / Anserin tabs, slim colour spectrum bar,
// and a fast 2-column gallery with zero offscreen FBO lag. Works natively in Night Hub and inside Default Hub.
Item {
    id: page
    property var hub: null
    property bool active: false
    property bool preview: false
    readonly property bool tall: true
    implicitWidth: 428; implicitHeight: 620

    readonly property string srcDir: {
        const dummy = Config.rawSettings;
        return Config.getSetting("wallpaperDir", "") || Config.getSetting("wallpaper_dir", "") || Quickshell.env("WALLPAPER_DIR")
               || (Quickshell.env("HOME") + "/Pictures/Wallpapers");
    }
    readonly property var bucketOrder: ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Pink", "Brown", "Black", "Gray", "White"]

    property var items: []
    property string pendingPath: ""
    property string kind: "images"
    readonly property bool videos: kind === "videos"
    property string litColor: ""
    property bool anchoring: false

    readonly property string activePath: {
        const paths = Wallpaper.screenWallpaperPaths || {};
        for (const k in paths) if (paths[k]) return String(paths[k]);
        return "";
    }
    readonly property var activeItem: {
        if (!activePath) return null;
        for (let i = 0; i < items.length; i++) if (items[i].filePath === activePath) return items[i];
        return null;
    }
    readonly property var activeAnserinItem: AnserinWallpapers.findByPath(activePath)
    readonly property string heroUrl: {
        if (activeAnserinItem && activeAnserinItem.previewUrl) return activeAnserinItem.previewUrl;
        if (activeItem && activeItem.url) return activeItem.url;
        if (activePath && /\.(mp4|mkv|mov|webm)$/i.test(activePath)) {
            const p = Wallpaper.posterPathFor(activePath);
            if (p !== "") return "file://" + p;
            return "file://" + Caching.getCacheDir("wallpaper") + "/current_wallpaper.png";
        }
        if (activePath && !AnserinWallpapers.isAnserinPath(activePath)) return "file://" + activePath;
        return "";
    }
    readonly property string heroName: {
        if (activeAnserinItem && activeAnserinItem.name) return activeAnserinItem.name;
        if (!activePath) return "No wallpaper";
        const base = activePath.split("/").pop();
        return base.replace(/\.[^.]+$/, "");
    }

    function inUseNow(path) {
        const paths = Wallpaper.screenWallpaperPaths || {};
        for (const k in paths) if (paths[k] === path) return true;
        return false;
    }
    function inUse(path) { return inUseNow(path) || path === pendingPath; }

    ListModel { id: shown }
    function sync() {
        let want;
        if (kind === "anserin") {
            want = (AnserinWallpapers.items || []).map(it => ({
                filePath: String(it.filePath || ""),
                url: String(it.previewUrl || ""),
                poster: String(it.previewPath || ""),
                isVideo: false,
                isAnserin: true,
                hex: String(it.accent || "#5ef5e8"),
                bucket: ""
            }));
        } else {
            want = items.filter(it => it.isVideo === (kind === "videos") && !inUse(it.filePath));
        }
        const keep = {};
        for (const it of want) keep[it.filePath] = true;
        for (let i = shown.count - 1; i >= 0; i--) if (!keep[shown.get(i).filePath]) shown.remove(i);
        for (let i = 0; i < want.length; i++) {
            if (i < shown.count && shown.get(i).filePath === want[i].filePath) continue;
            let at = -1;
            for (let k = i + 1; k < shown.count; k++) if (shown.get(k).filePath === want[i].filePath) { at = k; break; }
            if (at >= 0) shown.move(at, i, 1);
            else shown.insert(i, want[i]);
        }
    }
    function load(data) {
        if (!data || !Array.isArray(data.items)) return;
        const pics = [], vids = [];
        for (const it of data.items) {
            if (!it || !it.filePath) continue;
            const video = !!it.isVideo || /\.(mp4|mkv|mov|webm)$/i.test(it.filePath);
            const bucket = it.bucket === "Monochrome" ? "Gray" : (it.bucket || "Gray");
            const row = {
                filePath: String(it.filePath),
                url: String(video ? (it.posterUrl || "") : (it.thumbUrl || it.fileUrl || ("file://" + it.filePath))),
                poster: String(it.posterPath || ""),
                isVideo: video,
                isAnserin: false,
                hex: String(it.hex || "#808080"),
                bucket: video ? "" : bucket
            };
            (video ? vids : pics).push(row);
        }
        const rank = b => { const i = bucketOrder.indexOf(b); return i < 0 ? bucketOrder.length : i; };
        pics.sort((a, b) => rank(a.bucket) - rank(b.bucket) || a.filePath.localeCompare(b.filePath));
        vids.sort((a, b) => a.filePath.localeCompare(b.filePath));
        Wallpaper.registerPosters(vids);
        items = pics.concat(vids);
        sync();
    }

    Process {
        id: indexer
        command: (CoreTools.core ? [CoreTools.wallpaperBin, "index"] : ["python3", Caching.anserinDir + "/scripts/wallpaper/indexer.py"])
                     .concat([page.srcDir, Caching.getCacheDir("wallpaper"), Caching.getRunDir("wallpaper")])
        stdout: StdioCollector {
            onStreamFinished: { try { page.load(JSON.parse(this.text.trim())); } catch (e) {} }
        }
    }
    onActiveChanged: if (active) { indexer.running = false; indexer.running = true; AnserinWallpapers.refresh(); } else { scrollAnim.stop(); }
    Component.onCompleted: if (active || preview) { indexer.running = true; }
    Connections {
        target: AnserinWallpapers
        function onItemsChanged() { if (page.kind === "anserin") page.sync(); }
    }
    Connections {
        target: Wallpaper
        function onScreenWallpaperPathsChanged() {
            if (page.pendingPath !== "" && page.inUseNow(page.pendingPath)) page.pendingPath = "";
            page.sync();
        }
    }

    function pick(index) {
        if (preview || pendingPath !== "" || index < 0 || index >= shown.count) return;
        const it = shown.get(index);
        if (it.isAnserin) {
            ThemeReveal.markHere();
            Wallpaper.setWallpaper("all", it.filePath, "");
            Sounds.playSfx("reusables/clickbutton/click.wav");
            return;
        }
        pendingPath = it.filePath;
        if (it.isVideo && it.poster !== "") Wallpaper.registerPoster(it.filePath, it.poster);
        ThemeReveal.markHere();
        Wallpaper.setWallpaper("all", it.filePath, "");
        pendingGuard.restart();
        Sounds.playSfx("reusables/clickbutton/click.wav");
    }
    Timer { id: pendingGuard; interval: 2500; onTriggered: { page.pendingPath = ""; page.sync(); } }

    function bucketAtTop() {
        const i = grid.indexAt(12, grid.contentY + 12);
        return i >= 0 && i < shown.count ? shown.get(i).bucket : litColor;
    }
    function scrollTo(name) {
        for (let i = 0; i < shown.count; i++) {
            if (shown.get(i).bucket !== name) continue;
            const target = Math.max(grid.originY, Math.min(grid.originY + Math.max(0, grid.contentHeight - grid.height),
                                                          grid.originY + Math.floor(i / 2) * grid.cellHeight));
            litColor = name;
            anchoring = true;
            scrollAnim.stop(); scrollAnim.to = Math.max(grid.originY, target); scrollAnim.restart();
            return;
        }
    }
    NumberAnimation { id: scrollAnim; target: grid; property: "contentY"; duration: 360; easing.type: Easing.OutCubic; onStopped: page.anchoring = false }
    onKindChanged: { scrollAnim.stop(); anchoring = false; shown.clear(); sync(); grid.positionViewAtBeginning(); }

    // ---------- 1. Current Wallpaper Hero ----------
    ClippingRectangle {
        id: hero
        width: parent.width; height: 156
        radius: 18
        color: Night.veil
        Image {
            anchors.fill: parent
            source: page.heroUrl
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(560, 280)
            asynchronous: true; mipmap: true
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(7 / 255, 9 / 255, 14 / 255, 0.08) }
                GradientStop { position: 0.55; color: Qt.rgba(7 / 255, 9 / 255, 14 / 255, 0.18) }
                GradientStop { position: 1.0; color: Qt.rgba(7 / 255, 9 / 255, 14 / 255, 0.86) }
            }
        }
        Rectangle {
            anchors.fill: parent; radius: 18; color: "transparent"
            border.width: 1; border.color: Qt.alpha(Night.pale, 0.22)
        }
        Row {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: 14; spacing: 10
            Column {
                width: parent.width - (liveTag.visible ? liveTag.width + 10 : 0) - (heroGear.visible ? heroGear.width + 10 : 0)
                NightText { text: "Current wallpaper"; font.pixelSize: 12; color: Night.accent; weight: Font.Medium }
                NightText { width: parent.width; text: page.heroName; font.pixelSize: 16; weight: Font.Medium; color: Night.text }
            }
            Rectangle {
                id: liveTag
                visible: Boolean((page.activeItem && page.activeItem.isVideo) || page.activeAnserinItem)
                anchors.bottom: parent.bottom
                width: liveLbl.implicitWidth + 16; height: 24; radius: 12
                color: Qt.alpha(Night.accent, 0.24)
                NightText { id: liveLbl; anchors.centerIn: parent; text: page.activeAnserinItem ? "Anserin" : "Live"; font.pixelSize: 12; weight: Font.Medium; color: Night.text }
            }
            Rectangle {
                id: heroGear
                visible: Boolean(page.activeAnserinItem) && !page.preview
                anchors.bottom: parent.bottom
                width: 28; height: 28; radius: 14
                color: heroGearMa.containsMouse ? Night.accent : Qt.rgba(7 / 255, 9 / 255, 14 / 255, 0.72)
                border.width: 1
                border.color: heroGearMa.containsMouse ? Night.accent : Qt.alpha(Night.pale, 0.30)
                Behavior on color { ColorAnimation { duration: 150 } }
                NightIcon { anchors.centerIn: parent; text: "󰒓"; font.pixelSize: 14; color: heroGearMa.containsMouse ? Night.ink : Night.text }
                MouseArea {
                    id: heroGearMa
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Sounds.playSfx("reusables/clickbutton/click.wav");
                        AnserinWallpapers.openSettings(page.activePath, page.hub && page.hub.screenName ? page.hub.screenName : "");
                    }
                }
            }
        }
    }

    // ---------- 2. Pictures / Live / Anserin Tabs + Count ----------
    Item {
        id: bar
        y: hero.height + 10
        width: parent.width; height: 40
        NightPageTabs {
            names: ["Pictures", "Live", "Anserin"]
            current: page.kind === "anserin" ? 2 : (page.kind === "videos" ? 1 : 0)
            onPicked: (i) => page.kind = (i === 2 ? "anserin" : (i === 1 ? "videos" : "images"))
        }
        NightText {
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            text: shown.count + (page.kind === "anserin" ? " anserin" : (page.kind === "videos" ? " live" : " walls"))
            font.pixelSize: 13; color: Night.sub
            font.features: ({ "tnum": 1 })
        }
    }

    // ---------- 3. Slim Color Spectrum Bar ----------
    WallpaperColorBar {
        id: colorRow
        y: bar.y + bar.height + 6
        width: parent.width
        current: page.kind === "images" ? page.litColor : ""
        active: page.kind === "images"
        opacity: page.kind === "images" ? 1 : 0.25
        Behavior on opacity { NumberAnimation { duration: 200 } }
        scaler: function(v) { return v * 0.82; }
        onPicked: (name) => page.scrollTo(name)
    }

    // ---------- 4. Fast 2-Column Gallery (zero FBO lag) ----------
    readonly property real gap: 10
    GridView {
        id: grid
        y: colorRow.y + colorRow.height + 12
        width: parent.width + page.gap
        height: Math.max(120, parent.height - y)
        clip: true
        cellWidth: width / 2
        cellHeight: Math.round((cellWidth - page.gap) * 0.62) + page.gap
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 3400
        maximumFlickVelocity: 4000
        cacheBuffer: 360
        bottomMargin: 28
        model: shown
        onContentYChanged: if (!page.anchoring) page.litColor = page.bucketAtTop()
        onCountChanged: if (!page.anchoring) Qt.callLater(() => page.litColor = page.bucketAtTop())

        property real scrollGoal: 0
        NumberAnimation { id: smoothScroll; target: grid; property: "contentY"; duration: 220; easing.type: Easing.OutCubic }
        onMovementStarted: smoothScroll.stop()
        WheelHandler {
            target: null
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: (e) => {
                const maxY = Math.max(0, grid.contentHeight - grid.height);
                if (maxY <= 0) return;
                scrollAnim.stop(); page.anchoring = false;
                const hasPx = e.pixelDelta && e.pixelDelta.y !== 0;
                const ay = e.angleDelta ? e.angleDelta.y : 0;
                const discrete = !hasPx || (Math.abs(ay) >= 120 && Math.abs(ay) % 120 === 0);
                if (discrete) {
                    const base = smoothScroll.running ? grid.scrollGoal : grid.contentY;
                    grid.scrollGoal = Math.max(0, Math.min(maxY, base - (ay / 120) * 160));
                    smoothScroll.stop();
                    smoothScroll.to = grid.scrollGoal;
                    smoothScroll.start();
                } else {
                    smoothScroll.stop();
                    grid.contentY = Math.max(0, Math.min(maxY, grid.contentY - e.pixelDelta.y));
                    grid.scrollGoal = grid.contentY;
                }
                e.accepted = true;
            }
        }
        add: Transition { NumberAnimation { properties: "opacity"; from: 0; to: 1; duration: 240; easing.type: Easing.OutCubic } }
        displaced: Transition { NumberAnimation { properties: "x,y"; duration: 320; easing.type: Easing.OutCubic } }

        delegate: Item {
            id: cell
            required property int index
            required property string filePath
            required property string url
            required property bool isVideo
            required property bool isAnserin
            readonly property bool isActiveWall: {
                const _p = Wallpaper.screenWallpaperPaths;
                return page.inUseNow(cell.filePath);
            }
            width: grid.cellWidth - page.gap
            height: grid.cellHeight - page.gap

            ClippingRectangle {
                id: tile
                anchors.fill: parent
                radius: 14
                color: Night.veil
                scale: ma.pressed ? 0.96 : (ma.containsMouse ? 1.028 : 1.0)
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Image {
                    anchors.fill: parent
                    source: cell.url
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(340, 220)
                    asynchronous: true; mipmap: true
                }
                Rectangle {
                    anchors.fill: parent; radius: 14; color: "transparent"
                    border.width: (ma.containsMouse || cell.isActiveWall) ? 1.5 : 1
                    border.color: (ma.containsMouse || cell.isActiveWall) ? Night.accent : Qt.rgba(1, 1, 1, 0.08)
                    Behavior on border.color { ColorAnimation { duration: 180 } }
                }
                Rectangle {
                    visible: cell.isVideo
                    anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 8
                    width: 22; height: 22; radius: 11; color: Qt.rgba(7 / 255, 9 / 255, 14 / 255, 0.72)
                    NightIcon { anchors.centerIn: parent; text: "󰐊"; font.pixelSize: 13; color: Night.text }
                }
                MouseArea {
                    id: ma
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: page.pick(cell.index)
                }
                Rectangle {
                    visible: cell.isAnserin && !page.preview
                    anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
                    width: 26; height: 26; radius: 13
                    color: cellGearMa.containsMouse ? Night.accent : Qt.rgba(7 / 255, 9 / 255, 14 / 255, 0.78)
                    border.width: 1
                    border.color: cellGearMa.containsMouse ? Night.accent : Qt.alpha(Night.pale, 0.28)
                    opacity: (ma.containsMouse || cellGearMa.containsMouse || cell.isActiveWall) ? 1 : 0.72
                    Behavior on color { ColorAnimation { duration: 140 } }
                    NightIcon { anchors.centerIn: parent; text: "󰒓"; font.pixelSize: 13; color: cellGearMa.containsMouse ? Night.ink : Night.text }
                    MouseArea {
                        id: cellGearMa
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Sounds.playSfx("reusables/clickbutton/click.wav");
                            AnserinWallpapers.openSettings(cell.filePath, page.hub && page.hub.screenName ? page.hub.screenName : "");
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        visible: grid.contentHeight > grid.height + 4 && !grid.atYEnd
        anchors.bottom: grid.bottom; anchors.left: parent.left; anchors.right: parent.right
        height: 44; z: 3; enabled: false
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(Night.ink, 0) }
            GradientStop { position: 1; color: Qt.alpha(Night.ink, 0.82) }
        }
    }

    NightText {
        anchors.centerIn: grid
        visible: shown.count === 0 && !indexer.running
        text: page.kind === "anserin" ? "No Anserin wallpapers" : (page.kind === "videos" ? "No live wallpapers" : "No wallpapers")
        color: Night.sub
    }
}
