import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import "../../"
import "../../ui"
import "../dock"

Variants {
    model: Quickshell.screens

    delegate: Component {
        id: dockDelegate
        Scope {
            id: dockScope
            required property var modelData

            PanelWindow {
                id: dockExclusionWindow
                screen: dockScope.modelData

                WlrLayershell.namespace: "qs-dock-exclusion"
                WlrLayershell.layer: dockWindow.dockOnTop ? WlrLayer.Top : WlrLayer.Bottom
                color: "transparent"
                visible: !ScreenEdges.modern && dockWindow.isEffectivelyExclusive

                exclusionMode: ExclusionMode.Normal
                exclusiveZone: dockWindow.isEffectivelyExclusive ? dockWindow.dockReservedSpace : 0

                anchors {
                    top: dockWindow.dockPosition === "top" || dockWindow.isVertical
                    bottom: dockWindow.dockPosition === "bottom" || dockWindow.isVertical
                    left: dockWindow.dockPosition === "left" || !dockWindow.isVertical
                    right: dockWindow.dockPosition === "right" || !dockWindow.isVertical
                }

                implicitHeight: dockWindow.isVertical ? 0 : dockWindow.dockReservedSpace
                implicitWidth: dockWindow.isVertical ? dockWindow.dockReservedSpace : 0

                mask: Region {}
            }

            PanelWindow {
                id: dockWindow
                readonly property int frameInset: ScreenEdges.inset(dockScope.modelData)
                property bool frameEdgeHovered: false
                readonly property bool frameTriggerActive: ScreenEdges.modern && edgeTrigger.visible && frameInset > 0
                readonly property rect frameTriggerRect: Qt.rect(
                    isVertical ? (dockPosition === "right" ? screen.width - frameInset : 0) : margins.left + edgeTrigger.x,
                    isVertical ? margins.top + edgeTrigger.y : (dockPosition === "bottom" ? screen.height - frameInset : 0),
                    isVertical ? frameInset : edgeTrigger.width,
                    isVertical ? edgeTrigger.height : frameInset)
                margins { top: dockWindow.frameInset; bottom: dockWindow.frameInset; left: dockWindow.frameInset; right: dockWindow.frameInset }
                property var modelData: dockScope.modelData
                screen: dockScope.modelData

                WlrLayershell.namespace: "qs-dock"
                WlrLayershell.layer: (dockWindow.dockOnTop || dockWindow.editMode) ? WlrLayer.Top : WlrLayer.Bottom
                focusable: dockWindow.editMode
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore

                property int configRevision: 0
                property bool initialized: false

                readonly property real screenWidth: (dockWindow.screen && dockWindow.screen.width > 0) ? dockWindow.screen.width : (dockScope.modelData && dockScope.modelData.width > 0 ? dockScope.modelData.width : 0)
                readonly property real screenHeight: (dockWindow.screen && dockWindow.screen.height > 0) ? dockWindow.screen.height : (dockScope.modelData && dockScope.modelData.height > 0 ? dockScope.modelData.height : 0)
                readonly property real effectiveWindowWidth: dockWindow.width > 0 ? dockWindow.width : screenWidth
                readonly property real effectiveWindowHeight: dockWindow.height > 0 ? dockWindow.height : screenHeight

                Timer {
                    id: initTimer
                    interval: 50
                    repeat: false
                    onTriggered: dockWindow.initialized = true
                }

                Connections {
                    target: (typeof Config !== "undefined") ? Config : null
                    function onSettingsLoaded() { dockWindow.configRevision++; }
                    function onDataReadyChanged() { dockWindow.configRevision++; }
                    function onRawSettingsChanged() { dockWindow.configRevision++; }
                }

                property var defaultDockSettings: ({
                    "enabled": true,
                    "position": "bottom",
                    "onTop": true,
                    "elementSize": 44,
                    "floating": false,
                    "opacity": 100,
                    "exclusive": false,
                    "autohide": false,
                    "smartAutohide": true,
                    "autohideTimeout": 1000,
                    "editing": false,
                    "apps": [],
                    "overrideBoundsCorrection": false,
                    "enableScrolling": false,
                    "visibleElements": 7,
                    "scrollingElements": 7,
                    "maxVisibleElements": 7,
                    "maxElements": 7,
                    "hoverScale": 120,
                    "cascadeScale": false
                })

                property var rawDockSettings: {
                    let dummy = configRevision;
                    if (typeof Config !== "undefined" && Config.rawSettings && Config.rawSettings.dock) {
                        return Config.rawSettings.dock;
                    }
                    if (typeof Config !== "undefined" && typeof Config.getSetting === "function") {
                        return Config.getSetting("dock", defaultDockSettings);
                    }
                    return defaultDockSettings;
                }

                property var defaultLauncherSettings: ({
                    "position": "top",
                    "width": 600,
                    "itemCount": 6,
                    "terminalCommand": "kitty -e",
                    "smartRanking": true
                })

                property var rawLauncherSettings: {
                    let dummy = configRevision;
                    if (typeof Config !== "undefined" && Config.rawSettings && Config.rawSettings.launcher) {
                        return Config.rawSettings.launcher;
                    }
                    if (typeof Config !== "undefined" && typeof Config.getSetting === "function") {
                        return Config.getSetting("launcher", defaultLauncherSettings);
                    }
                    return defaultLauncherSettings;
                }

                property real launcherCustomWidth: (rawLauncherSettings && rawLauncherSettings.width !== undefined && !isNaN(rawLauncherSettings.width) && rawLauncherSettings.width > 0) ? rawLauncherSettings.width : 600
                property int launcherCustomItemCount: (rawLauncherSettings && rawLauncherSettings.itemCount !== undefined && !isNaN(rawLauncherSettings.itemCount) && rawLauncherSettings.itemCount > 0) ? rawLauncherSettings.itemCount : 6

                property bool dockEnabled: rawDockSettings.enabled !== undefined ? rawDockSettings.enabled : true
                property string dockPosition: rawDockSettings.position !== undefined ? rawDockSettings.position : "bottom"
                property bool dockOnTop: {
                    let val = undefined;
                    if (rawDockSettings && rawDockSettings.onTop !== undefined) {
                        val = rawDockSettings.onTop;
                    } else if (typeof Config !== "undefined" && Config.rawSettings && Config.rawSettings["dock.onTop"] !== undefined) {
                        val = Config.rawSettings["dock.onTop"];
                    }
                    if (val === undefined || val === null) return true;
                    if (typeof val === "boolean") return val;
                    if (typeof val === "string") return val.toLowerCase() === "true" || val === "1";
                    return Boolean(val);
                }
                property int rawElementSize: rawDockSettings.elementSize !== undefined ? rawDockSettings.elementSize : 44
                property bool overrideBoundsCorrection: rawDockSettings.overrideBoundsCorrection !== undefined ? Boolean(rawDockSettings.overrideBoundsCorrection) : false

                property bool dockExclusive: {
                    let val = undefined;
                    if (rawDockSettings) {
                        val = rawDockSettings.exclusive !== undefined ? rawDockSettings.exclusive : rawDockSettings.exclusiveMode;
                    }
                    if (val === undefined && typeof Config !== "undefined" && Config.rawSettings) {
                        val = Config.rawSettings["dock.exclusive"] !== undefined ? Config.rawSettings["dock.exclusive"] : Config.rawSettings["dock.exclusiveMode"];
                    }
                    if (val === undefined || val === null) return false;
                    if (typeof val === "boolean") return val;
                    if (typeof val === "string") return val.toLowerCase() === "true" || val === "1";
                    return Boolean(val);
                }

                property bool smartAutohide: {
                    let val = undefined;
                    if (rawDockSettings && rawDockSettings.smartAutohide !== undefined) {
                        val = rawDockSettings.smartAutohide;
                    } else if (typeof Config !== "undefined" && Config.rawSettings && Config.rawSettings["dock.smartAutohide"] !== undefined) {
                        val = Config.rawSettings["dock.smartAutohide"];
                    }
                    if (val === undefined || val === null) return true;
                    if (typeof val === "boolean") return val;
                    if (typeof val === "string") return val.toLowerCase() === "true" || val === "1";
                    return Boolean(val);
                }

                property bool isNiri: false
                property bool isSway: false
                readonly property string myOutput: (dockWindow.screen && dockWindow.screen.name) ? dockWindow.screen.name : ""
                readonly property int niriActiveIndex: NiriState.activeIndexFor(myOutput)
                readonly property var niriOccupiedMap: NiriState.occupiedMap
                property int swayActiveIndex: 0
                property var swayOccupiedMap: ({})

                property int activeIndex: {
                    let idx = -1;
                    if (isNiri) {
                        idx = niriActiveIndex;
                    } else if (isSway) {
                        idx = swayActiveIndex;
                    } else if (typeof Hyprland !== "undefined") {
                        const fw = Hyprland.focusedWorkspace;
                        if (!fw) return -1;
                        idx = fw.id - 1;
                    }
                    return idx >= 0 ? idx : -1;
                }

                readonly property bool isWorkspaceBusy: {
                    if (isNiri) {
                        return !!niriOccupiedMap[activeIndex];
                    }
                    if (isSway) {
                        return !!swayOccupiedMap[activeIndex];
                    }
                    if (typeof Hyprland !== "undefined") {
                        let ws = null;
                        if (dockWindow.screen && Hyprland.monitors && Hyprland.monitors.values) {
                            let mon = Hyprland.monitors.values.find(m => m.name === dockWindow.screen.name);
                            if (mon && mon.activeWorkspace) {
                                ws = mon.activeWorkspace;
                            }
                        }
                        if (!ws && Hyprland.focusedWorkspace) {
                            ws = Hyprland.focusedWorkspace;
                        }
                        if (!ws && activeIndex >= 0 && Hyprland.workspaces && Hyprland.workspaces.values) {
                            ws = Hyprland.workspaces.values.find(w => w.id === activeIndex + 1) ?? null;
                        }
                        if (ws) {
                            if (ws.toplevels && ws.toplevels.values) {
                                return ws.toplevels.values.length > 0;
                            }
                            if (ws.windows !== undefined) {
                                return ws.windows > 0;
                            }
                        }
                    }
                    return false;
                }

                property bool autohide: rawDockSettings.autohide !== undefined ? rawDockSettings.autohide : false
                readonly property bool effectiveAutohide: smartAutohide ? isWorkspaceBusy : autohide

                onEffectiveAutohideChanged: hideTimer.stop()
                onActiveIndexChanged: hideTimer.stop()


                Process {
                    id: swayPoller
                    running: false
                    command: [
                        "bash",
                        "-c",
                        "swaymsg -t get_workspaces -r 2>/dev/null || echo '[]'"
                    ]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            try {
                                let wsList = JSON.parse(this.text) || [];
                                let occ = {};
                                let activeIdx = 0;
                                for (let i = 0; i < wsList.length; i++) {
                                    let w = wsList[i];
                                    let num = (w.num !== undefined && w.num > 0) ? w.num : parseInt(w.name);
                                    let idx = (!isNaN(num) && num > 0) ? num - 1 : i;
                                    if (w.focused) {
                                        activeIdx = idx;
                                    }
                                    occ[idx] = true;
                                }
                                dockWindow.swayActiveIndex = activeIdx;
                                dockWindow.swayOccupiedMap = occ;
                            } catch (e) {}
                        }
                    }
                }

                property bool _stopping: false

                Timer {
                    id: swayRestartTimer
                    interval: 1000
                    repeat: false
                    onTriggered: {
                        if (!dockWindow._stopping && dockWindow.isSway && !swayWaiter.running) {
                            swayWaiter.running = true;
                        }
                    }
                }

                Process {
                    id: swayWaiter
                    running: false
                    command: [
                        "swaymsg",
                        "-t",
                        "subscribe",
                        "-m",
                        "[\"workspace\", \"window\"]"
                    ]
                    stdout: SplitParser {
                        onRead: data => {
                            if (data && data.indexOf("\"change\"") !== -1 && !dockWindow._stopping && dockWindow.isSway && !swayPoller.running) {
                                swayPoller.running = true;
                            }
                        }
                    }
                    onExited: (exitCode) => {
                        if (exitCode !== 127 && !dockWindow._stopping && dockWindow.isSway) {
                            swayRestartTimer.restart();
                        }
                    }
                }

                readonly property bool isEffectivelyExclusive: dockWindow.initialized && dockEnabled && dockExclusive && !effectiveAutohide && !isFullscreenActive && !editMode && (dockAppsModel.count > 0)
                readonly property int dockReservedSpace: Math.round(dockContainer.fullThickness + effectiveMargin)

                property real dockHoverScaleMultiplier: {
                    let val = undefined;
                    if (rawDockSettings && rawDockSettings.hoverScale !== undefined) {
                        val = rawDockSettings.hoverScale;
                    } else if (typeof Config !== "undefined" && Config.rawSettings && Config.rawSettings["dock.hoverScale"] !== undefined) {
                        val = Config.rawSettings["dock.hoverScale"];
                    }
                    let parsed = parseFloat(val);
                    if (isNaN(parsed) || parsed < 100) return 1.20;
                    return parsed / 100.0;
                }

                property bool dockCascadeScale: {
                    let val = undefined;
                    if (rawDockSettings && rawDockSettings.cascadeScale !== undefined) {
                        val = rawDockSettings.cascadeScale;
                    } else if (typeof Config !== "undefined" && Config.rawSettings && Config.rawSettings["dock.cascadeScale"] !== undefined) {
                        val = Config.rawSettings["dock.cascadeScale"];
                    }
                    if (val === undefined || val === null) return false;
                    if (typeof val === "boolean") return val;
                    if (typeof val === "string") return val.toLowerCase() === "true" || val === "1";
                    return Boolean(val);
                }

                readonly property real hoverExpansion: Math.round(Math.max(s(24), s(dockElementSize) * (dockHoverScaleMultiplier - 1.0) + s(12)))

                property bool enableScrolling: {
                    let val = undefined;
                    if (rawDockSettings) {
                        val = rawDockSettings.enableScrolling !== undefined ? rawDockSettings.enableScrolling :
                              (rawDockSettings.scrollingEnabled !== undefined ? rawDockSettings.scrollingEnabled :
                              (rawDockSettings.scrollEnabled !== undefined ? rawDockSettings.scrollEnabled :
                              (rawDockSettings.scrolling !== undefined ? rawDockSettings.scrolling : undefined)));
                    }
                    if (val === undefined && typeof Config !== "undefined" && Config.rawSettings) {
                        val = Config.rawSettings["dock.enableScrolling"] !== undefined ? Config.rawSettings["dock.enableScrolling"] :
                              (Config.rawSettings["dock.scrollingEnabled"] !== undefined ? Config.rawSettings["dock.scrollingEnabled"] :
                              (Config.rawSettings["enableScrolling"] !== undefined ? Config.rawSettings["enableScrolling"] : undefined));
                    }
                    if (val === undefined || val === null) return false;
                    if (typeof val === "boolean") return val;
                    if (typeof val === "string") return val.toLowerCase() === "true" || val === "1";
                    if (typeof val === "number") return val !== 0;
                    return Boolean(val);
                }

                property int dockVisibleElements: {
                    let val = undefined;
                    if (rawDockSettings) {
                        val = rawDockSettings.visibleElements !== undefined ? rawDockSettings.visibleElements :
                              (rawDockSettings.scrollingElements !== undefined ? rawDockSettings.scrollingElements :
                              (rawDockSettings.maxVisibleElements !== undefined ? rawDockSettings.maxVisibleElements :
                              (rawDockSettings.maxElements !== undefined ? rawDockSettings.maxElements :
                              (rawDockSettings.visibleItems !== undefined ? rawDockSettings.visibleItems :
                              (rawDockSettings.scrollElements !== undefined ? rawDockSettings.scrollElements :
                              (rawDockSettings.scrollingLimit !== undefined ? rawDockSettings.scrollingLimit :
                              (rawDockSettings.scrollingItemCount !== undefined ? rawDockSettings.scrollingItemCount :
                              (rawDockSettings.itemCount !== undefined ? rawDockSettings.itemCount : undefined))))))));
                    }
                    if (val === undefined && typeof Config !== "undefined" && Config.rawSettings) {
                        val = Config.rawSettings["dock.visibleElements"] !== undefined ? Config.rawSettings["dock.visibleElements"] :
                              (Config.rawSettings["dock.scrollingElements"] !== undefined ? Config.rawSettings["dock.scrollingElements"] :
                              (Config.rawSettings["visibleElements"] !== undefined ? Config.rawSettings["visibleElements"] : undefined));
                    }
                    let parsed = parseInt(val);
                    return (!isNaN(parsed) && parsed > 0) ? parsed : 7;
                }

                property int dockElementSize: {
                    if (overrideBoundsCorrection) return rawElementSize;
                    if (enableScrolling) return rawElementSize;
                    let countToCheck = editMode ? (dockContainer.effectiveItemCount + 1) : dockContainer.effectiveItemCount;
                    if (countToCheck <= 0) return rawElementSize;
                    let avail = (isVertical ? effectiveWindowHeight : effectiveWindowWidth) - s(40) - (sameSideAsBar ? barHeight : 0);
                    let spacing = editMode ? s(10) : s(8);
                    let pad = s(20);
                    let needed = countToCheck * s(rawElementSize) + Math.max(0, countToCheck - 1) * spacing + pad;
                    if (needed > avail) {
                        let maxElemPx = (avail - pad - Math.max(0, countToCheck - 1) * spacing) / countToCheck;
                        let scaleRatio = s(100) / 100.0;
                        if (scaleRatio <= 0) scaleRatio = 1.0;
                        let adjusted = Math.floor(maxElemPx / scaleRatio);
                        return Math.max(20, Math.min(rawElementSize, adjusted));
                    }
                    return rawElementSize;
                }

                property bool rawDockFloating: rawDockSettings.floating !== undefined ? rawDockSettings.floating : false
                property bool dockFloating: rawDockFloating || (sameSideAsBar && !isBarSolid)
                property real dockOpacitySetting: {
                    if (rawDockSettings.opacity !== undefined) return Number(rawDockSettings.opacity);
                    if (rawDockSettings.transparency !== undefined) return Math.max(0, 100 - Number(rawDockSettings.transparency));
                    return 100;
                }
                // dock.background off: only the app icons, no panel behind them (the opacity setting is kept for when it is on)
                readonly property bool dockBackground: rawDockSettings.background !== undefined ? Boolean(rawDockSettings.background) : true
                readonly property real dockOpacity: dockBackground ? Math.max(0.0, Math.min(1.0, dockOpacitySetting / 100.0)) : 0.0
                property real floatingMargin: dockFloating ? s(8) : 0
                Behavior on floatingMargin {
                    enabled: dockWindow.initialized && !dockWindow.positionChanging
                    NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
                }

                property int autohideTimeout: rawDockSettings.autohideTimeout !== undefined ? rawDockSettings.autohideTimeout : 1000
                property real autohideHitSize: s(18)
                property bool editMode: rawDockSettings.editing !== undefined ? rawDockSettings.editing : false

                property real editMargin: (editMode && !dockFloating) ? s(20) : 0
                Behavior on editMargin {
                    enabled: dockWindow.initialized && !dockWindow.positionChanging
                    NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
                }
                readonly property real effectiveMargin: floatingMargin + editMargin

                property int dragSourceIndex: -1
                property int dropTargetIndex: -1

                property bool positionChanging: false

                Timer {
                    id: positionChangeTimer
                    interval: 300
                    onTriggered: dockWindow.positionChanging = false
                }

                onDockPositionChanged: {
                    dockWindow.positionChanging = true;
                    dockContainer.scrollIndex = 0;
                    dockContainer.hoveredItemIndex = -1;
                    positionChangeTimer.restart();
                }

                visible: dockWindow.initialized && dockEnabled && !isFullscreenActive && (dockAppsModel.count > 0 || editMode)

                property var rawBarSettings: {
                    let dummy = configRevision;
                    return (typeof Config !== "undefined" && Config.rawSettings && Config.rawSettings.bar) ? Config.rawSettings.bar : ({});
                }

                property string barPosition: (rawBarSettings && rawBarSettings.position !== undefined) ? rawBarSettings.position : "top"
                // the Anserin interface has no Bar: nothing keeps room for it
                property bool barAutohide: true   // there is no Bar
                property real barHeight: (rawBarSettings && rawBarSettings.height !== undefined) ? s(rawBarSettings.height) : s(40)

                property string barStyle: {
                    if (ScreenEdges.modern) return "edge";
                    let dummy = configRevision;
                    if (typeof Config === "undefined" || !Config.rawSettings || !Config.rawSettings.bar) return "modular";
                    let s = Config.rawSettings.bar.style;
                    if (typeof s === "string") return s;
                    if (s && typeof s === "object") {
                        if (s.fill || s.mode === "fill") return "fill";
                        if (s.solid || s.mode === "solid") return "solid";
                    }
                    return "modular";
                }
                readonly property bool isBarSolid: barStyle === "solid" || barStyle === "fill" || barStyle === "edge"

                readonly property bool isOsdFullscreen: (typeof OsdController !== "undefined") ? Boolean(OsdController.isFullscreen) : false
                readonly property bool isToplevelFullscreen: {
                    try {
                        if (typeof ToplevelManager !== "undefined" && ToplevelManager.activeToplevel && ToplevelManager.activeToplevel.fullscreen) {
                            let atl = ToplevelManager.activeToplevel;
                            if (atl.screens && atl.screens.length > 0) {
                                return atl.screens.indexOf(dockWindow.screen) !== -1;
                            }
                            return true;
                        }
                    } catch (e) {}
                    return false;
                }
                readonly property bool isHyprlandFullscreen: {
                    try {
                        if (typeof Hyprland !== "undefined" && Hyprland.focusedWorkspace) {
                            return Boolean(Hyprland.focusedWorkspace.hasFullscreen || (Hyprland.activeToplevel && Hyprland.activeToplevel.fullscreen));
                        }
                    } catch (e) {}
                    return false;
                }
                readonly property bool isFullscreenActive: ScreenEdges.modern ? ScreenEdges.fullscreen(dockScope.modelData) : (isOsdFullscreen || isToplevelFullscreen || isHyprlandFullscreen)

                readonly property bool isBarEffectivelyHidden: barAutohide || isFullscreenActive
                readonly property bool sameSideAsBar: (dockPosition === barPosition) && !isBarEffectivelyHidden
                readonly property real barMarginOffset: (!isBarSolid && !barAutohide) ? s(4) : 0
                readonly property real barOffset: sameSideAsBar ? (barHeight + barMarginOffset) : 0

                readonly property bool isVertical: dockPosition === "left" || dockPosition === "right"

                function s(val) {
                    return (typeof Scaler !== "undefined" && Scaler.s) ? Scaler.s(val) : val;
                }

                property real cornerRadius: ThemeBackend.borderRadius <= 16 ? ThemeBackend.borderRadius * 2 : Math.min(32, 32 - 16 * Math.exp(-(ThemeBackend.borderRadius - 16) / 12))
                property real outerCornerRadius: cornerRadius

                property real dockTotalLength: {
                    let len = (isVertical ? dockContainer.baseHeight : dockContainer.baseWidth) + (dockContainer.isAttached ? outerCornerRadius * 2 : 0) + s(12);
                    return len * 1.2;
                }

                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                Timer {
                    id: hideTimer
                    interval: dockWindow.autohideTimeout
                }

                function checkHideTimer() {
                    if (!dockHover.hovered && !edgeHover.hovered && !frameEdgeHovered && dockWindow.effectiveAutohide && !dockWindow.editMode) {
                        hideTimer.restart();
                    } else {
                        hideTimer.stop();
                    }
                }

                Connections {
                    target: dockHover
                    function onHoveredChanged() { dockWindow.checkHideTimer(); }
                }

                property bool isRevealed: {
                    if (isFullscreenActive) return false;
                    if (frameEdgeHovered) return true;
                    if (editMode) return true;
                    if (!effectiveAutohide) return true;
                    if (dockHover.hovered) return true;
                    if (edgeHover.hovered) return true;
                    if (hideTimer.running) return true;
                    return false;
                }

                ListModel {
                    id: dockAppsModel
                }

                function loadApps() {
                    let customApps = rawDockSettings.apps;
                    if (!customApps || !Array.isArray(customApps)) customApps = [];
                    if (dockAppsModel.count === customApps.length) {
                        let matches = true;
                        for (let i = 0; i < customApps.length; i++) {
                            let cur = dockAppsModel.get(i);
                            let app = customApps[i];
                            let id = app.desktop_id || app.id || "";
                            if (!cur || cur.desktop_id !== id || cur.name !== (app.name || "") || cur.icon !== (app.icon || "")) {
                                matches = false;
                                break;
                            }
                        }
                        if (matches) return;
                    }
                    dockAppsModel.clear();
                    for (let k = 0; k < customApps.length; k++) {
                        let app = customApps[k];
                        dockAppsModel.append({
                            name: app.name || "",
                            comment: app.comment || "",
                            desktop_id: app.desktop_id || app.id || "",
                            icon: app.icon || ""
                        });
                    }
                }

                function saveApps() {
                    let arr = [];
                    for (let i = 0; i < dockAppsModel.count; i++) {
                        let item = dockAppsModel.get(i);
                        if (item) {
                            arr.push({
                                "name": item.name || "",
                                "comment": item.comment || "",
                                "desktop_id": item.desktop_id || "",
                                "icon": item.icon || ""
                            });
                        }
                    }
                    let current = JSON.parse(JSON.stringify(rawDockSettings || defaultDockSettings));
                    current.apps = arr;
                    current.visibleElements = dockVisibleElements;
                    current.enableScrolling = enableScrolling;
                    current.exclusive = dockExclusive;
                    current.onTop = dockOnTop;
                    current.smartAutohide = smartAutohide;
                    if (typeof Config !== "undefined" && typeof Config.setSetting === "function") {
                        Config.setSetting("dock", current);
                    }
                }

                function isAppInDock(desktopId) {
                    if (!desktopId) return false;
                    for (let i = 0; i < dockAppsModel.count; i++) {
                        let it = dockAppsModel.get(i);
                        if (it && it.desktop_id === desktopId) return true;
                    }
                    return false;
                }

                function addApp(entry) {
                    if (!entry) return;
                    let id = entry.id || entry.desktop_id || "";
                    if (isAppInDock(id)) return;
                    dockAppsModel.append({
                        name: entry.name || "",
                        comment: entry.comment || "",
                        desktop_id: id,
                        icon: entry.icon || ""
                    });
                    saveApps();
                }

                function removeAppByDesktopId(desktopId) {
                    for (let i = 0; i < dockAppsModel.count; i++) {
                        let it = dockAppsModel.get(i);
                        if (it && it.desktop_id === desktopId) {
                            dockAppsModel.remove(i, 1);
                            saveApps();
                            return;
                        }
                    }
                }

                function setEditMode(val) {
                    let current = JSON.parse(JSON.stringify(rawDockSettings || defaultDockSettings));
                    current.editing = val;
                    current.visibleElements = dockVisibleElements;
                    current.enableScrolling = enableScrolling;
                    current.exclusive = dockExclusive;
                    current.onTop = dockOnTop;
                    current.smartAutohide = smartAutohide;
                    if (typeof Config !== "undefined" && typeof Config.setSetting === "function") {
                        Config.setSetting("dock", current);
                    }
                    if (typeof Sounds !== "undefined") {
                        Sounds.playSfx(val ? "guide/barconfig/out.wav" : "guide/barconfig/in.wav");
                    }
                }

                function grabPickerFocus() {
                    const picker = appPickerLoader.item;
                    if (picker && picker.searchInput) {
                        picker.searchInput.forceActiveFocus();
                        if (typeof picker.searchInput.forceInputFocus === "function") {
                            picker.searchInput.forceInputFocus();
                        }
                    }
                }

                Timer {
                    id: pickerFocusTimer
                    interval: 50
                    repeat: false
                    onTriggered: dockWindow.grabPickerFocus()
                }

                Timer {
                    id: pickerFocusRetryTimer
                    interval: 150
                    repeat: false
                    onTriggered: dockWindow.grabPickerFocus()
                }

                Timer {
                    id: pickerFocusFinalTimer
                    interval: 300
                    repeat: false
                    onTriggered: dockWindow.grabPickerFocus()
                }

                property var allDesktopApps: []
                ListModel { id: pickerFilteredModel }

                function loadAllDesktopApps() {
                    let list = [];
                    if (typeof DesktopEntries !== "undefined" && DesktopEntries.applications && DesktopEntries.applications.values) {
                        let entries = DesktopEntries.applications.values;
                        for (let i = 0; i < entries.length; i++) {
                            let e = entries[i];
                            if (e.noDisplay) continue;
                            list.push({
                                id: e.id || "",
                                name: e.name || "",
                                comment: e.comment || "",
                                icon: e.icon || ""
                            });
                        }
                    }
                    list.sort(function(a, b) {
                        return (a.name || "").localeCompare(b.name || "");
                    });
                    dockWindow.allDesktopApps = list;
                    const picker = appPickerLoader.item;
                    let currentQuery = (picker && picker.searchInput && picker.searchInput.text !== undefined) ? picker.searchInput.text : "";
                    filterPickerApps(currentQuery);
                }

                function filterPickerApps(query) {
                    pickerFilteredModel.clear();
                    let q = (query || "").trim().toLowerCase();
                    for (let i = 0; i < allDesktopApps.length; i++) {
                        let app = allDesktopApps[i];
                        if (!q || app.name.toLowerCase().includes(q) || app.comment.toLowerCase().includes(q) || app.id.toLowerCase().includes(q)) {
                            pickerFilteredModel.append({
                                id: app.id || "",
                                name: app.name || "",
                                comment: app.comment || "",
                                icon: app.icon || "",
                                modelData: app
                            });
                        }
                    }
                }

                onEditModeChanged: {
                    dockContainer.hoveredItemIndex = -1;
                    if (editMode) {
                        pickerUnloadTimer.stop();
                        pickerKeepAlive = true;
                        loadAllDesktopApps();
                        pickerFocusTimer.restart();
                        pickerFocusRetryTimer.restart();
                        pickerFocusFinalTimer.restart();
                    } else {
                        const picker = appPickerLoader.item;
                        if (picker && picker.searchInput && typeof picker.searchInput.clear === "function") {
                            picker.searchInput.clear();
                        } else if (picker && picker.searchInput && picker.searchInput.text !== undefined) {
                            picker.searchInput.text = "";
                        }
                        pickerFocusTimer.stop();
                        pickerFocusRetryTimer.stop();
                        pickerFocusFinalTimer.stop();
                        // the picker fades out, then it and the app list are dropped and the memory given back
                        pickerUnloadTimer.restart();
                    }
                }

                // The Edit dock app picker (and the list of every app behind it) exists only while editing
                property bool pickerKeepAlive: false
                Timer {
                    id: pickerUnloadTimer
                    interval: 400
                    repeat: false
                    onTriggered: {
                        if (dockWindow.editMode) return;
                        dockWindow.pickerKeepAlive = false;
                        dockWindow.allDesktopApps = [];
                        pickerFilteredModel.clear();
                        pickerTrimTimer.restart();
                    }
                }
                // after the picker is really destroyed (deleteLater), so its compiled code is unused and can be trimmed
                Timer {
                    id: pickerTrimTimer
                    interval: 300
                    repeat: false
                    onTriggered: {
                        if (dockWindow.pickerKeepAlive) return;
                        gc();
                        if (typeof Sounds !== "undefined") Sounds.trimMemory();
                    }
                }

                function launchApp(desktopId) {
                    if (typeof DesktopEntries !== "undefined") {
                        let entry = DesktopEntries.byId(desktopId);
                        if (entry) {
                            entry.execute();
                        }
                    }
                }

                Component.onCompleted: {
                    ScreenEdges.registerDock(screen.name, dockWindow);
                    let de = (typeof SystemInfo !== "undefined" && SystemInfo.desktopEnv) ? SystemInfo.desktopEnv.toLowerCase() : "";
                    dockWindow.isNiri = de.indexOf("niri") !== -1;
                    dockWindow.isSway = de.indexOf("sway") !== -1;
                    if (dockWindow.isNiri) {
                        NiriState.subscribe();
                    }
                    if (dockWindow.isSway) {
                        swayPoller.running = true;
                        swayWaiter.running = true;
                    }
                    loadApps();
                    if (editMode) {
                        pickerKeepAlive = true;
                        loadAllDesktopApps();
                    }
                    initTimer.start();
                }

                Component.onDestruction: {
                    dockWindow._stopping = true;
                    swayRestartTimer.stop();
                    swayPoller.running = false;
                    swayWaiter.running = false;
                    ScreenEdges.unregisterDock(screen.name, dockWindow);
                    if (dockWindow.isNiri) {
                        NiriState.unsubscribe();
                    }
                }

                onConfigRevisionChanged: loadApps()

                Connections {
                    target: (typeof DesktopEntries !== "undefined" && DesktopEntries.applications) ? DesktopEntries.applications : null
                    function onValuesChanged() {
                        if (dockWindow.pickerKeepAlive) dockWindow.loadAllDesktopApps();
                    }
                }

                mask: Region {
                    Region {
                        item: dockWindow.editMode ? dismissArea : null
                    }
                    Region {
                        item: (dockWindow.isRevealed || dockContainer.revealProgress > 0.01) ? dockMaskArea : null
                    }
                    Region {
                        item: edgeTrigger
                    }
                    Region {
                        item: dockWindow.editMode ? appPickerLoader.item : null
                    }
                }

                Item {
                    id: dismissArea
                    width: dockWindow.effectiveWindowWidth
                    height: dockWindow.effectiveWindowHeight
                    visible: dockWindow.editMode
                    z: -1

                    MouseArea {
                        anchors.fill: parent
                        onClicked: dockWindow.setEditMode(false)
                    }

                    Keys.onEscapePressed: function(event) {
                        dockWindow.setEditMode(false);
                        event.accepted = true;
                    }
                }

                Item {
                    id: edgeTrigger
                    visible: dockWindow.effectiveAutohide && !dockWindow.isFullscreenActive && !dockWindow.editMode
                    x: {
                        if (dockWindow.isVertical) {
                            if (dockWindow.dockPosition === "right") {
                                return dockWindow.effectiveWindowWidth - width - dockWindow.barOffset;
                            }
                            if (dockWindow.dockPosition === "left") {
                                return dockWindow.barOffset;
                            }
                            return 0;
                        }
                        return Math.round((dockWindow.effectiveWindowWidth - width) / 2);
                    }
                    y: {
                        if (!dockWindow.isVertical) {
                            if (dockWindow.dockPosition === "bottom") {
                                return dockWindow.effectiveWindowHeight - height - dockWindow.barOffset;
                            }
                            if (dockWindow.dockPosition === "top") {
                                return dockWindow.barOffset;
                            }
                            return 0;
                        }
                        return Math.round((dockWindow.effectiveWindowHeight - height) / 2);
                    }
                    width: dockWindow.isVertical ? dockWindow.autohideHitSize : Math.min(dockWindow.effectiveWindowWidth, dockWindow.dockTotalLength)
                    height: dockWindow.isVertical ? Math.min(dockWindow.effectiveWindowHeight, dockWindow.dockTotalLength) : dockWindow.autohideHitSize

                    HoverHandler {
                        id: edgeHover
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onHoveredChanged: dockWindow.checkHideTimer()
                    }
                }

                Item {
                    id: dockMaskArea
                    x: dockContainer.x - (dockContainer.isAttached && !dockWindow.isVertical ? dockWindow.outerCornerRadius : 0) + dockTransform.x - dockWindow.hoverExpansion
                    y: dockContainer.y - (dockContainer.isAttached && dockWindow.isVertical ? dockWindow.outerCornerRadius : 0) + dockTransform.y - dockWindow.hoverExpansion
                    width: dockContainer.width + (dockContainer.isAttached && !dockWindow.isVertical ? dockWindow.outerCornerRadius * 2 : 0) + dockWindow.hoverExpansion * 2
                    height: dockContainer.height + (dockContainer.isAttached && dockWindow.isVertical ? dockWindow.outerCornerRadius * 2 : 0) + dockWindow.hoverExpansion * 2
                }

                Item {
                    id: dragOverlay
                    anchors.fill: parent
                    z: 999999
                }

                Item {
                    id: dockContainer

                    readonly property bool isAttached: !dockWindow.dockFloating && !dockWindow.editMode && !(dockWindow.sameSideAsBar && !dockWindow.isBarSolid)
                    property real outerCornerProgress: isAttached ? 1.0 : 0.0

                    Behavior on outerCornerProgress {
                        enabled: dockWindow.initialized && !dockWindow.positionChanging
                        NumberAnimation {
                            duration: dockContainer.isAttached ? 240 : 320
                            easing.type: dockContainer.isAttached ? Easing.OutQuad : Easing.InQuad
                        }
                    }

                    property real dynamicCornerRadius: (dockWindow.dockFloating || dockWindow.editMode)
                        ? ThemeBackend.borderRadius
                        : Math.max(0, Math.min(dockWindow.outerCornerRadius, (dockWindow.isVertical ? width : height) * 0.5))

                    Behavior on dynamicCornerRadius {
                        enabled: dockWindow.initialized && !dockWindow.positionChanging
                        NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
                    }

                    readonly property int placeholderCount: 6
                    property int totalItemCount: {
                        if (dockAppsModel.count > 0) return dockAppsModel.count;
                        if (dockWindow.editMode) return placeholderCount;
                        return 0;
                    }
                    property int effectiveItemCount: {
                        if (dockWindow.enableScrolling && totalItemCount > 0) {
                            return Math.min(totalItemCount, Math.max(1, dockWindow.dockVisibleElements));
                        }
                        return totalItemCount;
                    }

                    property int scrollIndex: 0
                    readonly property int maxScrollIndex: Math.max(0, totalItemCount - effectiveItemCount)

                    property int hoveredItemIndex: -1

                    Timer {
                        id: hoverResetTimer
                        interval: 80
                        repeat: false
                        onTriggered: dockContainer.hoveredItemIndex = -1
                    }

                    function checkHoverReset() {
                        hoverResetTimer.restart();
                    }

                    function cancelHoverReset() {
                        hoverResetTimer.stop();
                    }

                    onTotalItemCountChanged: {
                        if (scrollIndex > maxScrollIndex) scrollIndex = maxScrollIndex;
                    }
                    onEffectiveItemCountChanged: {
                        if (scrollIndex > maxScrollIndex) scrollIndex = maxScrollIndex;
                    }

                    function scrollNext() {
                        if (scrollIndex < maxScrollIndex) scrollIndex++;
                    }

                    function scrollPrev() {
                        if (scrollIndex > 0) scrollIndex--;
                    }

                    WheelHandler {
                        id: dockWheelHandler
                        target: null
                        orientation: Qt.Vertical | Qt.Horizontal
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: function(event) {
                            if (!dockWindow.enableScrolling) return;
                            let dy = (event.angleDelta && event.angleDelta.y !== 0) ? event.angleDelta.y : (event.pixelDelta ? event.pixelDelta.y : 0);
                            let dx = (event.angleDelta && event.angleDelta.x !== 0) ? event.angleDelta.x : (event.pixelDelta ? event.pixelDelta.x : 0);
                            let delta = Math.abs(dy) >= Math.abs(dx) ? dy : dx;
                            if (delta < 0) {
                                dockContainer.scrollNext();
                            } else if (delta > 0) {
                                dockContainer.scrollPrev();
                            }
                            event.accepted = true;
                        }
                    }

                    property real itemSpacing: dockWindow.editMode ? dockWindow.s(10) : dockWindow.s(8)
                    property real itemSize: dockWindow.s(dockWindow.dockElementSize)
                    property real itemStep: itemSize + itemSpacing

                    property real dockContentLength: effectiveItemCount * itemSize + Math.max(0, effectiveItemCount - 1) * itemSpacing
                    property real dockThickness: itemSize

                    property real fullThickness: dockThickness + dockWindow.s(16)
                    property real fullContentLength: dockContentLength + dockWindow.s(20)

                    property real baseWidth: Math.round(dockWindow.isVertical ? fullThickness : fullContentLength)
                    property real baseHeight: Math.round(dockWindow.isVertical ? fullContentLength : fullThickness)

                    Behavior on baseWidth {
                        enabled: dockWindow.initialized && !dockWindow.positionChanging
                        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                    }
                    Behavior on baseHeight {
                        enabled: dockWindow.initialized && !dockWindow.positionChanging
                        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                    }

                    property real revealProgress: dockWindow.isRevealed ? 1.0 : 0.0
                    Behavior on revealProgress {
                        enabled: dockWindow.initialized && !dockWindow.positionChanging
                        NumberAnimation {
                            duration: dockWindow.isRevealed ? 240 : 180
                            easing.type: dockWindow.isRevealed ? Easing.OutCubic : Easing.InCubic
                        }
                    }

                    width: (dockWindow.sameSideAsBar && dockWindow.isVertical)
                        ? Math.round(baseWidth * revealProgress)
                        : baseWidth

                    height: (dockWindow.sameSideAsBar && !dockWindow.isVertical)
                        ? Math.round(baseHeight * revealProgress)
                        : baseHeight

                    x: {
                        if (!dockWindow.isVertical) return Math.round((dockWindow.effectiveWindowWidth - width) / 2);
                        if (dockWindow.dockPosition === "left") {
                            return Math.round(dockWindow.barOffset + dockWindow.effectiveMargin);
                        }
                        if (dockWindow.dockPosition === "right") {
                            return Math.round(dockWindow.effectiveWindowWidth - width - dockWindow.barOffset - dockWindow.effectiveMargin);
                        }
                        return Math.round((dockWindow.effectiveWindowWidth - width) / 2);
                    }

                    y: {
                        if (dockWindow.isVertical) return Math.round((dockWindow.effectiveWindowHeight - height) / 2);
                        if (dockWindow.dockPosition === "top") {
                            return Math.round(dockWindow.barOffset + dockWindow.effectiveMargin);
                        }
                        if (dockWindow.dockPosition === "bottom") {
                            return Math.round(dockWindow.effectiveWindowHeight - height - dockWindow.barOffset - dockWindow.effectiveMargin);
                        }
                        return Math.round((dockWindow.effectiveWindowHeight - height) / 2);
                    }

                    property real hideOffset: {
                        if (dockWindow.isVertical) {
                            let dist = width + dockWindow.barOffset + dockWindow.effectiveMargin + dockWindow.s(20);
                            return dockWindow.dockPosition === "left" ? -dist : dist;
                        } else {
                            let dist = height + dockWindow.barOffset + dockWindow.effectiveMargin + dockWindow.s(20);
                            return dockWindow.dockPosition === "top" ? -dist : dist;
                        }
                    }

                    transform: Translate {
                        id: dockTransform
                        x: (!dockWindow.sameSideAsBar && dockWindow.isVertical) ? (dockWindow.isRevealed ? 0 : dockContainer.hideOffset) : 0
                        y: (!dockWindow.sameSideAsBar && !dockWindow.isVertical) ? (dockWindow.isRevealed ? 0 : dockContainer.hideOffset) : 0

                        Behavior on x {
                            enabled: dockWindow.initialized && !dockWindow.positionChanging && !dockWindow.sameSideAsBar
                            NumberAnimation { duration: 280; easing.type: Easing.OutQuint }
                        }
                        Behavior on y {
                            enabled: dockWindow.initialized && !dockWindow.positionChanging && !dockWindow.sameSideAsBar
                            NumberAnimation { duration: 280; easing.type: Easing.OutQuint }
                        }
                    }

                    HoverHandler {
                        id: dockHover
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        margin: dockWindow.hoverExpansion
                        onHoveredChanged: {
                            if (!hovered) {
                                dockContainer.hoveredItemIndex = -1;
                                dockContainer.cancelHoverReset();
                            }
                        }
                    }

                    function calculateDropIndex(mx, my) {
                        if (dockAppsModel.count <= 1) return 0;
                        let spacing = itemSpacing;
                        let size = itemSize;
                        let step = size + spacing;
                        if (dockWindow.isVertical) {
                            let layoutY = dockViewport.y + dockLayout.y;
                            let relY = my - layoutY;
                            let idx = Math.floor((relY + spacing / 2) / step);
                            return Math.max(0, Math.min(dockAppsModel.count - 1, idx));
                        } else {
                            let layoutX = dockViewport.x + dockLayout.x;
                            let relX = mx - layoutX;
                            let idx = Math.floor((relX + spacing / 2) / step);
                            return Math.max(0, Math.min(dockAppsModel.count - 1, idx));
                        }
                    }

                    DockBackdrop {
                        id: dockBgWrapper
                        hostWin: dockWindow
                        hostContainer: dockContainer
                        hostTransform: dockTransform
                    }

                    Item {
                        id: dockContentClipper
                        anchors.fill: parent
                        clip: dockWindow.sameSideAsBar && dockContainer.revealProgress < 0.999
                        opacity: dockWindow.sameSideAsBar ? dockContainer.revealProgress : 1.0
                        visible: !dockWindow.sameSideAsBar || dockContainer.revealProgress > 0.001

                        Item {
                            id: dockViewport
                            x: Math.round((dockContainer.width - width) / 2)
                            y: Math.round((dockContainer.height - height) / 2)

                            width: dockWindow.isVertical ? Math.round(dockContainer.dockThickness + dockWindow.s(16) + dockWindow.hoverExpansion * 2) : dockContainer.dockContentLength
                            height: dockWindow.isVertical ? dockContainer.dockContentLength : Math.round(dockContainer.dockThickness + dockWindow.s(16) + dockWindow.hoverExpansion * 2)
                            clip: dockWindow.enableScrolling && (dockContainer.totalItemCount > dockContainer.effectiveItemCount)
                            visible: width > 0 && height > 0

                            GridLayout {
                                id: dockLayout
                                columns: dockWindow.isVertical ? 1 : Math.max(1, dockContainer.totalItemCount)
                                rows: dockWindow.isVertical ? Math.max(1, dockContainer.totalItemCount) : 1
                                columnSpacing: dockContainer.itemSpacing
                                rowSpacing: dockContainer.itemSpacing
                                width: implicitWidth
                                height: implicitHeight

                                Behavior on columnSpacing {
                                    enabled: dockWindow.initialized && !dockWindow.positionChanging
                                    NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                                }
                                Behavior on rowSpacing {
                                    enabled: dockWindow.initialized && !dockWindow.positionChanging
                                    NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                                }

                                x: {
                                    if (dockWindow.isVertical) {
                                        return Math.round((dockViewport.width - width) / 2);
                                    }
                                    if (!dockWindow.enableScrolling || dockContainer.totalItemCount <= dockContainer.effectiveItemCount) {
                                        return 0;
                                    }
                                    return Math.round(-dockContainer.scrollIndex * dockContainer.itemStep);
                                }

                                y: {
                                    if (!dockWindow.isVertical) {
                                        return Math.round((dockViewport.height - height) / 2);
                                    }
                                    if (!dockWindow.enableScrolling || dockContainer.totalItemCount <= dockContainer.effectiveItemCount) {
                                        return 0;
                                    }
                                    return Math.round(-dockContainer.scrollIndex * dockContainer.itemStep);
                                }

                                Behavior on x {
                                    enabled: dockWindow.initialized && dockWindow.enableScrolling && dockContainer.revealProgress >= 0.99 && !dockWindow.positionChanging
                                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                                }
                                Behavior on y {
                                    enabled: dockWindow.initialized && dockWindow.enableScrolling && dockContainer.revealProgress >= 0.99 && !dockWindow.positionChanging
                                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                                }

                                Repeater {
                                    model: dockAppsModel

                                    delegate: DockIconButton {
                                        hostWin: dockWindow
                                        hostContainer: dockContainer
                                        appsModel: dockAppsModel
                                        overlayLayer: dragOverlay
                                    }
                                }
                            }
                        }
                    }
                }

                // loaded by file name (not as a type) so that after closing, its compiled code can be dropped too
                Loader {
                    id: appPickerLoader
                    z: 100
                    readonly property bool wanted: dockWindow.editMode || dockWindow.pickerKeepAlive
                    onWantedChanged: sync()
                    Component.onCompleted: sync()
                    function sync() {
                        if (wanted && !item && status !== Loader.Loading) {
                            setSource(Qt.resolvedUrl("DockAppPicker.qml"), {
                                hostWin: dockWindow,
                                hostContainer: dockContainer,
                                filteredModel: pickerFilteredModel
                            });
                        } else if (!wanted) {
                            source = "";
                        }
                    }
                }
            }
        }
    }
}
