import QtQuick
import QtQuick.Layouts
import ".."
import "../../../../"
import "../../../guide/display"

// 3A. DISPLAY -> GENERAL (clean monitor controls, Color Temp in tens 0..100, real WidgetPresetGrid)
Column {
    id: page
    property var app: null
    spacing: 11

    DisplayLogic {
        id: dlogic
        rootObj: page.app ? page.app.shim : null
        tabIndex: page.app ? page.app.catIdx : 2
        shown: page.visible
        onScaleCommitted: (monName) => {
            if (page.scaleDrag[monName] !== undefined) {
                const next = Object.assign({}, page.scaleDrag);
                delete next[monName];
                page.scaleDrag = next;
            }
        }
    }
    WidgetsLogic { id: wlogic; rootObj: page.app ? page.app.shim : null; shown: page.visible; onPageHidden: savePopup.close() }
    Item {
        width: 0; height: 0; visible: false
        SavePresetPopup {
            id: savePopup
            rootObj: page.app ? page.app.shim : null
            onOpened: if (page.app) page.app.modalOpened()
            onClosed: if (page.app) page.app.modalClosed()
            onSaveRequested: function(presetName, monName, widgetsList) { wlogic.saveCustomPreset(presetName, monName, widgetsList); }
        }
    }
    Component.onDestruction: savePopup.close()

    readonly property var monitors: dlogic.monitorsList
    function monSettings(name) { const d = dlogic.displaySettings; return d && d.monitors && d.monitors[name] ? d.monitors[name] : ({}); }
    function monPowered(m) { const ms = monSettings(m.name); return ms.powerEnabled !== undefined ? ms.powerEnabled : (m.active !== undefined ? m.active : true); }
    function setMonPower(name, v) { dlogic.updateMonitorSetting(name, "powerEnabled", v); dlogic.applyMonitorPower(name, v); }
    function nightOn(name) { const ms = monSettings(name); return ms.enabled !== undefined ? ms.enabled : false; }
    function nightAutoOf(name) { const ms = monSettings(name); return ms.auto !== undefined ? ms.auto : false; }
    function setNight(name, v) { BlueLight.setEnabled(name, v); dlogic.refreshDisplaySettings(); }
    function setNightAuto(name, v) { BlueLight.setAuto(name, v); dlogic.refreshDisplaySettings(); }

    property var tempDrag: ({})
    function monTemp(name) { if (tempDrag[name] !== undefined) return tempDrag[name]; const ms = monSettings(name); return ms.temperature !== undefined ? ms.temperature : 50; }
    function moveTemp(name, frac) {
        const r = Math.round(frac * 10) * 10;
        if (r === tempDrag[name]) return;
        const t = Object.assign({}, tempDrag); t[name] = r; tempDrag = t;
        dlogic.updateMonitorSettingDebounced(name, r);
    }
    function releaseTemp(name) {
        dlogic.flushMonitorSetting(name);
        const t = Object.assign({}, tempDrag); delete t[name]; tempDrag = t;
    }

    // UI Scale: snaps to exact integer-logical scales (0.5x..3.0x) and applies live + persists via monitors.lua
    property var scaleDrag: ({})
    function monScales(m) { return dlogic.scalesForMonitor(m); }
    function monScaleVal(m) {
        if (m && scaleDrag[m.name] !== undefined) return scaleDrag[m.name];
        return (m && m.scale !== undefined) ? m.scale : 1.0;
    }
    function monScaleFrac(m) {
        const list = monScales(m);
        if (list.length <= 1) return 0;
        const cur = monScaleVal(m);
        let best = 0, bestD = Math.abs(list[0] - cur);
        for (let i = 1; i < list.length; i++) {
            const d = Math.abs(list[i] - cur);
            if (d < bestD) { best = i; bestD = d; }
        }
        return best / (list.length - 1);
    }
    function monScaleStep(m) {
        const list = monScales(m);
        return list.length > 1 ? 1 / (list.length - 1) : 1;
    }
    function moveScale(m, frac) {
        const list = monScales(m);
        if (!m || list.length === 0) return;
        const idx = Math.max(0, Math.min(list.length - 1, Math.round(frac * (list.length - 1))));
        const val = list[idx];
        if (scaleDrag[m.name] === val) return;
        const next = Object.assign({}, scaleDrag); next[m.name] = val; scaleDrag = next;
        dlogic.scaleMoved(m.name, val);
    }
    function releaseScale(m) {
        dlogic.scaleReleased();
        if (!m || scaleDrag[m.name] === undefined) return;
        const next = Object.assign({}, scaleDrag); delete next[m.name]; scaleDrag = next;
    }
    function scaleText(m) {
        const sc = monScaleVal(m);
        const dims = m.dimensions ? m.dimensions.split("x") : [];
        const w = parseInt(dims[0]) || 0, h = parseInt(dims[1]) || 0;
        const text = sc.toFixed(3).replace(/0+$/, '').replace(/\.$/, '.0') + "×";
        return w > 0 && h > 0 ? text + " · " + Math.round(w / sc) + "×" + Math.round(h / sc) : text;
    }

    function widgetsOf(name) { return wlogic.monitorWidgetsMap && wlogic.monitorWidgetsMap[name] ? wlogic.monitorWidgetsMap[name] : []; }
    property var showWidgetPresetsFor: ({})
    function toggleWidgetPresets(name) { const t = Object.assign({}, showWidgetPresetsFor); t[name] = !t[name]; showWidgetPresetsFor = t; }

    Repeater {
        model: page.monitors
        SCard {
            id: monCard
            app: page.app
            required property var modelData
            readonly property string mon: modelData.name
            readonly property bool nightOn: page.nightOn(mon)
            readonly property bool nightAuto: page.nightAutoOf(mon)
            width: parent.width
            title: mon; icon: "󰍹"; statusText: (modelData.dimensions || "").replace("x", "×") + " • " + Math.round(modelData.framerate || 60) + "Hz"
            TileGrid {
                SToggle { app: page.app; visible: page.monitors.length > 1; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰐥"; title: "Enable Monitor"; geoShape: "squircle"; checked: page.monPowered(monCard.modelData); onToggled: (v) => { page.setMonPower(monCard.mon, v); page.app.sfx.playToggle(v); } }
                SToggle { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰖔"; title: "Night Light"; geoShape: "cookie9"; checked: monCard.nightOn; onToggled: (v) => { page.setNight(monCard.mon, v); page.app.sfx.playToggle(v); } }
                SToggle { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰥔"; title: "Auto Schedule"; geoShape: "clover3"; available: monCard.nightOn; checked: monCard.nightAuto; onToggled: (v) => { page.setNightAuto(monCard.mon, v); page.app.sfx.playToggle(v); } }
            }
            Text {
                visible: monCard.nightOn && monCard.nightAuto && (dlogic.scheduleDescription || "") !== ""
                width: parent.width; leftPadding: 4; wrapMode: Text.WordWrap
                text: dlogic.scheduleDescription || ""; font.family: page.app.uiFont; font.pixelSize: page.app.fz(10); color: page.app.cSub
            }
            SSlider {
                app: page.app
                visible: monCard.nightOn && !monCard.nightAuto
                icon: "󰔏"; title: "Color Temperature"
                value: page.monTemp(monCard.mon) / 100
                valueText: String(page.monTemp(monCard.mon))
                onMoved: (v) => page.moveTemp(monCard.mon, v)
                onReleased: page.releaseTemp(monCard.mon)
            }
            SSlider {
                app: page.app
                icon: "󰍍"; title: "UI Scale"
                step: page.monScaleStep(monCard.modelData)
                value: page.monScaleFrac(monCard.modelData)
                valueText: page.scaleText(monCard.modelData)
                onMoved: (v) => page.moveScale(monCard.modelData, v)
                onReleased: page.releaseScale(monCard.modelData)
            }
        }
    }

    Repeater {
        model: page.monitors
        SCard {
            id: wCard
            app: page.app
            required property var modelData
            readonly property string mon: modelData.name
            readonly property int count: page.widgetsOf(mon).length
            readonly property bool presetsOpen: page.showWidgetPresetsFor[mon] === true
            width: parent.width
            title: "Widgets on " + mon; icon: "󰋩"; statusText: count + (count === 1 ? " WIDGET" : " WIDGETS")
            TileGrid {
                SAction { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰐕"; title: "Save as preset"; actionText: "Save"; onTriggered: { page.app.sfx.playQuick(); savePopup.openForMonitor(wCard.mon, page.widgetsOf(wCard.mon)); } }
                SAction { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰄛"; title: "Choose a preset"; actionText: wCard.presetsOpen ? "Hide" : "Show"; onTriggered: { page.toggleWidgetPresets(wCard.mon); page.app.sfx.playClick(); } }
            }
            Loader {
                width: parent.width
                active: wCard.presetsOpen && page.visible
                visible: active
                height: item ? item.implicitHeight : 0
                sourceComponent: WidgetPresetGrid { logic: wlogic; monName: wCard.mon; rootObj: page.app.shim }
            }
        }
    }
}
