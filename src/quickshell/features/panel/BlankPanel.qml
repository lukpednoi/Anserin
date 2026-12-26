import QtQuick
import QtQuick.Controls as QQC
import Quickshell
import Quickshell.Io
import "../../"
import "."
import "../../ui"

// Panel on the left screen edge, joined to the screen frame like the Control Center. Opened by hovering the
// middle of that edge, and hides again when the pointer leaves, using the Control Center's auto-hide settings.
// A topbar and a right sidebar form one L-shaped piece around the page. The sidebar holds the modules chosen in
// Edit module (PanelLayout), one per page; a click on one, or a wheel click over the sidebar, changes page.
// The starred module opens first every time; without a star the panel reopens on the page used last.
Item {
    id: root
    // what the GlassFill tiles inside refract: the panel's own glass (EdgeBackground), as the bar does
    readonly property Item glassBackdropItem: (look.item && !root.night && look.item.glassBackdrop) ? look.item.glassBackdrop : null
    visible: false
    focus: true
    enabled: visible

    function s(v) { return Scaler.s(v); }

    // Style B (Kinetic Light-Rail) palette + spring trackers
    readonly property bool darkMode: (0.2126 * ThemeBackend.base.r + 0.7152 * ThemeBackend.base.g + 0.0722 * ThemeBackend.base.b) < 0.5
    readonly property color cAccent: ThemeBackend.mauve
    readonly property color cAccent2: ThemeBackend.peach
    readonly property color cOnAccent: {
        const lum = 0.2126 * cAccent.r + 0.7152 * cAccent.g + 0.0722 * cAccent.b;
        return lum > 0.52 ? "#0b0e14" : "#ffffff";
    }

    readonly property var settings: Config.getSetting("controlcenter", null)
    readonly property bool autoHideEnabled: !settings || settings.autohide !== false
    readonly property int autoHideDelay: (settings && !isNaN(parseInt(settings.autohideDelay))) ? Math.max(300, parseInt(settings.autohideDelay)) : 1200
    property bool hoverSeen: false
    // a list dropped down from a choice (Dropdown's Popup) is drawn in the window's overlay, not in the panel, so the
    // pointer on it has left the panel as far as panelHover knows: auto-hide waits while one is open
    readonly property bool popupOpen: {
        const overlay = QQC.Overlay.overlay;
        if (!overlay) return false;
        for (let i = 0; i < overlay.children.length; i++) if (overlay.children[i].visible) return true;
        return false;
    }
    property real introContent: 0
    // Opened from the workspace capsule (which has unfolded into this shape): the content fades in.
    property real contentShown: 1
    // Opened from the workspace capsule: all but invisible for a moment (drawn, so the blurred wallpaper and the
    // rest are ready, while Hyprland's layer fade-in runs), then it takes the workspaces and slides out from under
    // them as it does when opened from the edge; the capsule goes once the slide is done.
    property bool awaitingUnfold: false
    property bool fromCapsule: false
    // where this panel starts on the screen: the main window begins inside the screen frame. The workspaces are
    // laid out from the screen edge, as the capsule (its own window at x 0) has them.
    readonly property real screenX: typeof masterWindow !== "undefined" ? masterWindow.frameInset : 0
    property var exitCallback: null

    // ---------- pages ----------
    readonly property var order: PanelLayout.order
    readonly property int pageCount: order.length
    function pageOf(id) { return order.indexOf(id); }
    // the open panel asked for a page (Main.qml gotoTab)
    function gotoTab(id) { const i = pageOf(id); if (i === page && look.item) look.item.reveal(); if (i !== -1) setPage(i); }
    readonly property int launcherPageIndex: pageOf("launcher")
    readonly property int timerPageIndex: pageOf("timer")
    readonly property string screenName: typeof masterWindow !== "undefined" && masterWindow.screen ? masterWindow.screen.name : ""
    // the Launcher page's search field has focus: the panel stays open while the user types
    property bool launcherTyping: false

    // ---------- the File page (the folder button right of the pencil) ----------
    // On: the page shows FilePage at once, and the sidebar's modules slide down out while the places come down in
    // behind them; off: the places slide up out, the modules come back up, and the page in use shows again. The
    // panel always opens with it off (the starred module first, as ever). Where it is and the history live here, so
    // the topbar path and the places follow it; FilePage is loaded only while it is on (and its slide runs).
    readonly property string fileHome: Quickshell.env("HOME")
    readonly property string fileTrash: fileHome + "/.local/share/Trash/files"
    readonly property var filePlaces: [
        { glyph: "󱂵", path: fileHome },
        { glyph: "󰉍", path: fileHome + "/Downloads" },
        { glyph: "󰉏", path: fileHome + "/Pictures" },
        { glyph: "󱧺", path: fileHome + "/Videos" },
        { glyph: "󰩹", path: fileTrash }
    ]
    property bool fileMode: false
    property real fileT: 0
    property string filePath: fileHome
    property var fileHistory: []
    property var fileFuture: []
    property var fileClip: null            // cut or copied: { mode: "copy" | "move", paths: [...] }
    property bool fileTyping: false        // renaming: the panel stays open while the user types
    property bool pageTyping: false        // a page's own text field (Weather's event name) has focus: stays open too
    // the pages keep running while they fade out under the File page
    readonly property bool pagesShown: visible && fileT < 1
    NumberAnimation { id: fileSlide; target: root; property: "fileT"; duration: 320; easing.type: Easing.OutCubic }
    function toggleFile() {
        if (!visible) return;
        fileMode = !fileMode;
        if (look.item) look.item.changed();
        fileSlide.stop();
        fileSlide.to = fileMode ? 1 : 0;
        fileSlide.restart();
        if (fileMode) Qt.callLater(() => { if (look.item && look.item.fileItem) look.item.fileItem.forceActiveFocus(); });
    }
    ListModel { id: crumbModel }
    readonly property var crumbs: crumbModel
    readonly property var drives: devModel
    function syncCrumbs() {
        const next = fileMode || fileT > 0 ? crumbsFor(filePath) : [];
        let k = 0;
        while (k < next.length && k < crumbModel.count && crumbModel.get(k).path === next[k].path) k++;
        if (crumbModel.count > k) crumbModel.remove(k, crumbModel.count - k);
        for (let i = k; i < next.length; i++) crumbModel.append(next[i]);
    }
    onFilePathChanged: syncCrumbs()
    onFileModeChanged: syncCrumbs()
    onFileTChanged: if (fileT === 0) syncCrumbs()
    function fileGo(p) {
        if (p === filePath) return;
        fileHistory = fileHistory.concat([filePath]);
        fileFuture = [];
        filePath = p;
    }
    function fileBack() {
        if (!fileHistory.length) return;
        fileFuture = [filePath].concat(fileFuture);
        filePath = fileHistory[fileHistory.length - 1];
        fileHistory = fileHistory.slice(0, -1);
    }
    function fileForward() {
        if (!fileFuture.length) return;
        fileHistory = fileHistory.concat([filePath]);
        filePath = fileFuture[0];
        fileFuture = fileFuture.slice(1);
    }
    // ---------- drives under the places: the partition in use (/) and plugged-in drives ----------
    // Read by file_tool.py devices while the File page is on; `udisksctl monitor` says when a drive comes or goes (it
    // runs only then). A drive plugged in pops up from the sidebar's foot; one taken out drops back down and is gone.
    readonly property string fileTool: decodeURIComponent(Qt.resolvedUrl("file_tool.py").toString().replace(/^file:\/\//, ""))
    ListModel { id: devModel }      // { dev, mount, removable, fresh (pops up), leaving (drops down) }
    property bool devSynced: false   // the first read shows the drives already there without popping them up
    Process {
        id: devRead
        command: ["python3", root.fileTool, "devices"]
        stdout: StdioCollector { id: devOut }
        onExited: {
            let list = [];
            try { list = JSON.parse(devOut.text.trim()).devices || []; } catch (e) { return; }
            root.syncDevices(list);
        }
    }
    Process {
        id: devWatch
        running: root.visible && root.fileMode
        command: ["udisksctl", "monitor"]
        stdout: SplitParser { onRead: devRetry.restart() }
        onRunningChanged: if (running) devRetry.restart(); else root.devSynced = false
    }
    // a burst of udisks lines for one plug comes as one read
    Timer { id: devRetry; interval: 350; onTriggered: { devRead.running = false; devRead.running = true; } }
    function syncDevices(list) {
        const byDev = {};
        for (const d of list) byDev[d.dev] = d;
        for (let i = 0; i < devModel.count; i++) {
            const m = devModel.get(i), d = byDev[m.dev];
            if (d) { if (m.mount !== d.mount) devModel.setProperty(i, "mount", d.mount); if (m.leaving) devModel.setProperty(i, "leaving", false); }
            else if (!m.leaving) {
                devModel.setProperty(i, "leaving", true);
                if (m.mount !== "" && (filePath === m.mount || filePath.startsWith(m.mount + "/"))) fileGo(fileHome);
            }
            delete byDev[m.dev];
        }
        for (const dev in byDev) {
            const d = byDev[dev];
            devModel.append({ dev: d.dev, mount: d.mount, removable: d.removable, fresh: devSynced && d.removable, leaving: false });
        }
        devSynced = true;
    }
    // The wheel or a swipe over the sidebar steps through the places and the open drives, as it steps through the
    // modules (sideWheel, silent as there): one wheel click or one swipe is one place, stopping at either end. Inside a
    // folder the step starts from the place it is in.
    function stepPlace(dir) {
        const list = filePlaces.map(p => p.path);
        for (let i = 0; i < devModel.count; i++) {
            const d = devModel.get(i);
            if (!d.leaving && d.mount !== "") list.push(d.mount);
        }
        let at = -1, best = -1;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            const inside = filePath === p || filePath.startsWith(p === "/" ? "/" : p + "/");
            if (inside && p.length > best) { at = i; best = p.length; }
        }
        const next = Math.max(0, Math.min(list.length - 1, at + dir));
        if (next !== at) fileGo(list[next]);
    }
    function devGone(dev) { for (let i = 0; i < devModel.count; i++) if (devModel.get(i).dev === dev && devModel.get(i).leaving) { devModel.remove(i); return; } }
    function devIndexOfMount(p) { for (let i = 0; i < devModel.count; i++) if (devModel.get(i).mount !== "" && devModel.get(i).mount === p) return i; return -1; }

    // Edit module (what the sidebar holds); the panel comes back after it
    function editModules() { closePanel(); PanelLayout.startEdit(screenName); }
    function closePanel() {
        if (typeof masterWindow !== "undefined" && masterWindow.switchWidget) masterWindow.switchWidget("hidden", "");
    }
    // the topbar path: Home, the Trash or / first, then each folder down to this one
    function crumbsFor(p) {
        let base = "", first = "/";
        if (p === fileTrash || p.startsWith(fileTrash + "/")) { base = fileTrash; first = "Trash"; }
        else if (p === fileHome || p.startsWith(fileHome + "/")) { base = fileHome; first = "Home"; }
        const out = [{ label: first, path: base || "/" }];
        let cur = base;
        for (const part of p.slice(base.length).split("/").filter(x => x !== "")) {
            cur += "/" + part;
            out.push({ label: part, path: cur });
        }
        return out;
    }
    property int page: 0
    property int prevPage: 0
    property real pagePos: 0
    readonly property bool pageSliding: pageSlide.running
    // Built on demand per page: only the opening page loads on first open (no 9-page simultaneous freeze),
    // and while browsing, an LRU cap of 2 pages keeps back-and-forth instant without piling all 9 pages in RAM.
    property bool built: false
    // Built early while still hidden (Main.prewarmWidget on the edge hover): instantiate the starred page now
    // so the open only has to slide in an already-built panel. Main releases it again if it is never opened.
    function prewarm() {
        if (visible || built) return;
        built = true;
        const starred = pageOf(PanelLayout.star);
        if (starred !== -1) { pageSlide.stop(); page = starred; prevPage = starred; pagePos = starred; }
        markVisited(order[page]);
    }
    property var visitedPages: ({})
    property var visitedOrder: []
    readonly property int maxCachedPages: 2
    function markVisited(id) {
        if (!id) return;
        const nextOrder = visitedOrder.filter(x => x !== id);
        nextOrder.push(id);
        visitedOrder = nextOrder;
        if (!visitedPages[id]) {
            const next = Object.assign({}, visitedPages);
            next[id] = true;
            visitedPages = next;
        }
    }
    function pruneVisited() {
        if (pageSlide.running) return;
        const curId = order[page] || "";
        const keepOrder = visitedOrder.slice(-maxCachedPages);
        if (curId && keepOrder.indexOf(curId) === -1) keepOrder.push(curId);
        const trimmed = keepOrder.slice(-maxCachedPages);
        const keep = {};
        for (let i = 0; i < trimmed.length; i++) keep[trimmed[i]] = true;
        let changed = trimmed.length !== visitedOrder.length;
        if (!changed) {
            for (const k in visitedPages) if (!keep[k]) { changed = true; break; }
        }
        if (changed) {
            visitedOrder = trimmed;
            visitedPages = keep;
        }
    }
    Timer {
        id: pagePruneTimer
        interval: 800
        repeat: false
        onTriggered: root.pruneVisited()
    }
    Component.onDestruction: pagePruneTimer.stop()
    // quiet: wheel clicks and swipes change the page without the switch sound; clicks keep it.
    function setPage(next, quiet) {
        next = Math.max(0, Math.min(pageCount - 1, next));
        if (next === page) return;
        prevPage = page;
        markVisited(order[next]);
        page = next;
        if (!quiet) Sounds.playSfx("reusables/iconbutton/click.wav");
        if (look.item) look.item.changed();
        pagePruneTimer.stop();
        pageSlide.stop();
        pageSlide.to = next;
        pageSlide.restart();
    }

    NumberAnimation {
        id: pageSlide; target: root; property: "pagePos"; duration: 600; easing.type: Easing.OutBack; easing.overshoot: 1.0
        onRunningChanged: if (!running && root.visible && root.visitedOrder.length > root.maxCachedPages) pagePruneTimer.restart()
    }

    // a changed sidebar keeps the page in range
    onOrderChanged: { pageSlide.stop(); page = Math.max(0, Math.min(page, pageCount - 1)); prevPage = page; pagePos = page; }

    onVisibleChanged: {
        PanelLayout.panelShown = visible;
        if (!visible) PanelLayout.releaseStrip(workspaceSlot);
        if (visible) {
            fileSlide.stop();
            fileMode = false;
            fileT = 0;
            // a page asked for when opening (anserin msg open blankpanel network), else the starred module, without a slide
            const asked = typeof masterWindow !== "undefined" ? pageOf(masterWindow.activeArg) : -1;
            const starred = asked !== -1 ? asked : pageOf(PanelLayout.star);
            if (starred !== -1) { pageSlide.stop(); page = starred; prevPage = starred; pagePos = starred; }
            markVisited(order[page]);
            built = true;
            hoverSeen = pointerIn;
            Qt.callLater(() => { if (look.item) look.item.settle(); });
            closeSequence.stop();
            if (PanelLayout.expandFromCapsule) {
                PanelLayout.expandFromCapsule = false;
                intro.stop();
                awaitingUnfold = true;
                fromCapsule = true;
                introContent = 0.002;
                contentShown = 1;
                unfoldSafety.restart();
            } else {
                PanelLayout.expandFromCapsule = false;
                PanelLayout.hostStrip(workspaceSlot);
                PanelLayout.hideCapsule();
                awaitingUnfold = false;
                fromCapsule = false;
                contentShown = 1;
                introContent = 0;
                intro.restart();
            }
        } else {
            // closed: the File page goes off and is released (it opens again on the starred module)
            fileSlide.stop();
            fileMode = false;
            fileT = 0;
            intro.stop();
            closeSequence.stop();
            // closed before the capsule finished unfolding: the workspaces stay with the capsule
            awaitingUnfold = false;
            fromCapsule = false;
            unfoldSafety.stop();
            // Release off-screen visited pages immediately on hide so heavy pages (Wallpaper, System, etc.)
            // don't stay mounted; keep only the active page warm during Main's warm hold window.
            pagePruneTimer.stop();
            pageSlide.stop();
            prevPage = page;
            pagePos = page;
            const keep = {};
            const curId = order[page] || "";
            if (curId) keep[curId] = true;
            visitedOrder = curId ? [curId] : [];
            visitedPages = keep;
        }
    }

    function startExit(onFinished) {
        intro.stop();
        exitCallback = onFinished;
        closeSequence.restart();
    }

    NumberAnimation {
        id: intro; target: root; property: "introContent"; to: 1; duration: root.night ? Night.opening(root.worn) : Night.opening("horizon"); easing.type: Easing.OutQuart
        onFinished: if (root.fromCapsule) PanelLayout.hideCapsule()
    }
    // the capsule has unfolded into this shape: show the panel over it as it is, take the workspaces, fade the
    // content in, and let the capsule go a moment later (once this frame is surely on screen)
    function reveal() {
        if (!awaitingUnfold || !visible) return;
        awaitingUnfold = false;
        PanelLayout.hostStrip(workspaceSlot);
        introContent = 0;
        intro.restart();
    }
    // Let the mapped surface paint 2-3 frames before taking over the workspace dots (no 220 ms frozen pause)
    Timer { id: unfoldSafety; interval: 45; onTriggered: root.reveal() }
    SequentialAnimation {
        id: closeSequence
        NumberAnimation { target: root; property: "introContent"; to: 0; duration: 340; easing.type: Easing.OutQuad }
        ScriptAction {
            script: {
                const done = root.exitCallback;
                root.exitCallback = null;
                if (done) done();
            }
        }
    }

    // a night look is smaller than the window it lives in: only the part it fills counts
    readonly property bool pointerIn: night ? slotHover.hovered || Boolean(look.item && look.item.hovered) : panelHover.hovered
    readonly property bool pinnedByKey: typeof masterWindow !== "undefined" && Boolean(masterWindow.pinnedByKey)
    onPointerInChanged: if (pointerIn) hoverSeen = true
    HoverHandler {
        id: panelHover
    }
    Timer {
        id: autoHideTimer
        // a little longer while the pointer has not reached the panel yet (it is still on the screen edge)
        interval: root.hoverSeen ? root.autoHideDelay : root.autoHideDelay + 2500
        // not while opened by keybind, typing in a field, or editing Anserin wallpaper settings
        running: root.visible && root.autoHideEnabled && !root.pinnedByKey && !root.pointerIn && !closeSequence.running && !root.popupOpen && !PanelLayout.bubbleFull
                 && !AnserinWallpapers.settingsOpen
                 && !root.fileTyping
                 && !root.pageTyping
                 && !(root.page === root.launcherPageIndex && root.launcherTyping)
        onTriggered: {
            if (typeof masterWindow === "undefined" || !masterWindow.switchWidget) return;
            masterWindow.checkPointerOnEdge("left", onEdge => {
                if (root.pointerIn || root.popupOpen || AnserinWallpapers.settingsOpen || !root.visible) return;
                if (onEdge) autoHideTimer.restart(); else masterWindow.switchWidget("hidden", "");
            });
        }
    }

    // ---------- what it looks like (Edit panel): its own look, or a night one (features/night) ----------
    // It changes once Edit panel is done, not while the user is trying looks on there.
    property string worn: ""
    readonly property bool night: worn !== "" && worn !== "default"
    readonly property var looks: ({ default: "HubDefaultView.qml", horizon: "../night/HubHorizon.qml", goose: "../night/HubGoose.qml", planet: "../night/HubPlanet.qml" })
    function wear() {
        if (Night.editing || worn === Night.hub) return;
        worn = Night.hub;
        look.setSource(Qt.resolvedUrl(looks[worn]), night ? { hub: root } : { root: root });
    }
    Component.onCompleted: wear()
    Connections {
        target: Night
        function onHubChanged() { root.wear(); }
        function onEditingChanged() { root.wear(); }
    }
    Loader { id: look; anchors.fill: parent }

    // The one set of workspaces (PanelLayout.strip), close to the frame, exactly where the capsule has them. Above
    // the panel and outside its slide: opened from the capsule they stay still while the panel slides out under
    // them; otherwise they slide and fade with the panel.
    Item {
        id: workspaceSlot
        x: PanelLayout.workspaceX - root.screenX
        y: (root.height - height) / 2
        width: root.s(40)
        height: PanelLayout.strip ? PanelLayout.strip.height : 0
        opacity: root.fromCapsule ? 1 : root.introContent
        HoverHandler { id: slotHover }
    }

}
