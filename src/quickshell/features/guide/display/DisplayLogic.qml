import QtQuick
import Quickshell
import Quickshell.Io
import "../../../"

// What the Display page does, without its look: the monitors (from the compositor), their valid scales, the
// night light (BlueLight) and power and scale changes, with their debounces, and the schedule's sun times.
// Used by the Settings page (DisplayMainTab.qml) and the Control Center's board (controlcenter/board).
// `shown` is whether the page using it is on screen (it reloads the monitors when it appears).
Item {
    id: logic
    property var rootObj: null
    property int tabIndex: 0
    property bool shown: false
    property alias scaleDebounceTimer: scaleDebounceTimer

    signal scaleCommitted(string monName)

    // the scale slider moved / was let go (the debounce applies it a second after the last move)
    function scaleMoved(monName, scaleVal) {
        logic.pendingMonScaleName = monName;
        logic.pendingMonScaleVal = scaleVal;
        scaleDebounceTimer.restart();
    }
    function scaleReleased() {
        scaleDebounceTimer.stop();
        if (logic.pendingMonScaleName !== "") {
            const monName = logic.pendingMonScaleName;
            const scaleVal = logic.pendingMonScaleVal;
            logic.pendingMonScaleName = "";
            logic.commitScale(monName, scaleVal);
        }
    }
    function commitScale(monName, scaleVal) {
        if (!monName || !scaleVal) return;
        const sc = Math.round(Number(scaleVal) * 1000) / 1000;
        if (isNaN(sc) || sc < 0.5 || sc > 3.0) return;
        const mon = logic.monitorsList.find(m => m.name === monName);
        const modeStr = mon ? (mon.dimensions + "@" + mon.framerate) : "preferred";
        const posStr = (mon && logic.monitorsList.length > 1 && mon.x !== undefined && mon.y !== undefined)
            ? (mon.x + "x" + mon.y) : "auto";
        let current = Config.getSetting("display", defaultDisplaySettings);
        if (!current.monitors) current.monitors = {};
        if (!current.monitors[monName]) current.monitors[monName] = {};
        current.monitors[monName].scale = sc;
        current.monitors[monName].mode = modeStr;
        current.monitors[monName].position = posStr;
        Config.setSetting("display", current);
        logic.displaySettings = JSON.parse(JSON.stringify(current));
        // Update local monitorsList optimistically so the UI never snaps back while Hyprland applies the scale
        logic.monitorsList = logic.monitorsList.map(m => m.name === monName ? Object.assign({}, m, { scale: sc }) : m);
        logic.scaleCommitted(monName);
        logic.writeHyprMonitors(current);
        logic.applyMonitorScale(monName, sc);
        reloadMonitorsDebounceTimer.restart();
    }
    function scalesForMonitor(m) {
        if (!m) return [1.0];
        const dims = m.dimensions ? String(m.dimensions).split("x") : [];
        const w = parseInt(dims[0]) || 0, h = parseInt(dims[1]) || 0;
        const list = validScalesForResolution(w, h).slice();
        const cur = m.scale !== undefined ? Math.round(Number(m.scale) * 1000) / 1000 : 1.0;
        if (cur >= 0.5 && cur <= 3.0 && !list.some(v => Math.abs(v - cur) < 0.001)) {
            list.push(cur);
            list.sort((a, b) => a - b);
        }
        return list;
    }

    property var defaultDisplaySettings: ({
        "monitors": {}
    })

    property var displaySettings: JSON.parse(JSON.stringify(Config.getSetting("display", defaultDisplaySettings)))
    property var monitorsList: []

    readonly property string compositor: {
        let de = (SystemInfo.desktopEnv || "").toLowerCase();
        if (de.indexOf("niri") !== -1) return "niri";
        if (de.indexOf("sway") !== -1) return "sway";
        return "hyprland";
    }

    property string pendingMonName: ""
    property real pendingMonTemp: 50

    property string pendingMonScaleName: ""
    property real pendingMonScaleVal: 1.0

    readonly property string detectedCity: {
        if (typeof Location !== "undefined" && Location.city && Location.city !== "Unknown") {
            return Location.city;
        }
        let genSet = Config.getSetting("general", {});
        if (genSet && genSet.location && genSet.location.city && genSet.location.city !== "Unknown") {
            return genSet.location.city;
        }
        return "";
    }

    readonly property real detectedLat: {
        if (typeof Location !== "undefined" && Location.latitude !== undefined && Location.latitude !== 0) {
            return Location.latitude;
        }
        let genSet = Config.getSetting("general", {});
        if (genSet && genSet.location && genSet.location.latitude !== undefined) {
            return Number(genSet.location.latitude);
        }
        return 0;
    }

    readonly property real detectedLon: {
        if (typeof Location !== "undefined" && Location.longitude !== undefined && Location.longitude !== 0) {
            return Location.longitude;
        }
        let genSet = Config.getSetting("general", {});
        if (genSet && genSet.location && genSet.location.longitude !== undefined) {
            return Number(genSet.location.longitude);
        }
        return 0;
    }

    readonly property bool is24Hour: {
        if (typeof DateTime !== "undefined") {
            if (typeof DateTime.is24Hour === "boolean") return DateTime.is24Hour;
            if (typeof DateTime.use24Hour === "boolean") return DateTime.use24Hour;
            if (typeof DateTime.clock24 === "boolean") return DateTime.clock24;
            if (typeof DateTime.clock24h === "boolean") return DateTime.clock24h;
            if (DateTime.timeOnly && typeof DateTime.timeOnly === "string") {
                return !/am|pm/i.test(DateTime.timeOnly);
            }
            if (DateTime.time && typeof DateTime.time === "string") {
                return !/am|pm/i.test(DateTime.time);
            }
        }
        let dtSet = Config.getSetting("datetime", {});
        if (typeof dtSet.clock24 === "boolean") return dtSet.clock24;
        if (typeof dtSet.clock24h === "boolean") return dtSet.clock24h;
        if (typeof dtSet.use24Hour === "boolean") return dtSet.use24Hour;
        if (typeof dtSet.is24Hour === "boolean") return dtSet.is24Hour;
        let genSet = Config.getSetting("general", {});
        if (typeof genSet.clock24 === "boolean") return genSet.clock24;
        if (typeof genSet.clock24h === "boolean") return genSet.clock24h;
        if (typeof genSet.use24Hour === "boolean") return genSet.use24Hour;
        if (typeof genSet.is24Hour === "boolean") return genSet.is24Hour;
        return true;
    }

    function formatTime(date) {
        if (!date || isNaN(date.getTime())) return "";
        let hours = date.getHours();
        let minutes = date.getMinutes();
        let minStr = minutes < 10 ? "0" + minutes : minutes.toString();
        if (logic.is24Hour) {
            let hrStr = hours < 10 ? "0" + hours : hours.toString();
            return hrStr + ":" + minStr;
        } else {
            let ampm = hours >= 12 ? "PM" : "AM";
            let h12 = hours % 12;
            if (h12 === 0) h12 = 12;
            return h12 + ":" + minStr + " " + ampm;
        }
    }

    function calculateSunTimes(lat, lon, date) {
        if (!date) date = new Date();
        let latNum = Number(lat) || 0;
        let lonNum = Number(lon) || 0;

        if (latNum === 0 && lonNum === 0) {
            let sr = new Date(date.getFullYear(), date.getMonth(), date.getDate(), 6, 0, 0);
            let ss = new Date(date.getFullYear(), date.getMonth(), date.getDate(), 19, 0, 0);
            return { sunrise: sr, sunset: ss };
        }

        let rad = Math.PI / 180.0;
        let deg = 180.0 / Math.PI;

        let year = date.getFullYear();
        let month = date.getMonth();
        let day = date.getDate();

        let noonUtc = Date.UTC(year, month, day, 12, 0, 0);
        let d = (noonUtc - 946728000000) / 86400000;

        let M = (357.529 + 0.98560028 * d) % 360;
        if (M < 0) M += 360;

        let L = (280.459 + 0.98564736 * d) % 360;
        if (L < 0) L += 360;

        let lambda = (L + 1.915 * Math.sin(M * rad) + 0.020 * Math.sin(2 * M * rad)) % 360;
        if (lambda < 0) lambda += 360;

        let eps = 23.439 - 0.00000036 * d;

        let sinDec = Math.sin(eps * rad) * Math.sin(lambda * rad);
        let cosDec = Math.sqrt(Math.max(0, 1 - sinDec * sinDec));

        let alt0 = -0.833 * rad;
        let latRad = latNum * rad;

        let cosH = (Math.sin(alt0) - Math.sin(latRad) * sinDec) / (Math.cos(latRad) * cosDec);
        if (cosH > 1 || cosH < -1) {
            return null;
        }

        let H0 = Math.acos(cosH) * deg;

        let RA = Math.atan2(Math.cos(eps * rad) * Math.sin(lambda * rad), Math.cos(lambda * rad)) * deg;
        RA = (RA % 360 + 360) % 360;

        let GMST = (280.46061837 + 360.98564736629 * d) % 360;
        if (GMST < 0) GMST += 360;

        let noonDiff = (RA - GMST - lonNum) % 360;
        if (noonDiff > 180) noonDiff -= 360;
        if (noonDiff < -180) noonDiff += 360;

        let solarNoonUtcHours = 12.0 + (noonDiff / 15.0);

        let sunriseUtcHours = solarNoonUtcHours - (H0 / 15.0);
        let sunsetUtcHours = solarNoonUtcHours + (H0 / 15.0);

        let sunriseDate = new Date(Date.UTC(year, month, day, 0, 0, 0) + Math.round(sunriseUtcHours * 3600 * 1000));
        let sunsetDate = new Date(Date.UTC(year, month, day, 0, 0, 0) + Math.round(sunsetUtcHours * 3600 * 1000));

        return { sunrise: sunriseDate, sunset: sunsetDate };
    }

    readonly property string scheduleDescription: {
        let city = logic.detectedCity;
        let lat = logic.detectedLat;
        let lon = logic.detectedLon;
        let sun = logic.calculateSunTimes(lat, lon, new Date());
        let timeRange = "";
        if (sun && sun.sunrise && sun.sunset) {
            timeRange = logic.formatTime(sun.sunrise) + " - " + logic.formatTime(sun.sunset);
        }
        let place = city ? city : "location";
        let target = timeRange !== "" ? (place + " (" + timeRange + ")") : place;
        return target;
    }

    function refreshDisplaySettings() {
        logic.displaySettings = JSON.parse(JSON.stringify(Config.getSetting("display", logic.defaultDisplaySettings)));
    }

    function validScalesForResolution(width, height) {
        if (!width || !height) return [1.0];

        let commonScales = [
            0.5, 0.6, 0.667, 0.75, 0.8, 0.9, 1.0, 1.1, 1.2, 1.25,
            1.333, 1.4, 1.5, 1.6, 1.667, 1.75, 1.8, 1.9, 2.0,
            2.25, 2.5, 2.667, 2.75, 3.0
        ];

        let candidates = [];
        let seen = {};

        function tryAddScale(s, requireInteger) {
            let sRounded = Math.round(s * 1000) / 1000;
            let key = sRounded.toFixed(3);
            if (seen[key]) return;

            if (requireInteger) {
                let lw = width / sRounded;
                let lh = height / sRounded;
                let epsilon = 0.001;
                if (Math.abs(lw - Math.round(lw)) >= epsilon || Math.abs(lh - Math.round(lh)) >= epsilon) {
                    return;
                }
            }

            seen[key] = true;
            candidates.push(sRounded);
        }

        for (let s = 0.50; s <= 3.00; s += 0.05) {
            tryAddScale(Math.round(s * 100) / 100, true);
        }

        for (let i = 0; i < commonScales.length; i++) {
            tryAddScale(commonScales[i], true);
        }

        candidates.sort((a, b) => a - b);
        return candidates.length > 0 ? candidates : [1.0];
    }

    function nearestValidScaleFromList(validList, target) {
        if (!validList || validList.length === 0) return 1.0;
        let best = validList[0];
        let bestDiff = Math.abs(validList[0] - target);
        for (let i = 1; i < validList.length; i++) {
            let diff = Math.abs(validList[i] - target);
            if (diff < bestDiff) {
                best = validList[i];
                bestDiff = diff;
            }
        }
        return best;
    }

    Process {
        id: monitorDetector
        running: false
        command: [
            "bash",
            "-c",
            logic.compositor === "niri"
                ? "niri msg -j outputs 2>/dev/null"
                : (logic.compositor === "sway"
                    ? "swaymsg -t get_outputs -r 2>/dev/null"
                    : "hyprctl monitors all -j 2>/dev/null || hyprctl monitors -j 2>/dev/null")
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let out = this.text;
                if (!out) return;
                let mList = [];
                try {
                    let data = JSON.parse(out.trim());
                    if (logic.compositor === "niri") {
                        let keys = Object.keys(data);
                        for (let i = 0; i < keys.length; i++) {
                            let k = keys[i];
                            let item = data[k];
                            let modeIdx = (item.current_mode !== undefined && item.current_mode !== null) ? item.current_mode : 0;
                            let modes = item.modes || [];
                            let m = modes[modeIdx] || modes[0] || {};
                            let w = m.width || 0;
                            let h = m.height || 0;
                            let rr = m.refresh_rate ? Math.round(m.refresh_rate / 1000) : 60;
                            let sc = item.scale !== undefined ? item.scale : 1.0;
                            let isOff = item.active === false || item.is_active === false || (modes.length > 0 && (item.current_mode === null || item.current_mode === undefined));
                            mList.push({
                                name: k,
                                dimensions: w + "x" + h,
                                framerate: rr.toString(),
                                scale: sc,
                                active: !isOff
                            });
                        }
                    } else if (logic.compositor === "sway") {
                        if (Array.isArray(data)) {
                            for (let i = 0; i < data.length; i++) {
                                let item = data[i];
                                let name = item.name || "";
                                let cm = item.current_mode || {};
                                let w = cm.width || item.rect?.width || 0;
                                let h = cm.height || item.rect?.height || 0;
                                let rr = cm.refresh ? Math.round(cm.refresh / 1000) : 60;
                                let sc = item.scale !== undefined ? item.scale : 1.0;
                                let isOff = item.active === false;
                                mList.push({
                                    name: name,
                                    dimensions: w + "x" + h,
                                    framerate: rr.toString(),
                                    scale: sc,
                                    x: item.x !== undefined ? item.x : 0,
                                    y: item.y !== undefined ? item.y : 0,
                                    active: !isOff
                                });
                            }
                        }
                    } else {
                        if (Array.isArray(data)) {
                            for (let i = 0; i < data.length; i++) {
                                let item = data[i];
                                let name = item.name || "";
                                let w = item.width || 0;
                                let h = item.height || 0;
                                let rr = item.refreshRate ? Math.round(item.refreshRate) : 60;
                                let sc = item.scale !== undefined ? item.scale : 1.0;
                                let isOff = item.disabled === true;
                                mList.push({
                                    name: name,
                                    dimensions: w + "x" + h,
                                    framerate: rr.toString(),
                                    scale: sc,
                                    x: item.x !== undefined ? item.x : 0,
                                    y: item.y !== undefined ? item.y : 0,
                                    active: !isOff
                                });
                            }
                        }
                    }
                } catch (e) {
                }
                if (mList.length > 0) {
                    logic.monitorsList = mList;
                    logic.refreshDisplaySettings();
                }
            }
        }
    }

    function reloadMonitors() {
        monitorDetector.running = false;
        monitorDetector.running = true;
    }

    function updateMonitorSetting(monName, key, value) {
        if (!monName) return;
        if (key === "enabled") {
            BlueLight.setEnabled(monName, value);
            logic.refreshDisplaySettings();
            return;
        }
        if (key === "auto") {
            BlueLight.setAuto(monName, value);
            logic.refreshDisplaySettings();
            return;
        }
        if (key === "temperature") {
            BlueLight.setTemperature(monName, value);
            logic.refreshDisplaySettings();
            return;
        }

        let current = Config.getSetting("display", defaultDisplaySettings);
        if (!current.monitors) current.monitors = {};
        if (!current.monitors[monName]) current.monitors[monName] = {};

        current.monitors[monName][key] = value;
        Config.setSetting("display", current);
        logic.displaySettings = JSON.parse(JSON.stringify(current));
    }

    function applyMonitorPower(monName, enabled) {
        if (!monName) return;
        if (logic.compositor === "niri") {
            Quickshell.execDetached(["bash", "-c", 'niri msg output "$1" "$2"', "_", monName, enabled ? "on" : "off"]);
        } else if (logic.compositor === "sway") {
            Quickshell.execDetached(["bash", "-c", 'swaymsg output "$1" "$2"', "_", monName, enabled ? "enable" : "disable"]);
        } else {
            let mon = logic.monitorsList.find(m => m.name === monName);
            let modeStr = mon ? (mon.dimensions + "@" + mon.framerate) : "preferred";
            let scaleVal = mon ? mon.scale : 1.0;
            if (enabled) {
                let luaCmd =
                    'hl.monitor({' +
                    ' output = "' + monName + '",' +
                    ' mode = "' + modeStr + '",' +
                    ' position = "auto",' +
                    ' scale = ' + scaleVal.toString() + ',' +
                    ' disabled = false' +
                    ' })';
                Quickshell.execDetached(["bash", "-c", "hyprctl eval '" + luaCmd + "'"]);
            } else {
                let luaCmd =
                    'hl.monitor({ output = "' + monName + '", disabled = true })';
                Quickshell.execDetached(["bash", "-c", "hyprctl eval '" + luaCmd + "'"]);
            }
        }
    }

    function writeHyprMonitors(displayConf) {
        if (logic.compositor !== "hyprland") return;
        const mons = (displayConf && displayConf.monitors) ? displayConf.monitors : {};
        const entries = [];
        for (const name of Object.keys(mons).sort()) {
            const cfg = mons[name];
            if (!cfg || cfg.scale === undefined || cfg.scale === null) continue;
            const sc = Number(cfg.scale);
            if (isNaN(sc) || sc < 0.5 || sc > 3.0) continue;
            const live = logic.monitorsList.find(m => m.name === name);
            const mode = cfg.mode || (live ? (live.dimensions + "@" + live.framerate) : "preferred");
            const pos = cfg.position || (live && logic.monitorsList.length > 1 && live.x !== undefined && live.y !== undefined
                ? (live.x + "x" + live.y) : "auto");
            entries.push({ output: name, mode: mode, position: pos, scale: sc });
        }
        Quickshell.execDetached(["python3", "-c",
            "import json, pathlib, sys\n" +
            "entries = json.loads(sys.argv[1])\n" +
            "p = pathlib.Path.home() / '.config' / 'anserin' / 'hyprland' / 'monitors.lua'\n" +
            "lines = [\n" +
            "    '-- Written by Anserin (Control -> Display -> General): monitor scale overrides.',\n" +
            "    '-- Your own hyprland.lua is unchanged; changes here are replaced.'\n" +
            "]\n" +
            "for e in entries:\n" +
            "    lines.append('hl.monitor({ output = %s, mode = %s, position = %s, scale = %s })' % (\n" +
            "        json.dumps(e['output']), json.dumps(e['mode']), json.dumps(e['position']), e['scale']))\n" +
            "text = '\\n'.join(lines) + '\\n'\n" +
            "p.parent.mkdir(parents=True, exist_ok=True)\n" +
            "tmp = p.with_name(p.name + '.tmp')\n" +
            "tmp.write_text(text)\n" +
            "tmp.replace(p)\n",
            JSON.stringify(entries)
        ]);
    }

    function applyMonitorScale(monName, scaleVal) {
        if (!monName || !scaleVal) return;
        if (logic.compositor === "niri") {
            Quickshell.execDetached(["bash", "-c", 'niri msg output "$1" scale "$2"', "_", monName, scaleVal.toString()]);
        } else if (logic.compositor === "sway") {
            Quickshell.execDetached(["bash", "-c", 'swaymsg output "$1" scale "$2"', "_", monName, scaleVal.toString()]);
        } else {
            let mon = logic.monitorsList.find(m => m.name === monName);
            let modeStr = mon ? (mon.dimensions + "@" + mon.framerate) : "preferred";
            let posStr = (mon && logic.monitorsList.length > 1 && mon.x !== undefined && mon.y !== undefined)
                ? (mon.x + "x" + mon.y) : "auto";
            let luaCmd = 'hl.monitor({ output = ' + JSON.stringify(monName) + ', mode = ' + JSON.stringify(modeStr) + ', position = ' + JSON.stringify(posStr) + ', scale = ' + scaleVal.toString() + ' })';
            Quickshell.execDetached(["bash", "-c", 'hyprctl eval "$1" || hyprctl keyword monitor "$2,$3,$4,$5"', "_", luaCmd, monName, modeStr, posStr, scaleVal.toString()]);
        }
    }

    function updateMonitorSettingDebounced(monName, tempVal) {
        pendingMonName = monName;
        pendingMonTemp = tempVal;
        tempDebounceTimer.restart();
    }

    function flushMonitorSetting(monName) {
        tempDebounceTimer.stop();
        if (pendingMonName === monName) {
            let name = pendingMonName;
            let val = pendingMonTemp;
            pendingMonName = "";
            BlueLight.setTemperature(name, val);
            logic.refreshDisplaySettings();
        }
    }

    Timer {
        id: tempDebounceTimer
        interval: 100
        repeat: false
        onTriggered: {
            if (logic.pendingMonName !== "") {
                let name = logic.pendingMonName;
                let val = logic.pendingMonTemp;
                logic.pendingMonName = "";
                BlueLight.setTemperature(name, val);
                logic.refreshDisplaySettings();
            }
        }
    }

    Timer {
        id: scaleDebounceTimer
        interval: 1000
        repeat: false
        onTriggered: {
            if (logic.pendingMonScaleName !== "") {
                const monName = logic.pendingMonScaleName;
                const scaleVal = logic.pendingMonScaleVal;
                logic.pendingMonScaleName = "";
                logic.commitScale(monName, scaleVal);
            }
        }
    }

    Timer {
        id: reloadMonitorsDebounceTimer
        interval: 220
        repeat: false
        onTriggered: logic.reloadMonitors()
    }

    Component.onCompleted: {
        logic.refreshDisplaySettings();
        if (shown) {
            reloadMonitorsDebounceTimer.restart();
        }
    }

    onShownChanged: {
        if (shown) {
            logic.refreshDisplaySettings();
            reloadMonitorsDebounceTimer.restart();
        } else {
            reloadMonitorsDebounceTimer.stop();
        }
    }

    Connections {
        target: rootObj
        function onVisibleChanged() {
            if (rootObj && rootObj.visible && logic.shown) {
                logic.refreshDisplaySettings();
                logic.reloadMonitors();
            }
        }
        function onCurrentTabChanged() {
            if (rootObj && rootObj.currentTab === logic.tabIndex) {
                logic.refreshDisplaySettings();
                logic.reloadMonitors();
            }
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            logic.refreshDisplaySettings();
            logic.reloadMonitors();
        }
    }

    Connections {
        target: Config
        function onSettingsLoaded() {
            logic.refreshDisplaySettings();
        }
    }

    Connections {
        target: typeof Location !== "undefined" ? Location : null
        function onLocationUpdated() {
            logic.refreshDisplaySettings();
        }
    }

    Connections {
        target: typeof BlueLight !== "undefined" ? BlueLight : null
        ignoreUnknownSignals: true
        function onSettingsChanged() {
            logic.refreshDisplaySettings();
        }
    }
}
