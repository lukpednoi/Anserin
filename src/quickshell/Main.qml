import QtQuick
import QtQuick.Window
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "core"
import "ui"
import "core/WindowRegistry.js" as Registry
import "core/MainLayoutHelper.js" as LayoutHelper

PanelWindow {
    id: masterWindow
    readonly property int frameInset: ScreenEdges.inset(screen)
    margins { top: frameInset; bottom: frameInset; left: frameInset; right: frameInset }
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: masterWindow.isVisible && !masterWindow.isClosing && masterWindow.openModalCount === 0 && !masterWindow.shortcutListening
        // Esc closes the Anserin wallpaper settings or lock screen's Select first, keeping the underlying panel open
        onActivated: {
            if (AnserinWallpapers.settingsOpen) AnserinWallpapers.closeSettings();
            else if (lockPicker.active) Wallpaper.closeLockPicker();
            else switchWidget("hidden", "");
        }
    }

    function resolveTargetScreen() {
        return LayoutHelper.resolveTargetScreen(
            masterWindow.popupScreenName,
            LauncherController,
            typeof Hyprland !== "undefined" ? Hyprland : null,
            typeof ToplevelManager !== "undefined" ? ToplevelManager : null,
            masterWindow.screen,
            Quickshell.screens
        );
    }

    function currentWidgetItem(name) {
        return widgetCache[name] || widgetStack.currentItem;
    }

    function reportWidgetState() {
        if (typeof Caching === "undefined" || !Caching.runDir) return;
        let sName = (masterWindow.currentActive === "hidden" || !masterWindow.screen) ? "" : (masterWindow.screen.name || "");
        let payload = JSON.stringify({
            widget: masterWindow.currentActive,
            screen: sName,
            barScreen: masterWindow.popupBarScreen
        });
        Quickshell.execDetached(["bash", "-c", "echo '" + payload + "' > " + Caching.runDir + "/current_widget"]);
    }

    Process {
        id: startupResetProcess
        command: ["bash", "-c", `[ -n "${Caching.runDir}" ] && echo '{"widget":"hidden","screen":""}' > "${Caching.runDir}/current_widget"`]
        running: true
    }

    Connections {
        target: (typeof Caching !== "undefined") ? Caching : null
        function onRunDirChanged() {
            masterWindow.reportWidgetState();
        }
    }

    signal leftEdgeApproached(string screenName)
    signal leftEdgeTriggered(string screenName)
    signal rightEdgeApproached(string screenName)
    signal rightEdgeTriggered(string screenName)

    MainIpc { host: masterWindow }

    WlrLayershell.namespace: "qs-master"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !masterWindow.isVisible ? WlrKeyboardFocus.None
        : (masterWindow.openModalCount > 0 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)

    exclusionMode: ExclusionMode.Ignore

    implicitWidth: masterWindow.screen ? masterWindow.screen.width : 0
    implicitHeight: masterWindow.screen ? masterWindow.screen.height : 0

    // Keep the layer surface mapped while idle on desktop (not locked/fullscreen) so opening and closing
    // panels never triggers an 80-100 ms Wayland swapchain map/unmap hitch. While hidden, focusable is false
    // and mask contains only the 2 px edge triggers (or empty). After idle cooldown releases hidden widgets,
    // surfacePurging briefly unmaps for ~120 ms so Qt/Mesa release all panel FBOs, textures and glyph atlases.
    property bool surfacePurging: false
    visible: masterWindow.isVisible || (!masterWindow.surfacePurging && !Config.sessionLocked && !masterWindow.isFullscreenActive)

    readonly property Item popupOverlay: contentItem ? contentItem.Overlay.overlay : null
    property int openModalCount: 0
    property bool shortcutListening: false
    property bool pinnedByKey: false
    readonly property bool needsPopupInput: lockPicker.active || AnserinWallpapers.settingsOpen || openModalCount > 0

    readonly property bool hostEdgeTriggers: !masterWindow.isVisible && !ScreenEdges.modern && !Config.sessionLocked
        && !masterWindow.isFullscreenActive && !LauncherController.isVisible && !ClipboardController.isVisible
    readonly property bool hostLeftEdge: hostEdgeTriggers && PanelLayout.capsuleScreen === ""

    Region {
        id: idleMask
        Region { item: masterWindow.hostLeftEdge ? leftEdgeStrip : null }
        Region { item: masterWindow.hostEdgeTriggers ? rightEdgeStrip : null }
    }

    Region {
        id: activeMask
        item: masterWindow.needsPopupInput
            ? masterWindow.contentItem
            : (masterWindow.isCurrentDraggable ? animContainer : topBarHole)
        intersection: (masterWindow.needsPopupInput || masterWindow.isCurrentDraggable)
            ? Intersection.Combine
            : Intersection.Xor
    }

    mask: masterWindow.isVisible ? activeMask : idleMask

    // Left & right 2 px edge hover triggers hosted on this already-mapped surface (zero extra GL contexts)
    Item {
        id: leftEdgeStrip
        visible: masterWindow.hostLeftEdge
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 2
        height: Math.max(160, Math.round(masterWindow.height * 0.3))
        HoverHandler {
            id: leftEdgeHover
            blocking: false
            onHoveredChanged: if (hovered && masterWindow.screen) masterWindow.leftEdgeApproached(masterWindow.screen.name)
        }
        Timer {
            interval: 150
            running: leftEdgeStrip.visible && leftEdgeHover.hovered
            onTriggered: if (masterWindow.screen) masterWindow.leftEdgeTriggered(masterWindow.screen.name)
        }
    }

    Item {
        id: rightEdgeStrip
        visible: masterWindow.hostEdgeTriggers
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 2
        height: Math.max(160, Math.round(masterWindow.height * 0.3))
        HoverHandler {
            id: rightEdgeHover
            blocking: false
            onHoveredChanged: if (hovered && masterWindow.screen) masterWindow.rightEdgeApproached(masterWindow.screen.name)
        }
        Timer {
            interval: 150
            running: rightEdgeStrip.visible && rightEdgeHover.hovered
            onTriggered: if (masterWindow.screen) masterWindow.rightEdgeTriggered(masterWindow.screen.name)
        }
    }

    property var rawBarSettings: (typeof Config !== "undefined" && Config.rawSettings && Config.rawSettings.bar) ? Config.rawSettings.bar : ({})
    property string barPosition: (rawBarSettings && rawBarSettings.position !== undefined) ? rawBarSettings.position : "top"
    // the Anserin interface has no Bar: nothing keeps room for it
    property bool barAutohide: true

    readonly property bool isFullscreenActive: {
        if (ScreenEdges.modern) return ScreenEdges.fullscreen(screen);
        try {
            if (typeof Hyprland !== "undefined" && Hyprland.focusedWorkspace) {
                return Boolean(Hyprland.focusedWorkspace.hasFullscreen || (Hyprland.activeToplevel && Hyprland.activeToplevel.fullscreen));
            }
        } catch (e) {}
        return false;
    }

    readonly property bool isBarEffectivelyHidden: isFullscreenActive || (barAutohide && popupBarScreen === "")
    readonly property bool screenReady: masterWindow.width >= 100 && masterWindow.height >= 100
    readonly property bool isCurrentDraggable: {
        let t = getLayout(masterWindow.currentActive);
        return Boolean(t && t.draggable);
    }

    TopBarHole {
        id: topBarHole
        host: masterWindow
        container: animContainer
    }

    MouseArea {
        anchors.fill: parent
        enabled: masterWindow.isVisible && !masterWindow.isCurrentDraggable && !masterWindow.isClosing && masterWindow.openModalCount === 0
        onClicked: switchWidget("hidden", "")
    }

    Item {
        id: preloaderContainer
        visible: false
    }

    // Control → Theme → Lock screen → Select: Select Wallpaper across the whole screen as it always is, under the Control
    // Center, which stays open and usable on top of it. While it is up the window takes the pointer everywhere
    // (needsPopupInput); a click outside its cards or Esc puts it away.
    Loader {
        id: lockPicker
        active: Wallpaper.lockPickInline && masterWindow.currentActive === "controlcenter" && !masterWindow.isClosing
        onActiveChanged: if (!active && Wallpaper.lockPickInline) Wallpaper.closeLockPicker()
        anchors.fill: parent
        sourceComponent: Item {
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: Wallpaper.closeLockPicker() }
            Loader {
                width: parent.width
                height: Scaler.s(650)
                y: (parent.height - height) / 2
                source: "features/wallpaper/WallpaperPicker.qml"
                onLoaded: {
                    item.visible = true
                    item.barRoom = Qt.binding(() => masterWindow._animX - Scaler.s(16))
                }
            }
        }
    }

    property real anserinOverlayAlpha: (AnserinWallpapers.settingsOpen && masterWindow.isVisible && !masterWindow.isClosing) ? 1.0 : 0.0
    Behavior on anserinOverlayAlpha {
        NumberAnimation {
            duration: AnserinWallpapers.settingsOpen ? 200 : 220
            easing.type: Easing.OutCubic
        }
    }

    Connections {
        target: AnserinWallpapers
        function onSettingsOpenChanged() {
            if (!AnserinWallpapers.settingsOpen && masterWindow.isVisible && !masterWindow.isClosing) {
                Qt.callLater(() => {
                    if (masterWindow.isVisible && !AnserinWallpapers.settingsOpen && widgetStack.currentItem) {
                        widgetStack.currentItem.forceActiveFocus();
                    }
                });
            }
        }
    }

    Loader {
        id: anserinSettingsOverlay
        active: (AnserinWallpapers.settingsOpen || masterWindow.anserinOverlayAlpha > 0.002) && masterWindow.isVisible && !masterWindow.isClosing
        onActiveChanged: {
            if (!active && AnserinWallpapers.settingsOpen) {
                Qt.callLater(() => { if (!anserinSettingsOverlay.active && AnserinWallpapers.settingsOpen) AnserinWallpapers.closeSettings(); });
            }
        }
        anchors.fill: parent
        z: 999
        opacity: masterWindow.anserinOverlayAlpha
        enabled: AnserinWallpapers.settingsOpen
        source: active ? Qt.resolvedUrl("features/wallpaper/AnserinWallpaperSettings.qml") : ""
    }

    property var widgetCache: ({})
    property var componentCache: ({})

    function widgetNameForItem(item) {
        for (let name in widgetCache) {
            if (widgetCache[name] === item) return name;
        }
        return null;
    }

    function ensureWidgetItem(name, t) {
        let cached = widgetCache[name];
        if (cached) return { status: "ready", item: cached };

        let comp = componentCache[name];
        if (!comp) {
            comp = typeof t.comp === "string" ? Qt.createComponent(t.comp) : t.comp;
            if (comp) componentCache[name] = comp;
        }
        if (!comp) {
            console.warn("Widget component missing:", name);
            return { status: "error", item: null };
        }

        if (comp.status === Component.Loading) return { status: "loading", item: null };
        if (comp.status === Component.Error) {
            console.warn("Widget component failed to load:", name, comp.errorString());
            return { status: "error", item: null };
        }

        let item = comp.createObject(preloaderContainer);
        if (!item) {
            console.warn("Widget component failed to instantiate:", name, comp.errorString());
            return { status: "error", item: null };
        }
        item.visible = false;
        widgetCache[name] = item;
        builtWidgets = Object.keys(widgetCache).length;
        return { status: "ready", item: item };
    }

    // A panel is built on its first open and kept while it is in use, so reopening it soon is instant. After
    // closing, each widget stays built for its warm hold (60 s), then it is let go, giving back its pictures,
    // textures and objects. The compiled component stays cached, so the next build is only instantiation, and
    // the edge hover prewarm above covers the reopen after the hold ran out.
    property int builtWidgets: 0
    // widget name -> Date.now() when its warm hold ends
    property var warmUntil: ({})
    property int warmHoldMs: 60000     // left/right panels stay warm 60 s for instant 60 FPS reopen
    property int popupHoldMs: 2000     // heavy one-off popups (wallpaper picker, etc.) release in 2 s
    property int prewarmHoldMs: 10000  // a prewarmed panel that is never opened goes after this
    function warmHoldFor(name) {
        return (name === "blankpanel" || name === "controlcenter") ? warmHoldMs : popupHoldMs;
    }

    // Built early while still hidden: the left edge hover starts this 150 ms before the panel opens
    // (Shell.qml <- ScreenBorder.qml), so the open only has to show an already-built panel.
    function prewarmWidget(name, screenName) {
        if (masterWindow.isVisible || masterWindow.isClosing) return;
        if (masterWindow.currentActive !== "hidden" || masterWindow.targetActive !== "hidden") return;
        if (widgetCache[name]) return;                       // already built (warm hold or in flight)
        if (!opens(name)) return;
        purgeStartTimer.stop();
        purgeTrimTimer.stop();
        purgeRestoreTimer.stop();
        masterWindow.surfacePurging = false;
        let t = getLayout(name);
        if (!t) return;
        let ensured = ensureWidgetItem(name, t);
        if (ensured.status !== "ready" || !ensured.item) return;
        warmUntil[name] = Date.now() + prewarmHoldMs;
        if (typeof ensured.item.prewarm === "function") ensured.item.prewarm();
    }

    // Release only the widgets whose warm hold ran out; the others stay built. A widget still in the stack is
    // let go by clearing the stack (it owns that item); the rest are destroyed directly.
    function releaseHiddenWidgets() {
        if (masterWindow.currentActive !== "hidden" || masterWindow.targetActive !== "hidden" || masterWindow.isClosing
            || masterWindow.isVisible) return;
        let now = Date.now();
        let released = false;
        for (let name of Object.keys(widgetCache)) {
            if ((warmUntil[name] || 0) > now) continue;
            let it = widgetCache[name];
            if (it && it === widgetStack.currentItem) {
                widgetStack.clear(StackView.Immediate);
            }
            if (it) {
                it.visible = false;
                it.destroy();
            }
            delete widgetCache[name];
            delete componentCache[name];
            delete warmUntil[name];
            released = true;
        }
        if (!released) return;
        builtWidgets = Object.keys(widgetCache).length;
        // Wait for deferred QObject::deleteLater() to finish freeing widget trees before purging GPU resources and trimming heap.
        purgeStartTimer.restart();
    }

    Timer {
        id: purgeStartTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (masterWindow.isVisible || masterWindow.isClosing || masterWindow.currentActive !== "hidden") return;
            masterWindow.surfacePurging = true;
            purgeTrimTimer.restart();
        }
    }

    Timer {
        id: purgeTrimTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (masterWindow.isVisible || masterWindow.isClosing || masterWindow.currentActive !== "hidden") {
                masterWindow.surfacePurging = false;
                return;
            }
            gc();
            if (typeof Sounds !== "undefined") Sounds.trimMemory();
            purgeRestoreTimer.restart();
        }
    }

    Timer {
        id: purgeRestoreTimer
        interval: 100
        repeat: false
        onTriggered: {
            masterWindow.surfacePurging = false;
        }
    }

    Timer {
        id: warmSweep
        interval: 2000
        repeat: true
        running: masterWindow.currentActive === "hidden" && masterWindow.targetActive === "hidden" && !masterWindow.isVisible
            && !masterWindow.isClosing && !ThemeReveal.busy
            && masterWindow.builtWidgets > 0
        onTriggered: masterWindow.releaseHiddenWidgets()
    }

    Component.onCompleted: {
        applyConfigSettings();
        reportWidgetState();
    }

    Component.onDestruction: {
        if (typeof Caching !== "undefined" && Caching.runDir) {
            Quickshell.execDetached(["bash", "-c", "echo '{\"widget\":\"hidden\",\"screen\":\"\"}' > " + Caching.runDir + "/current_widget"]);
        }
    }

    property string targetActive: "hidden"
    property string barRequestScreen: ""
    property string popupBarScreen: ""
    property string popupScreenName: ""
    property string currentActive: "hidden"

    onCurrentActiveChanged: reportWidgetState()

    onScreenChanged: {
        applyConfigSettings();
        if (currentActive !== "hidden") reportWidgetState();
    }

    property bool isVisible: false
    property bool isClosing: false
    property string activeArg: ""
    property var pendingControl: null
    property bool disableMorph: true
    property int switchGeneration: 0
    property bool userMoved: false

    property int morphDuration:       300
    property int morphDurationSwitch: 300
    property int exitDuration:        180

    property real _animW: 1
    property real _animH: 1
    property real _animX: 0
    property real _animY: 0

    property real _stageW: 1
    property real _stageH: 1

    property real globalUiScale: 1.0

    NotificationPopupHost { id: osdPopups }

    function applyConfigSettings() {
        let parsed = (typeof Config !== "undefined" && Config.rawSettings) ? Config.rawSettings : {};
        let sVal = undefined;

        if (parsed.general && parsed.general.uiScale !== undefined) {
            sVal = parsed.general.uiScale;
        } else if (parsed.uiScale !== undefined) {
            sVal = parsed.uiScale;
        }

        let targetScale = (sVal !== undefined && typeof sVal === "number" && !isNaN(sVal) && sVal > 0) ? sVal : 1.0;
        if (masterWindow.globalUiScale !== targetScale) {
            masterWindow.globalUiScale = targetScale;
        }

        let b = parsed.bar || {};
        masterWindow.rawBarSettings = b;
        if (b.position !== undefined) masterWindow.barPosition = b.position;
        if (b.autohide !== undefined) masterWindow.barAutohide = Boolean(b.autohide);
    }

    Connections {
        target: (typeof Config !== "undefined") ? Config : null
        function onSettingsLoaded() {
            masterWindow.applyConfigSettings();
        }
    }

    function getLayout(name) {
        let bp = masterWindow.barPosition;
        let scrW = (masterWindow.screen ? masterWindow.screen.width : masterWindow.width) - masterWindow.frameInset * 2;
        let scrH = (masterWindow.screen ? masterWindow.screen.height : masterWindow.height) - masterWindow.frameInset * 2;
        let result = Registry.getLayout(name, 0, 0, scrW, scrH, masterWindow.globalUiScale, bp);
        return Night.room(name, LayoutHelper.adjustLayoutForHiddenBar(
            name, result, masterWindow.isBarEffectivelyHidden, bp,
            masterWindow.globalUiScale || 1.0, masterWindow.width, masterWindow.height
        ), scrW, scrH);
    }

    function recenterX(t, dynW) {
        return LayoutHelper.recenterX(t, dynW);
    }

    readonly property var targetLayout: {
        if (currentActive === "hidden" || currentActive === "") return null;
        if (!screenReady) return null;

        let t = getLayout(currentActive);
        if (!t || !t.w || !t.h || t.w < 10 || t.h < 10) return null;

        if (t.rx < -t.w - 50 || t.ry < -t.h - 50 ||
            t.rx > masterWindow.width + 50 || t.ry > masterWindow.height + 50) {
            return null;
        }

        let item = widgetCache[currentActive];
        let tw = t.w, th = t.h;
        if (item) {
            if (typeof item.targetMasterWidth === "number" && !isNaN(item.targetMasterWidth) && item.targetMasterWidth >= 50) {
                tw = item.targetMasterWidth;
            }
            if (typeof item.targetMasterHeight === "number" && !isNaN(item.targetMasterHeight) && item.targetMasterHeight >= 50) {
                th = item.targetMasterHeight;
            }
        }

        let x = (tw !== t.w) ? recenterX(t, tw) : t.rx;
        return { x: x, y: t.ry, w: tw, h: th };
    }

    onTargetLayoutChanged: {
        if (!targetLayout || masterWindow.currentActive === "hidden" || !masterWindow.isVisible) return;
        if (!masterWindow.userMoved || !masterWindow.isCurrentDraggable) {
            masterWindow._animX = targetLayout.x;
            masterWindow._animY = targetLayout.y;
        }
        masterWindow._animW = targetLayout.w;
        masterWindow._animH = targetLayout.h;
        masterWindow._stageW = targetLayout.w;
        masterWindow._stageH = targetLayout.h;
    }

    onIsVisibleChanged: {
        if (isVisible) {
            widgetStack.forceActiveFocus();
        } else if (currentActive === "hidden" && !delayedClear.running) {
            for (let k in widgetCache) {
                let it = widgetCache[k];
                if (it) it.visible = false;
            }
        }
    }

    Item {
        id: animContainer
        visible: masterWindow.isVisible || contentStage.opacity > 0
        x: masterWindow._animX
        y: masterWindow._animY
        width: masterWindow._animW
        height: masterWindow._animH
        clip: true

        Item {
            id: windowDragRegion
            anchors.fill: parent
            containmentMask: QtObject {
                function contains(point: point): bool {
                    let item = masterWindow.widgetCache[masterWindow.currentActive];
                    return !item || typeof item.windowDragContains !== "function"
                        || item.windowDragContains(item.mapFromItem(windowDragRegion, point));
                }
            }

            DragHandler {
                id: windowDragHandler
                parent: windowDragRegion
                target: null
                acceptedButtons: Qt.LeftButton
                enabled: masterWindow.isCurrentDraggable

                property real startX: 0
                property real startY: 0

                onActiveChanged: {
                    if (active) {
                        masterWindow.disableMorph = true;
                        startX = masterWindow._animX;
                        startY = masterWindow._animY;
                    } else {
                        masterWindow.disableMorph = false;
                    }
                }

                onTranslationChanged: {
                    if (active) {
                        masterWindow.userMoved = true;
                        masterWindow._animX = startX + translation.x;
                        masterWindow._animY = startY + translation.y;
                    }
                }
            }

            Item {
                id: contentStage
                readonly property bool stageShown: masterWindow.isVisible && !AnserinWallpapers.settingsOpen
                width: masterWindow._stageW
                height: masterWindow._stageH
                x: (animContainer.width - width) / 2
                y: (animContainer.height - height) / 2
                transformOrigin: Item.Center

                scale: masterWindow.isVisible ? 1.0 : 0.96
                Behavior on scale {
                    NumberAnimation {
                        duration: masterWindow.isVisible ? 280 : 160
                        easing.type: masterWindow.isVisible ? Easing.OutCubic : Easing.InCubic
                    }
                }

                opacity: contentStage.stageShown ? 1.0 : 0.0
                visible: masterWindow.isVisible || opacity > 0
                enabled: contentStage.stageShown
                Behavior on opacity {
                    NumberAnimation {
                        duration: contentStage.stageShown ? 180 : 180
                        easing.type: Easing.OutCubic
                    }
                }

                MouseArea { anchors.fill: parent }

                StackView {
                    id: widgetStack
                    anchors.fill: parent
                    focus: true

                    replaceEnter: null
                    replaceExit: null
                    pushEnter: null
                    pushExit: null
                    popEnter: null
                    popExit: null

                    Keys.onEscapePressed: (event) => {
                        switchWidget("hidden", "");
                        event.accepted = true;
                    }

                    onCurrentItemChanged: {
                        if (currentItem) currentItem.forceActiveFocus();
                    }
                }

            }
        }

        Behavior on x {
            enabled: !masterWindow.disableMorph
            NumberAnimation { duration: masterWindow.morphDuration; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            enabled: !masterWindow.disableMorph
            NumberAnimation { duration: masterWindow.morphDuration; easing.type: Easing.OutCubic }
        }
        Behavior on width {
            enabled: !masterWindow.disableMorph
            NumberAnimation { duration: masterWindow.morphDuration; easing.type: Easing.OutCubic }
        }
        Behavior on height {
            enabled: !masterWindow.disableMorph
            NumberAnimation { duration: masterWindow.morphDuration; easing.type: Easing.OutCubic }
        }
    }

    EdgeCursorProbe { id: cursorProbe; host: masterWindow }

    function checkPointerOnEdge(edge, done) {
        cursorProbe.probe(edge, done);
    }

    function openFromEdge(widgetName, screenName) {
        if (masterWindow.targetActive === widgetName) return;
        masterWindow.barRequestScreen = screenName;
        try {
            switchWidget(widgetName, "");
        } finally {
            masterWindow.barRequestScreen = "";
        }
    }

    // a window that can be asked for: a layout of its own, or Settings ("guide"), shown in Control Center > Control
    function opens(name) { return name === "guide" || !!getLayout(name); }

    function switchWidget(newWidget, arg, pinOpen) {
        const shouldPin = Boolean(pinOpen);
        // There is no Bar, so no popups of its own: Network and Music open as pages of the left panel.
        const panelPage = ({ network: "network", music: "music" })[newWidget];
        if (panelPage) {
            newWidget = "blankpanel";
            arg = panelPage;
            if (masterWindow.currentActive === "blankpanel" && !masterWindow.isClosing && widgetCache.blankpanel) {
                widgetCache.blankpanel.gotoTab(panelPage);
                return;
            }
        }
        // There is no Settings window: its pages live in Control Center > Control.
        if (newWidget === "guide") {
            masterWindow.pendingControl = arg || "";
            newWidget = "controlcenter";
            arg = "";
            if (masterWindow.currentActive === "controlcenter" && !masterWindow.isClosing && widgetCache.controlcenter) {
                widgetCache.controlcenter.applyPendingControl();
                return;
            }
        }
        if (newWidget === "hidden" && masterWindow.isClosing) return;
        masterWindow.pinnedByKey = (newWidget !== "hidden") && shouldPin;
        if (newWidget !== "hidden") {
            purgeStartTimer.stop();
            purgeTrimTimer.stop();
            purgeRestoreTimer.stop();
            masterWindow.surfacePurging = false;
            masterWindow.popupScreenName = masterWindow.barRequestScreen;
            masterWindow.popupBarScreen = (newWidget === "controlcenter" || newWidget === "blankpanel") ? "" : masterWindow.barRequestScreen;
        }
        masterWindow.switchGeneration++;
        let gen = masterWindow.switchGeneration;
        masterWindow.targetActive = newWidget;
        masterWindow.userMoved = false;

        if (delayedClear.running) delayedClear.stop();
        if (exitSafetyTimer.running) exitSafetyTimer.stop();

        if (newWidget === "hidden") {
            if (currentActive !== "hidden" && !masterWindow.isClosing) {
                let closingGen = gen;
                let closingName = currentActive;
                masterWindow.isClosing = true;
                masterWindow.targetActive = "hidden";

                let activeItem = widgetCache[currentActive] || widgetStack.currentItem;

                let finalizeClose = function() {
                    if (closingGen !== masterWindow.switchGeneration) return;
                    masterWindow.isClosing = false;
                    masterWindow.currentActive = "hidden";
                    masterWindow.morphDuration = masterWindow.exitDuration;
                    masterWindow.disableMorph = true;
                    masterWindow.isVisible = false;
                    // keep panels warm for 60 s; release heavy one-off popups in 2 s
                    if (widgetCache[closingName]) warmUntil[closingName] = Date.now() + warmHoldFor(closingName);

                    for (let k in widgetCache) {
                        let it = widgetCache[k];
                        if (it) it.visible = false;
                    }
                    reportWidgetState();
                };

                if (activeItem && typeof activeItem.startExit === "function") {
                    exitSafetyTimer.scheduledGeneration = closingGen;
                    exitSafetyTimer.scheduledWidget = closingName;
                    exitSafetyTimer.restart();
                    activeItem.startExit(finalizeClose);
                } else {
                    finalizeClose();
                }
            }
        } else {
            masterWindow.isClosing = false;
            let targetScreen = resolveTargetScreen();
            if (targetScreen && masterWindow.screen !== targetScreen) {
                masterWindow.screen = targetScreen;
            }
            executeSwitch(newWidget, arg, gen);
        }
    }

    function executeSwitch(newWidget, arg, gen, attempt) {
        const tries = attempt || 0;
        const maxRetries = 15;
        if (gen !== masterWindow.switchGeneration || newWidget === "hidden") return;

        let targetScreen = resolveTargetScreen();
        if (targetScreen && masterWindow.screen !== targetScreen) {
            masterWindow.screen = targetScreen;
        }

        let t = getLayout(newWidget);
        if (!t || !t.w || !t.h || t.w < 10 || t.h < 10) {
            if (tries >= maxRetries) {
                console.warn("executeSwitch aborted after retries (invalid layout):", newWidget);
                return;
            }
            Qt.callLater(function() {
                if (gen === masterWindow.switchGeneration) {
                    executeSwitch(newWidget, arg, gen, tries + 1);
                }
            });
            return;
        }

        let ensured = ensureWidgetItem(newWidget, t);
        if (ensured.status === "error") return;
        if (ensured.status !== "ready" || !ensured.item) {
            if (tries >= maxRetries) {
                console.warn("executeSwitch aborted after retries (component still loading):", newWidget);
                return;
            }
            Qt.callLater(function() {
                if (gen === masterWindow.switchGeneration) {
                    executeSwitch(newWidget, arg, gen, tries + 1);
                }
            });
            return;
        }
        let cachedItem = ensured.item;
        if (gen !== masterWindow.switchGeneration) return;

        if (cachedItem.targetMasterWidth !== undefined)  cachedItem.targetMasterWidth  = t.w;
        if (cachedItem.targetMasterHeight !== undefined) cachedItem.targetMasterHeight = t.h;

        let isComingFromHidden = (!masterWindow.isVisible || widgetStack.currentItem === null || masterWindow.currentActive === "hidden");

        masterWindow.currentActive = newWidget;
        masterWindow.activeArg = arg;

        let finalW = (typeof cachedItem.targetMasterWidth === "number" && cachedItem.targetMasterWidth >= 50) ? cachedItem.targetMasterWidth : t.w;
        let finalH = (typeof cachedItem.targetMasterHeight === "number" && cachedItem.targetMasterHeight >= 50) ? cachedItem.targetMasterHeight : t.h;
        let finalX = (finalW !== t.w) ? recenterX(t, finalW) : t.rx;
        let finalY = t.ry;

        if (!masterWindow.userMoved || !masterWindow.isCurrentDraggable) {
            masterWindow._animX = finalX;
            masterWindow._animY = finalY;
        }
        masterWindow._animW = finalW;
        masterWindow._animH = finalH;
        masterWindow._stageW = finalW;
        masterWindow._stageH = finalH;

        if (isComingFromHidden) {
            masterWindow.disableMorph = true;
        } else {
            masterWindow.morphDuration = masterWindow.morphDurationSwitch;
            masterWindow.disableMorph = false;
        }

        if (newWidget === "wallpaper" && cachedItem.widgetArg !== undefined) cachedItem.widgetArg = arg;
        if (newWidget === "wallpaper" && cachedItem.refreshForDisplay !== undefined) cachedItem.refreshForDisplay();
        if (arg !== "" && cachedItem.activeMode !== undefined) cachedItem.activeMode = arg;
        if (arg !== "" && cachedItem.gotoTab !== undefined) cachedItem.gotoTab(arg);

        if (widgetStack.currentItem !== cachedItem) {
            widgetStack.replace(cachedItem, {}, StackView.Immediate);
        }

        for (let k in widgetCache) {
            let it = widgetCache[k];
            if (it && it !== cachedItem) it.visible = false;
        }
        cachedItem.visible = true;
        masterWindow.isVisible = true;

        if (isComingFromHidden) {
            Qt.callLater(function() {
                if (gen === masterWindow.switchGeneration && masterWindow.isVisible && masterWindow.currentActive === newWidget) {
                    masterWindow.disableMorph = false;
                }
            });
        }
    }

    Timer {
        id: exitSafetyTimer
        interval: 450
        property int scheduledGeneration: -1
        property string scheduledWidget: ""
        onTriggered: {
            if (scheduledGeneration === masterWindow.switchGeneration && masterWindow.isClosing) {
                masterWindow.isClosing = false;
                masterWindow.currentActive = "hidden";
                masterWindow.morphDuration = masterWindow.exitDuration;
                masterWindow.disableMorph = true;
                masterWindow.isVisible = false;
                // the close animation did not finish: still apply its hold policy
                if (scheduledWidget !== "" && widgetCache[scheduledWidget]) warmUntil[scheduledWidget] = Date.now() + warmHoldFor(scheduledWidget);
                scheduledWidget = "";
                for (let k in widgetCache) {
                    let it = widgetCache[k];
                    if (it) it.visible = false;
                }
                reportWidgetState();
            }
        }
    }

    Timer {
        id: delayedClear
        interval: 200
        property int scheduledGeneration: -1
        onTriggered: {
            if (masterWindow.currentActive === "hidden" && scheduledGeneration === masterWindow.switchGeneration) {
                masterWindow.disableMorph = true;
                for (let k in widgetCache) {
                    let it = widgetCache[k];
                    if (it) it.visible = false;
                }
            }
        }
    }
}
