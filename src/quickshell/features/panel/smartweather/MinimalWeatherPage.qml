import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../../"
import "../../../ui/expressive"
import ".."
import "."

// Weather style Minimal ("minimal"), drawn at 625 x 537 and scaled into the panel. This file holds the page's state
// and lays out its two scenes:
// - the ground: the sky over the mountains for now (MinimalWeatherHero) and under it either the month calendar with
//   the picked day's events, or the three Atmosphere cards (MinimalWeatherGround);
// - space: a click on the sky flies up to the Earth over the user's place (the same MinimalWeatherHero), with five
//   hours and the next five days under it (MinimalWeatherSpace); a click on the Earth comes back down. The hour and
//   day picked up there are only for looking: every scene change, and every opening of the panel, starts on now.
// The flight (ascentT 0 -> 1, 1050 ms): the camera lifts off, the mountains sink away, the sky grows a little taller,
// the cards under it slide out to the left while the hours and days slide in from the right. No sound.
// Two soft glows drift slowly behind the whole card (colour of the hour by day, accent at night).
// The Edit module drives the same page through testHour, testCondition, testWind, inSpace and groundView.
Item {
    id: wrap

    property bool running: true
    property bool frameless: false
    property real cornerRadius: 22
    // the Edit module's test values (preview only): the hour (< 0 = live), the weather ("" = real), the wind (< 0 = real)
    property real testHour: -1
    property string testCondition: ""
    property real testWind: -1
    readonly property bool showArc: Config.getSetting("panel.minimalWeather.arc", true) !== false

    readonly property real sx: width > 0 ? width / 625.0 : 1.0
    readonly property real sy: height > 0 ? height / 537.0 : 1.0

    // ---------- the two scenes ----------
    property bool inSpace: false
    property int groundView: 0              // under the sky: 0 = calendar and events, 1 = Atmosphere
    property real ascentT: inSpace ? 1.0 : 0.0
    Behavior on ascentT { NumberAnimation { duration: 1050; easing.type: Easing.InOutCubic } }

    function toggleSpace() { inSpace = !inSpace; }
    function goSpace() { inSpace = true; }
    function goGround() { inSpace = false; }
    function setGroundView(v) {
        if (groundView === v) return;
        Sounds.playSfx("reusables/clickbutton/click.wav", 0.6);
        groundView = v;
    }
    function animateWeatherTransition() { hero.animateWeatherTransition(); }

    // the picked hour and day: back on now at every scene change and when the panel closes
    function resetPick() { selectedDayIdx = 0; selectedHourIdx = nowSlot; followNow = true; }
    onInSpaceChanged: resetPick()
    onRunningChanged: if (!running) resetPick()
    // while the pick sits on now, it follows now to the next slot (the clock, or the Edit module's hour)
    property bool followNow: true
    onSelectedHourIdxChanged: followNow = selectedDayIdx === 0 && selectedHourIdx === nowSlot
    onSelectedDayIdxChanged: followNow = selectedDayIdx === 0 && selectedHourIdx === nowSlot
    onNowSlotChanged: if (followNow && selectedDayIdx === 0) selectedHourIdx = nowSlot

    // the day card's event name or time has focus (the panel stays open meanwhile)
    readonly property bool typing: !inSpace && groundView === 0 && !!ground.eventsCard && ground.eventsCard.typing

    // ---------- colours ----------
    readonly property bool isLight: ThemeBackend.isLightTheme
    readonly property bool glass: ThemeBackend.liquidGlass
    function readableTint(c) {
        if (!c) return "#81d3dd";
        const lum = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
        if (!isLight && lum < 0.34) return Qt.lighter(c, 1.55);
        if (isLight && lum > 0.68) return Qt.darker(c, 1.45);
        return c;
    }
    readonly property color cAccent: readableTint(ThemeBackend.mauve)
    readonly property color cAccent2: isLight ? Qt.darker(cAccent, 1.25) : Qt.lighter(cAccent, 1.25)
    readonly property color cAccentCont: Qt.rgba(cAccent.r, cAccent.g, cAccent.b, isLight ? 0.18 : 0.22)
    readonly property color cCard: glass
        ? Qt.rgba(ThemeBackend.surface0.r, ThemeBackend.surface0.g, ThemeBackend.surface0.b, isLight ? 0.54 : 0.42)
        : Qt.rgba(ThemeBackend.surface0.r, ThemeBackend.surface0.g, ThemeBackend.surface0.b, isLight ? 0.82 : 0.76)
    readonly property color cSurf1: ThemeBackend.surface1
    readonly property color cOutline: Qt.rgba(ThemeBackend.surface2.r, ThemeBackend.surface2.g, ThemeBackend.surface2.b, isLight ? 0.60 : 0.45)
    readonly property color onAccent: (0.2126 * cAccent.r + 0.7152 * cAccent.g + 0.0722 * cAccent.b) > 0.52 ? "#0b0e14" : "#ffffff"

    // ---------- time and calendar ----------
    property var nowDate: new Date()
    Timer { interval: 30000; running: wrap.running && wrap.visible; repeat: true; triggeredOnStart: true; onTriggered: wrap.nowDate = new Date() }
    readonly property real liveHour: nowDate.getHours() + nowDate.getMinutes() / 60.0
    readonly property real skyHour: testHour >= 0 ? testHour : liveHour
    property int viewMonth: nowDate.getMonth()
    property int viewYear: nowDate.getFullYear()
    property int selectedCalDay: nowDate.getDate()
    readonly property var monthNames: ["January","February","March","April","May","June","July","August","September","October","November","December"]
    readonly property var dayNames: ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]
    readonly property int daysInMonth: new Date(viewYear, viewMonth + 1, 0).getDate()
    readonly property int firstWeekday: new Date(viewYear, viewMonth, 1).getDay()

    // ---------- the forecast (space) ----------
    property int selectedDayIdx: 0
    property int selectedHourIdx: nowSlot
    readonly property var forecastList: SmartWeatherData.forecast || []
    readonly property var todayObj: forecastList.length > 0 ? forecastList[0] : null
    readonly property var dayObj: forecastList.length > 0 ? (forecastList[Math.min(selectedDayIdx, forecastList.length - 1)] || forecastList[0]) : null
    // today: the 5 slots start at the one holding now (so space opens on now, not 00:00)
    readonly property var rawHourly: (dayObj && dayObj.hourly && dayObj.hourly.length > 0) ? dayObj.hourly : []
    readonly property int nowRawSlot: {
        if (selectedDayIdx !== 0) return 0;
        let idx = 0;
        for (let i = 0; i < rawHourly.length; i++)
            if (SmartWeatherData.parseHourFloat(rawHourly[i].time, -1) <= skyHour) idx = i;
        return idx;
    }
    readonly property int hourStart: rawHourly.length >= 5 ? Math.max(0, Math.min(nowRawSlot, rawHourly.length - 5)) : 0
    readonly property int nowSlot: rawHourly.length >= 5 ? nowRawSlot - hourStart : 0
    readonly property var hourlyList: rawHourly.length >= 5 ? rawHourly.slice(hourStart, hourStart + 5) : []
    readonly property var activeHourItem: hourlyList.length > 0 ? hourlyList[Math.min(selectedHourIdx, hourlyList.length - 1)] : null
    readonly property real forecastHour: SmartWeatherData.parseHourFloat(activeHourItem ? activeHourItem.time : "", skyHour)
    readonly property bool atPresent: selectedDayIdx === 0 && selectedHourIdx === nowSlot
    // the moment space shows: now (the Edit module's hour when set), or the picked day at the picked hour
    readonly property var forecastWhen: {
        const h = atPresent ? skyHour : forecastHour;
        return new Date(nowDate.getFullYear(), nowDate.getMonth(), nowDate.getDate() + selectedDayIdx,
                        Math.floor(h), Math.round((h - Math.floor(h)) * 60));
    }
    readonly property real forecastYaw: {
        const h = forecastWhen.getHours() + forecastWhen.getMinutes() / 60;
        if (h >= 7.0 && h <= 16.0) return -0.96 + ((h - 7.0) / 9.0) * 0.20;
        if (h > 16.0 && h < 20.0) return -0.76 + ((h - 16.0) / 4.0) * 1.72;
        if (h >= 20.0 || h < 5.0) return 0.96;
        return 0.96 - ((h - 5.0) / 2.0) * 1.92;
    }

    // ---------- the weather now (the ground) ----------
    readonly property string activeCondition: {
        if (testCondition !== "") return testCondition;
        if (SmartWeatherData.hasLiveData) return SmartWeatherData.conditionFromCode(SmartWeatherData.currentCode, todayObj ? todayObj.icon : "");
        return "clear";
    }
    readonly property string activeConditionDesc: testCondition !== ""
        ? SmartWeatherData.conditionLabel(testCondition)
        : (todayObj && todayObj.desc ? todayObj.desc : SmartWeatherData.conditionLabel(activeCondition))
    readonly property real activeWind: testWind >= 0 ? testWind : (todayObj ? Number(todayObj.wind || 0) : 0)
    readonly property real curTemp: SmartWeatherData.hasLiveData ? SmartWeatherData.currentTemp : (todayObj ? todayObj.max : 0)
    readonly property real curFeels: todayObj ? todayObj.feels_like : curTemp
    readonly property int curHum: todayObj ? Math.round(todayObj.humidity) : 0
    readonly property real curWind: activeWind
    readonly property real curWindDir: todayObj && todayObj.windDir !== undefined ? todayObj.windDir : -1
    readonly property int curPop: (testCondition === "rain" || testCondition === "storm") ? 88 : (todayObj ? Math.round(todayObj.pop || 0) : 0)
    readonly property string cityLabel: SmartWeatherData.cityName || "Local Weather"
    readonly property real locLat: (Location.latitude !== undefined && !isNaN(Number(Location.latitude))) ? Number(Location.latitude) : 13.75
    readonly property real locLon: (Location.longitude !== undefined && !isNaN(Number(Location.longitude))) ? Number(Location.longitude) : 100.50
    readonly property real minWeekTemp: { let m = 99; for (let i = 0; i < forecastList.length; i++) m = Math.min(m, Number(forecastList[i].min)); return m < 90 ? m : 20; }
    readonly property real maxWeekTemp: { let m = -99; for (let i = 0; i < forecastList.length; i++) m = Math.max(m, Number(forecastList[i].max)); return m > -90 ? m : 35; }

    // the glows' drift and the Earth's clock in space (only while shown)
    property real orbitTime: 0.7
    property real orbitClock: 0.0
    FrameAnimation {
        running: wrap.visible && wrap.running
        onTriggered: {
            const dt = Math.min(0.033, Math.max(0.004, frameTime));
            wrap.orbitTime += dt * 0.16;
            if (wrap.ascentT > 0.05) wrap.orbitClock += dt;
        }
    }
    readonly property color skyMoodColor: {
        const h = ((skyHour % 24) + 24) % 24;
        if (activeCondition === "rain" || activeCondition === "storm") return Qt.tint(wrap.cAccent, Qt.rgba(0.32, 0.44, 0.62, 0.55));
        if ((h >= 5.2 && h <= 7.2) || (h >= 17.0 && h <= 19.0)) return "#f2a46d";
        if (h > 7.2 && h < 17.0) return wrap.cAccent;
        return Qt.tint(wrap.cAccent, Qt.rgba(0.28, 0.42, 0.82, 0.45));
    }

    // 625 x 537 design canvas scaled into the panel
    Rectangle {
        id: root
        width: 625
        height: 537
        transform: Scale { xScale: wrap.sx; yScale: wrap.sy }
        radius: wrap.frameless ? 0 : wrap.cornerRadius
        color: wrap.frameless
            ? "transparent"
            : (wrap.glass
                ? Qt.rgba(ThemeBackend.base.r, ThemeBackend.base.g, ThemeBackend.base.b, wrap.isLight ? 0.58 : 0.46)
                : ThemeBackend.base)
        border.width: wrap.frameless ? 0 : 1
        border.color: wrap.cOutline
        clip: !wrap.frameless

        // ---- two soft glows drifting behind the cards ----
        Rectangle { id: glowMask; anchors.fill: parent; radius: root.radius; visible: false; layer.enabled: !wrap.frameless }
        Item {
            anchors.fill: parent
            visible: !wrap.frameless
            layer.enabled: visible
            layer.effect: MultiEffect { maskEnabled: true; maskSource: glowMask }
            Item {
                id: glowSrc
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Rectangle {
                    width: 340; height: 340; radius: 170
                    x: parent.width * 0.5 - 170 + Math.cos(wrap.orbitTime) * 145
                    y: parent.height * 0.36 - 170 + Math.sin(wrap.orbitTime * 0.79) * 85
                    color: wrap.skyMoodColor
                    Behavior on color { ColorAnimation { duration: 700 } }
                    opacity: wrap.isLight ? 0.14 : 0.12
                }
                Rectangle {
                    width: 360; height: 360; radius: 180
                    x: parent.width * 0.5 - 180 - Math.sin(wrap.orbitTime * 0.61 + 2.1) * 150
                    y: parent.height * 0.68 - 180 + Math.cos(wrap.orbitTime * 0.83 + 1.0) * 90
                    color: wrap.cAccent
                    opacity: wrap.isLight ? 0.12 : 0.10
                }
            }
            MultiEffect {
                anchors.fill: parent
                source: glowSrc
                blurEnabled: true
                blur: 1.0
                blurMax: 64
                autoPaddingEnabled: false
                opacity: wrap.glass ? 0.65 : 1.0
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            // the sky: 214 high on the ground, a little taller in space
            MinimalWeatherHero {
                id: hero
                page: wrap
                ascentT: wrap.ascentT
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(214 + wrap.ascentT * 38)
                Layout.maximumHeight: Layout.preferredHeight
                onToggleSpace: wrap.toggleSpace()
                onSwitchGroundView: (idx) => wrap.setGroundView(idx)
            }

            // under the sky: the ground cards leave to the left as the space cards come in from the right
            Item {
                id: deck
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                readonly property real shiftX: wrap.ascentT * (width + 18)

                MinimalWeatherGround {
                    id: ground
                    page: wrap
                    x: -deck.shiftX
                    width: deck.width
                    height: deck.height
                    visible: wrap.ascentT < 0.995
                    opacity: Math.max(0.0, 1.0 - wrap.ascentT * 1.25)
                }
                MinimalWeatherSpace {
                    page: wrap
                    x: (deck.width + 18) - deck.shiftX
                    width: deck.width
                    height: deck.height
                    visible: wrap.ascentT > 0.005
                    opacity: Math.max(0.0, Math.min(1.0, (wrap.ascentT - 0.12) / 0.75))
                }
            }
        }
    }
}
