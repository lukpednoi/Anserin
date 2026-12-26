import QtQuick
import Quickshell
import Quickshell.Io
import "features/widgets"
import "features/anserin"
import "features/claude"

ShellRoot {
    readonly property bool performanceMode: !!(Config.getSetting("general", {}).performance)
    readonly property bool dockEnabled: Config.getSetting("dock", {}).enabled !== false

    Connections {
        target: Quickshell
        function onReloadCompleted() { Quickshell.inhibitReloadPopup() }
        function onReloadFailed(errorString) { Quickshell.inhibitReloadPopup() }
    }

    // ScreenshotOverlay (1600+ lines) stays unloaded until IPC requests it, then unloads after closing.
    Item {
        id: screenshotHost
        property bool keepAlive: false
        property var pendingArgs: null

        function dispatchActivate(img, editMode, audioPrefs, cGeom, cGeomVideo, cMode, cBackend, targetMon) {
            screenshotUnloadTimer.stop();
            keepAlive = true;
            if (screenshotLoader.item) {
                screenshotLoader.item.activate(img, editMode, audioPrefs, cGeom, cGeomVideo, cMode, cBackend, targetMon);
            } else {
                pendingArgs = [img, editMode, audioPrefs, cGeom, cGeomVideo, cMode, cBackend, targetMon];
            }
        }

        readonly property bool overlayBusy: !!(screenshotLoader.item && (
            screenshotLoader.item.isActive || screenshotLoader.item.isLoading
            || screenshotLoader.item.isRefreezing || screenshotLoader.item.showQrPopup
            || screenshotLoader.item.isScanningQr
        ))

        onOverlayBusyChanged: {
            if (overlayBusy) {
                screenshotUnloadTimer.stop();
            } else if (keepAlive && !pendingArgs) {
                screenshotUnloadTimer.restart();
            }
        }

        Timer {
            id: screenshotUnloadTimer
            interval: 2500
            repeat: false
            onTriggered: {
                if (!screenshotHost.overlayBusy && !screenshotHost.pendingArgs) {
                    screenshotHost.keepAlive = false;
                    Qt.callLater(function() {
                        gc();
                        if (typeof Sounds !== "undefined") Sounds.trimMemory();
                    });
                }
            }
        }

        IpcHandler {
            target: "screenshotOverlay"

            function toggle(img: string, editMode: string, audioPrefs: string, cGeom: string, cGeomVideo: string, cMode: string, cBackend: string, targetMon: string): void {
                if (screenshotLoader.item && screenshotLoader.item.isActive) {
                    if (img && img.startsWith("/") && img.indexOf("..") === -1
                        && ((Caching.runDir && img.startsWith(Caching.runDir + "/"))
                            || (Caching.cacheDir && img.startsWith(Caching.cacheDir + "/"))
                            || img.startsWith("/tmp/"))) {
                        Quickshell.execDetached(["rm", "-f", "--", img]);
                    }
                    screenshotLoader.item.deactivate();
                } else {
                    screenshotHost.dispatchActivate(img, editMode, audioPrefs, cGeom, cGeomVideo, cMode, cBackend, targetMon);
                }
            }

            function activate(img: string, editMode: string, audioPrefs: string, cGeom: string, cGeomVideo: string, cMode: string, cBackend: string, targetMon: string): void {
                screenshotHost.dispatchActivate(img, editMode, audioPrefs, cGeom, cGeomVideo, cMode, cBackend, targetMon);
            }

            function deactivate(): void {
                screenshotHost.pendingArgs = null;
                if (screenshotLoader.item) screenshotLoader.item.deactivate();
            }
        }

        Loader {
            id: screenshotLoader
            active: screenshotHost.keepAlive
            source: active ? Qt.resolvedUrl("features/screenshot/ScreenshotOverlay.qml") : ""
            onLoaded: {
                if (item && screenshotHost.pendingArgs) {
                    const a = screenshotHost.pendingArgs;
                    screenshotHost.pendingArgs = null;
                    item.activate(a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7]);
                } else if (!screenshotHost.overlayBusy) {
                    screenshotUnloadTimer.restart();
                }
            }
        }
    }

    Main {
        id: mainWindow
        onLeftEdgeApproached: function(screenName) { mainWindow.prewarmWidget("blankpanel", screenName); }
        onLeftEdgeTriggered: function(screenName) { openLeftEdge(screenName); }
        onRightEdgeApproached: function(screenName) { mainWindow.prewarmWidget("controlcenter", screenName); }
        onRightEdgeTriggered: function(screenName) { mainWindow.openFromEdge("controlcenter", screenName); }
    }
    function openLeftEdge(screenName) {
        if (mainWindow.currentActive === "blankpanel") return;
        if (PanelLayout.workspaceOnly) PanelLayout.showCapsule(screenName);
        else mainWindow.openFromEdge("blankpanel", screenName);
    }
    // Fallback triggers ONLY for additional monitors when borderless (primary monitor is hosted in Main.qml)
    EdgeBatteryTrigger {
        skipScreen: mainWindow.screen
        onApproached: function(screenName) { mainWindow.prewarmWidget("controlcenter", screenName); }
        onTriggered: function(screenName) { mainWindow.openFromEdge("controlcenter", screenName); }
    }
    EdgeBatteryTrigger {
        edge: "left"
        skipScreen: mainWindow.screen
        onApproached: function(screenName) { mainWindow.prewarmWidget("blankpanel", screenName); }
        onTriggered: function(screenName) { openLeftEdge(screenName); }
    }
    Loader {
        active: PanelLayout.capsuleScreen !== ""
        sourceComponent: WorkspaceCapsule { checkEdge: done => mainWindow.checkPointerOnEdge("left", done) }
    }
    ScreenBorder {
        onLeftEdgeApproached: function(screenName) { mainWindow.prewarmWidget("blankpanel", screenName); }
        onLeftEdgeTriggered: function(screenName) { openLeftEdge(screenName); }
        onRightEdgeTriggered: function(screenName) { mainWindow.openFromEdge("controlcenter", screenName); }
    }
    // inf desktop: the still cursor shown while the canvas pans (only while the mode is on somewhere)
    Loader {
        active: TerminalAppearance.infiniteActive
        sourceComponent: PanCursor {}
    }
    Lock { id: sessionLock }
    // whole-desktop theme reveal: a still picture of each screen with a growing circle cut into it, only while it runs
    Loader {
        active: ThemeReveal.busy && ThemeReveal.phase !== "waiting"
        sourceComponent: DesktopReveal {}
    }

    // LockRedactor (740 lines) and WidgetRedactor (2850 lines) stay completely unloaded until opened via IPC,
    // then unload after closing and trim freed heap pages back to the OS.
    Item {
        id: redactorsHost
        property bool lockKeepAlive: false
        property var lockPendingMon: null
        property bool widgetKeepAlive: false
        property var widgetPending: null

        function openLock(mon) {
            lockUnloadTimer.stop();
            lockKeepAlive = true;
            if (lockRedactorLoader.item) {
                lockRedactorLoader.item.open(mon);
            } else {
                lockPendingMon = mon !== undefined ? mon : "";
            }
        }
        function closeLock() {
            lockPendingMon = null;
            if (lockRedactorLoader.item) lockRedactorLoader.item.close();
        }
        function toggleLock(mon) {
            if (lockRedactorLoader.item && lockRedactorLoader.item.isActive) closeLock();
            else openLock(mon);
        }

        function openWidget(mon, widgetId, context) {
            if (context === "lockscreen" || context === "dashboard") {
                openLock(mon);
                return;
            }
            widgetUnloadTimer.stop();
            widgetKeepAlive = true;
            if (widgetRedactorLoader.item) {
                widgetRedactorLoader.item.open(mon, widgetId, "");
            } else {
                widgetPending = [mon !== undefined ? mon : "", widgetId !== undefined ? widgetId : ""];
            }
        }
        function closeWidget() {
            widgetPending = null;
            if (widgetRedactorLoader.item) widgetRedactorLoader.item.close();
        }
        function toggleWidget(mon, widgetId) {
            if (widgetRedactorLoader.item && widgetRedactorLoader.item.isActive) closeWidget();
            else openWidget(mon, widgetId, "");
        }

        readonly property bool lockBusy: !!(lockRedactorLoader.item && lockRedactorLoader.item.isActive)
        readonly property bool widgetBusy: !!(widgetRedactorLoader.item && widgetRedactorLoader.item.isActive)

        onLockBusyChanged: {
            if (lockBusy) lockUnloadTimer.stop();
            else if (lockKeepAlive && lockPendingMon === null) lockUnloadTimer.restart();
        }
        onWidgetBusyChanged: {
            if (widgetBusy) widgetUnloadTimer.stop();
            else if (widgetKeepAlive && widgetPending === null) widgetUnloadTimer.restart();
        }

        Timer {
            id: lockUnloadTimer
            interval: 1500
            repeat: false
            onTriggered: {
                if (!redactorsHost.lockBusy && redactorsHost.lockPendingMon === null) {
                    redactorsHost.lockKeepAlive = false;
                    Qt.callLater(function() {
                        gc();
                        if (typeof Sounds !== "undefined") Sounds.trimMemory();
                    });
                }
            }
        }

        Timer {
            id: widgetUnloadTimer
            interval: 1500
            repeat: false
            onTriggered: {
                if (!redactorsHost.widgetBusy && redactorsHost.widgetPending === null) {
                    redactorsHost.widgetKeepAlive = false;
                    Qt.callLater(function() {
                        gc();
                        if (typeof Sounds !== "undefined") Sounds.trimMemory();
                    });
                }
            }
        }

        IpcHandler {
            target: "lock-redactor"
            function open(mon: string): void { redactorsHost.openLock(mon); }
            function toggle(): void { redactorsHost.toggleLock(""); }
            function close(): void { redactorsHost.closeLock(); }
        }

        IpcHandler {
            target: "redactor"
            function activate(): void { redactorsHost.openWidget("", "", ""); }
            function open(mon: string, widgetId: string): void { redactorsHost.openWidget(mon, widgetId, ""); }
            function toggle(): void { redactorsHost.toggleWidget("", ""); }
            function close(): void { redactorsHost.closeWidget(); }
        }

        IpcHandler {
            target: "widget-redactor"
            function editLayout(context: string, mon: string): void {
                if (context !== "lockscreen" && context !== "dashboard") return;
                redactorsHost.openWidget(mon, "", context);
            }
            function activate(): void { redactorsHost.openWidget("", "", ""); }
            function open(mon: string, widgetId: string): void { redactorsHost.openWidget(mon, widgetId, ""); }
            function toggle(): void { redactorsHost.toggleWidget("", ""); }
            function close(): void { redactorsHost.closeWidget(); }
        }

        Loader {
            id: lockRedactorLoader
            active: redactorsHost.lockKeepAlive
            source: active ? Qt.resolvedUrl("features/lock/redactor/LockRedactor.qml") : ""
            onLoaded: {
                if (!item) return;
                item.sessionLocked = Qt.binding(() => sessionLock.isLocked);
                if (redactorsHost.lockPendingMon !== null) {
                    const m = redactorsHost.lockPendingMon;
                    redactorsHost.lockPendingMon = null;
                    item.open(m);
                } else if (!redactorsHost.lockBusy) {
                    lockUnloadTimer.restart();
                }
            }
        }

        Loader {
            id: widgetRedactorLoader
            active: redactorsHost.widgetKeepAlive
            source: active ? Qt.resolvedUrl("features/widgets/WidgetRedactor.qml") : ""
            onLoaded: {
                if (!item) return;
                item.sessionLocked = Qt.binding(() => sessionLock.isLocked);
                if (redactorsHost.widgetPending !== null) {
                    const p = redactorsHost.widgetPending;
                    redactorsHost.widgetPending = null;
                    item.open(p[0], p[1], "");
                } else if (!redactorsHost.widgetBusy) {
                    widgetUnloadTimer.restart();
                }
            }
        }
    }

    // Edit module (what the left edge panel's sidebar holds) and Edit panel (how the edge panels look), each made only
    // while it is open; the panel reopens after it.
    Loader {
        active: PanelLayout.editing
        sourceComponent: PanelEditor {}
    }
    Loader {
        active: Night.editing
        source: active ? Qt.resolvedUrl("features/night/LookEditor.qml") : ""
    }
    Connections {
        target: Night
        function onEditFinished(panel, screenName) { mainWindow.openFromEdge(panel === "hub" ? "blankpanel" : "controlcenter", screenName); }
    }
    Connections {
        target: PanelLayout
        function onEditFinished(screenName) { mainWindow.openFromEdge("blankpanel", screenName); }
        function onExpandRequested(screenName) { mainWindow.openFromEdge("blankpanel", screenName); }
    }

    LazyOverlay { wantOpen: LauncherController.isVisible; sourceUrl: Qt.resolvedUrl("features/launcher/Launcher.qml"); graceMs: 1500 }
    LazyOverlay { wantOpen: ClipboardController.isVisible; sourceUrl: Qt.resolvedUrl("features/clipboard/Clipboard.qml"); graceMs: 1500 }

    // the pet (Anserin interface): the duck on the desktop while Theme → Pet's Desktop pet is on, and its editor while
    // open; neither is made otherwise
    Loader {
        active: Config.dataReady && PetState.desktopOn
        sourceComponent: PetDesktop {}
    }
    Loader {
        active: PetState.editorShown
        sourceComponent: PetEditorWindow {}
    }

    LazyOverlay { wantOpen: PolkitService.isActive; sourceUrl: Qt.resolvedUrl("features/polkit/Polkit.qml"); graceMs: 600 }
    // Claude Panel (right-click menu): made only while open or folded into its corner dome
    Loader {
        active: ClaudePanel.shown
        sourceComponent: ClaudeWelcomeOverlay {
            targetScreen: ClaudePanel.screen
            controller: ClaudePanel
            onFinished: ClaudePanel.closed()
        }
    }
    PopoutManager {}

    // Floating Music Bar capsule (Control → Panel → Music → "Music bar"): mounted ONLY while enabled AND a track is present
    // (+ 1.5 s grace for fade-out, then unloads its PanelWindow/GL context and trims freed heap pages).
    Item {
        id: musicBarHost
        readonly property bool wantOpen: !performanceMode
            && Config.getSetting("panel.musicBar.enabled", false) === true
            && MprisController.activePlayer !== null
            && String(MprisController.activePlayer.trackTitle || "").trim() !== ""
        property bool keepAlive: false
        Component.onCompleted: if (wantOpen) keepAlive = true
        onWantOpenChanged: {
            if (wantOpen) {
                musicBarUnloadTimer.stop();
                keepAlive = true;
            } else if (keepAlive) {
                musicBarUnloadTimer.restart();
            }
        }
        Timer {
            id: musicBarUnloadTimer
            interval: 1500
            repeat: false
            onTriggered: {
                if (!musicBarHost.wantOpen) {
                    musicBarHost.keepAlive = false;
                    Qt.callLater(function() {
                        gc();
                        if (typeof Sounds !== "undefined") Sounds.trimMemory();
                    });
                }
            }
        }
        Loader {
            active: musicBarHost.wantOpen || musicBarHost.keepAlive
            source: active ? "features/popouts/MusicBar.qml" : ""
            onLoaded: if (item) item.openMusicRequested.connect(() => mainWindow.switchWidget("music", ""))
        }
    }

    Loader {
        active: dockEnabled
        sourceComponent: Dock {}
    }

    // Stage Dock (macOS Stage Manager-style tilted left strip): mounted ONLY while enabled
    // (+ 1.5 s grace for exit animation, then unloads its PanelWindow/GL context and trims freed heap pages).
    Item {
        id: stageDockHost
        readonly property bool wantOpen: !performanceMode && StageDockManager.enabled
        property bool keepAlive: false
        Component.onCompleted: if (wantOpen) keepAlive = true
        onWantOpenChanged: {
            if (wantOpen) {
                stageDockUnloadTimer.stop();
                keepAlive = true;
            } else if (keepAlive) {
                stageDockUnloadTimer.restart();
            }
        }
        Timer {
            id: stageDockUnloadTimer
            interval: 1500
            repeat: false
            onTriggered: {
                if (!stageDockHost.wantOpen) {
                    stageDockHost.keepAlive = false;
                    Qt.callLater(function() {
                        gc();
                        if (typeof Sounds !== "undefined") Sounds.trimMemory();
                    });
                }
            }
        }
        Loader {
            active: stageDockHost.wantOpen || stageDockHost.keepAlive
            source: active ? "features/dock/StageDock.qml" : ""
        }
    }

    Loader {
        active: !performanceMode
        sourceComponent: Idle {}
    }
    Variants {
        model: performanceMode ? [] : Quickshell.screens
        delegate: WidgetLoader {
            required property var modelData
            screen: modelData
            monitorName: modelData.name
        }
    }
    Loader {
        active: !performanceMode
        sourceComponent: WallpaperEngine {}
    }

    // One-shot heap trim after startup settles so transient boot allocations return to the OS.
    Timer {
        id: startupTrimTimer
        interval: 12000
        repeat: false
        running: true
        onTriggered: {
            gc();
            if (typeof Sounds !== "undefined") Sounds.trimMemory();
        }
    }

    Component.onCompleted: {
        Qt.application.organization = "anserin";
        Qt.application.domain = "anserin";
        Qt.application.name = "anserin";
        AudioProcessor.initializeIfNeeded();
        FirstLaunch.checkFirstLaunch();
        TerminalAppearance.initialize();
        SysNotif.checkBattery();
        // anyone still on the old Default interface moves to Anserin once (its settings are kept)
        AnserinMode.migrate();
        // update posts: checks GitHub a minute after start, then every 6 hours (Settings → Update)
        Updates.localVersion;
    }
}
