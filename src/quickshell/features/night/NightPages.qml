import QtQuick
import Quickshell.Widgets
import "../../"
import "../panel/pages" as Pages
import "../launcher" as Launcher
import "."

// What the Hub shows, in any night look. What it is and does is BlankPanel's (hub). A page drawn for these looks is
// 428 wide; the File page and a module in another style (Edit module) come as they are and need more room (`wide`).
Item {
    id: view
    property var hub
    property bool shown: true            // false: nothing is loaded
    property bool floating: false        // on the open sky, not in a window
    property var corners: [0, 0, 0, 0]   // the window's, when it is in one (it fills it from its left end to `x + width`)
    readonly property var fileItem: file.item
    readonly property string at: hub.order[hub.page] || ""
    readonly property var drawn: ({ user: user, system: system, music: music, weather: weather, network: network, launcher: apps, wallpaper: walls, timer: timer, calculator: calc })
    readonly property var full: ({ user: "pages/UserPage.qml", system: "pages/SystemPage.qml", music: "pages/MusicHostPage.qml", weather: "pages/WeatherHostPage.qml", network: "pages/NetworkHostPage.qml", launcher: "pages/LauncherHostPage.qml", wallpaper: "pages/WallpaperHostPage.qml", timer: "pages/TimerHostPage.qml" })
    // a module is drawn for these looks unless Edit module picked another of its styles
    function isOwn(id) { return !drawn[id] || (full[id] !== undefined && PanelLayout.style(id) !== "horizon"); }
    readonly property bool own: isOwn(at)
    readonly property bool wide: hub.fileMode || own || Boolean(currentItem && currentItem.wide)
    property Item currentItem: null
    function letGo() { hub.launcherTyping = false; hub.pageTyping = false; }
    onShownChanged: if (!shown) letGo()

    // the places and drives (including unmounted removable drives), which stand where the modules do in File mode
    readonly property var places: {
        const out = [{ name: "Home" }, { name: "Downloads" }, { name: "Pictures" }, { name: "Videos" }, { name: "Trash" }].map((x, i) => ({ name: x.name, icon: hub.filePlaces[i].glyph, path: hub.filePlaces[i].path, isDrive: false, dev: "", removable: false }));
        for (let i = 0; i < hub.drives.count; i++) {
            const d = hub.drives.get(i);
            if (d.leaving) continue;
            const nm = d.mount === "/" ? "This disk" : (d.mount !== "" ? d.mount.split("/").pop() : (d.dev ? d.dev.split("/").pop() : "Drive"));
            out.push({ name: nm, icon: d.removable ? "\u{F0553}" : "\u{F02CA}", path: d.mount || "", isDrive: true, dev: d.dev || "", removable: Boolean(d.removable) });
        }
        return out;
    }
    readonly property int place: {
        let bestAt = -1, best = -1;
        places.forEach((p, i) => { if (p.path !== "" && (hub.filePath === p.path || hub.filePath.startsWith(p.path === "/" ? "/" : p.path + "/")) && p.path.length > best) { bestAt = i; best = p.path.length; } });
        return bestAt;
    }
    function pickPlace(i) {
        const p = places[i];
        if (!p) return;
        if (p.isDrive && file.item) file.item.openDrive(p.dev, p.path);
        else if (p.path !== "") hub.fileGo(p.path);
    }
    function menuPlace(i, srcItem) {
        const p = places[i];
        if (!p || !p.isDrive || !p.removable || !file.item) return;
        const pt = srcItem ? srcItem.mapToItem(file.item, 0, srcItem.height / 2) : Qt.point(0, 120);
        file.item.driveMenu(p.dev, p.path, pt.y);
    }
    Connections {
        target: view.hub ? view.hub.drives : null
        ignoreUnknownSignals: true
        function onDataChanged() { Qt.callLater(view.pruneDrives); }
        function onRowsInserted() { Qt.callLater(view.pruneDrives); }
    }
    function pruneDrives() {
        if (!hub || !hub.drives) return;
        for (let i = hub.drives.count - 1; i >= 0; i--) {
            const d = hub.drives.get(i);
            if (d && d.leaving) hub.devGone(d.dev);
        }
    }

    // 2-page LRU cache for Night pages (matches BlankPanel.visitedPages + networkPowerBusy guard; zero FBO churn)
    Repeater {
        id: pageRep
        model: view.hub.order
        Loader {
            id: slot
            required property string modelData
            required property int index
            readonly property bool isCurrent: index === view.hub.page
            readonly property bool slotOwn: view.isOwn(modelData)
            readonly property bool tall: Boolean(item && item.tall)
            x: tall ? -12 : 0; width: tall ? 452 : 428
            y: tall ? 56 : Math.max(40, (view.height - height) / 2 - 22)
            height: tall ? view.height - 116 : (item ? item.implicitHeight : 0)
            readonly property bool keepAlive: isCurrent || Boolean(view.hub.visitedPages && view.hub.visitedPages[modelData]) || (modelData === "network" && PanelLayout.networkPowerBusy)
            active: view.hub.built && view.shown && !slotOwn && keepAlive
            visible: !view.hub.fileMode && !slotOwn && isCurrent
            asynchronous: true
            sourceComponent: view.drawn[modelData] || null
            readonly property bool on: view.hub.visible && view.shown && visible && view.hub.introContent > 0
            readonly property rect frame: view.floating ? Qt.rect(0, 0, 0, 0) : Qt.rect(-view.x - x, -y, view.x + view.width, view.height)
            onLoaded: {
                if (!item) return;
                if ("active" in item) item.active = Qt.binding(() => slot.on);
                if ("frame" in item) item.frame = Qt.binding(() => slot.frame);
                if (isCurrent) view.currentItem = item;
            }
            onIsCurrentChanged: if (isCurrent) { view.letGo(); view.currentItem = item; }
            onItemChanged: if (isCurrent) view.currentItem = item
        }
    }
    // a module's own page, and the File page, drawn by the theme
    Item {
        id: guest
        x: 0; y: Math.max(66, (view.height - height) / 2 - 12)
        width: view.hub.s(565); height: view.hub.s(525)
        readonly property bool light: (0.2126 * ThemeBackend.base.r + 0.7152 * ThemeBackend.base.g + 0.0722 * ThemeBackend.base.b) > 0.5
        visible: view.hub.fileMode || view.own
        Rectangle { anchors.fill: parent; anchors.margins: view.hub.fileMode ? -8 : 0; radius: view.hub.fileMode ? 24 : 18; color: ThemeBackend.base; visible: guest.light && (view.hub.fileMode || view.floating) }
        ClippingRectangle {
            anchors.fill: parent
            radius: (view.hub.fileMode || view.floating) ? 18 : 0
            color: "transparent"
            Loader {
                id: module
                anchors.fill: parent
                asynchronous: true
                active: view.hub.built && view.shown && view.own && !view.hub.fileMode && view.full[view.at] !== undefined
                source: active ? Qt.resolvedUrl("../panel/" + view.full[view.at]) : ""
                opacity: status === Loader.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 280 } }
                onLoaded: {
                    if ("panel" in item) item.panel = view.hub;
                    if ("screenName" in item) item.screenName = Qt.binding(() => view.hub.screenName);
                    if ("active" in item) item.active = Qt.binding(() => view.hub.visible && !view.hub.fileMode);
                    if ("frameless" in item) item.frameless = Qt.binding(() => !view.floating);
                }
            }
        }
        Loader {
            id: file
            anchors.fill: parent
            asynchronous: true
            active: view.shown && (view.hub.fileMode || view.hub.fileT > 0)
            visible: view.hub.fileMode
            opacity: view.hub.fileT
            onActiveChanged: if (active) setSource(Qt.resolvedUrl("../panel/FilePage.qml"), { panel: view.hub })
            onLoaded: {
                item.active = Qt.binding(() => view.hub.visible && view.hub.fileMode);
                if (view.hub.fileMode) item.forceActiveFocus();
            }
        }
    }
    // where the File page is
    Flickable {
        visible: view.hub.fileMode
        x: -8; y: guest.y - 52; width: guest.width; height: 40
        contentWidth: crumbs.width; contentX: Math.max(0, contentWidth - width)
        clip: true; boundsBehavior: Flickable.StopAtBounds
        Row {
            id: crumbs
            Repeater {
                model: view.hub.crumbs
                NightButton { required property string label; required property string path; required property int index; hug: 9; text: (index > 0 ? "/  " : "") + label; on: false; onClicked: view.hub.fileGo(path) }
            }
        }
    }
    Component { id: user; HorizonUser { hub: view.hub; open: view.floating } }
    Component { id: system; HorizonSystem { hub: view.hub } }
    Component { id: music; HorizonMusic { hub: view.hub } }
    Component { id: weather; HorizonWeather { hub: view.hub; corners: view.corners } }
    Component { id: network; HorizonNetwork { hub: view.hub; corners: view.corners } }
    Component { id: timer; HorizonTimer { hub: view.hub } }
    Component {
        id: apps
        Launcher.LauncherContent {
            readonly property bool tall: true
            night: true
            autoFocus: false
            onSearchFocusedChanged: view.hub.launcherTyping = searchFocused
            onCloseRequested: view.hub.closePanel()
        }
    }
    Component {
        id: walls
        HorizonWallpaper {
            hub: view.hub
        }
    }
    Component {
        id: calc
        Item {
            id: calcWrap
            property bool active: false
            readonly property bool wide: Boolean(pad.item && (pad.item.advanced || pad.item.converter))
            implicitHeight: wide ? view.hub.s(500) : 560
            Rectangle { anchors.fill: pad; anchors.margins: -8; radius: 24; color: ThemeBackend.base; visible: parent.wide && guest.light }
            Loader {
                id: pad
                property var scaleFunc: v => view.hub.s(v) * (parent.wide ? (item && item.converter ? 1.1 : 0.95) : 1)
                property string activeEdge: "left"
                property bool isCurrentTarget: calcWrap.active
                width: parent.wide ? view.hub.s(551) : 428
                height: parent.height
                source: Qt.resolvedUrl("../quickactions/actions/Calculator.qml")
                onLoaded: item.night = true
            }
        }
    }
}
