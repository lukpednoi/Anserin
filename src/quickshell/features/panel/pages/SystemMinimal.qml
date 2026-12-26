import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../../"
import "../../../ui/expressive"
import "."

// System page, style Minimal ("minimal"), drawn at 625 x 537 and scaled into the panel (and Edit module's preview).
// Top: uptime and the power profile (saver / balanced / performance). Then two columns. Left: the CPU card, a row of
// pistons, one per core, rising and falling with each core's load over a field that warms with load and heat
// (SystemMinimalCpu), and under it the busiest processes by CPU or RAM (SystemMinimalProcs). Right: memory, processor
// and graphics (the handle on the processes card slides this card down to show the top eight: SystemMinimalVault),
// and under it disk, network and battery (SystemMinimalFooter). Two soft glows drift behind the cards. Everything
// that moves runs only while the page is shown, and not at all in Edit module's preview.
Item {
    id: wrap

    property var feed: null
    property bool preview: false
    property bool frameless: false

    readonly property real sx: width > 0 ? width / 625.0 : 1.0
    readonly property real sy: height > 0 ? height / 537.0 : 1.0

    readonly property bool isLight: ThemeBackend.isLightTheme
    readonly property bool glass: ThemeBackend.liquidGlass
    function readableTint(c) {
        if (!c) return "#81d3dd";
        const lum = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
        if (!isLight && lum < 0.34) return Qt.lighter(c, 1.55);
        if (isLight && lum > 0.68) return Qt.darker(c, 1.45);
        return c;
    }

    readonly property color cAccent:  readableTint(ThemeBackend.mauve)
    readonly property color cAccent2: isLight ? Qt.darker(cAccent, 1.28) : Qt.lighter(cAccent, 1.28)
    readonly property color cPeach:   readableTint(ThemeBackend.peach)
    readonly property color cRed:     readableTint(ThemeBackend.red)
    readonly property color cAccentCont: Qt.rgba(cAccent.r, cAccent.g, cAccent.b, isLight ? 0.18 : 0.24)
    readonly property color cCard: glass
        ? Qt.rgba(ThemeBackend.surface0.r, ThemeBackend.surface0.g, ThemeBackend.surface0.b, isLight ? 0.54 : 0.42)
        : Qt.rgba(ThemeBackend.surface0.r, ThemeBackend.surface0.g, ThemeBackend.surface0.b, isLight ? 0.80 : 0.72)
    readonly property color cSurf1: ThemeBackend.surface1
    readonly property color cSurf2: ThemeBackend.surface2
    readonly property color cOutline: Qt.rgba(ThemeBackend.surface2.r, ThemeBackend.surface2.g, ThemeBackend.surface2.b, isLight ? 0.55 : 0.38)
    readonly property color cHero: glass
        ? Qt.rgba(ThemeBackend.surface1.r, ThemeBackend.surface1.g, ThemeBackend.surface1.b, isLight ? 0.66 : 0.52)
        : Qt.rgba(ThemeBackend.surface1.r, ThemeBackend.surface1.g, ThemeBackend.surface1.b, isLight ? 0.86 : 0.82)
    readonly property color cHeroEdge: Qt.rgba(cAccent.r, cAccent.g, cAccent.b, isLight ? 0.52 : 0.48)

    // Live telemetry bindings (fallback to raw SysData on frame 1 before SystemFeed's 1s Behavior ticks)
    readonly property var f: wrap.feed
    readonly property real cpuVal: Math.max(0.02, Math.min(1.0, (f ? (f.cpu > 0 ? f.cpu : SysData.cpu) : 24) / 100.0))
    readonly property real ramVal: Math.max(0.02, Math.min(1.0, (f ? (f.ram > 0 ? f.ram : SysData.ramPercent) : 44) / 100.0))
    readonly property real gpuVal: Math.max(0.02, Math.min(1.0, (f ? f.gpuPct : 14) / 100.0))
    readonly property real diskVal: Math.max(0.02, Math.min(1.0, (f ? f.activeDiskPct : 52) / 100.0))
    readonly property int cpuTemp: f ? Math.round(f.temp) : 46
    readonly property real cpuGhz: (f && f.cpuGhz > 0) ? f.cpuGhz : 2.40
    readonly property int gpuTemp: f ? f.gpuTemp : 42
    readonly property int batPct: f ? f.batPct : 100
    readonly property real thermalNorm: Math.max(0.0, Math.min(1.0, (cpuTemp - 55.0) / 30.0))

    readonly property int perfProfile: {
        if (!f) return 1;
        const p = String(f.powerProfile || "").toLowerCase();
        if (p.indexOf("saver") >= 0 || p.indexOf("eco") >= 0) return 0;
        if (p.indexOf("perf") >= 0) return 2;
        return 1;
    }

    property int procSort: 0
    property bool procsExpanded: false
    property real doorProg: procsExpanded ? 1.0 : 0.0
    Behavior on doorProg { SpringAnimation { spring: 5.8; damping: 0.62; epsilon: 0.002 } }

    property real animCpu: cpuVal
    property real animRam: ramVal
    property real animGpu: gpuVal
    Behavior on animCpu { SpringAnimation { spring: 5.2; damping: 0.68 } }
    Behavior on animRam { SpringAnimation { spring: 5.2; damping: 0.68 } }
    Behavior on animGpu { SpringAnimation { spring: 5.2; damping: 0.68 } }

    property var coreShown: [0.34, 0.24, 0.42, 0.22, 0.30, 0.19, 0.36, 0.17]
    property real vfxT: 0
    property real orbitTime: 0.5
    property real netPhaseDown: 0
    property real netPhaseUp: 0

    readonly property var procItems: {
        if (!f) return [];
        const src = (procSort === 1 ? f.topMemProcs : f.topCpuProcs) || [];
        return src.slice(0, 8);
    }

    function parseProcMetric(p) {
        if (!p) return 0.1;
        const s = String(p.val || "0").trim();
        const num = parseFloat(s) || 0;
        if (procSort === 1) {
            if (s.toUpperCase().indexOf("G") >= 0) return Math.min(1.0, (num * 1024) / 2400.0);
            return Math.min(1.0, num / 2400.0);
        }
        return Math.min(1.0, num / 28.0);
    }

    // one frame loop for everything that moves (stopped while hidden and in the preview)
    FrameAnimation {
        running: wrap.visible && !wrap.preview
        onTriggered: {
            const dt = Math.min(0.033, Math.max(0.004, frameTime));
            wrap.vfxT += dt;
            wrap.orbitTime += dt * (0.18 + wrap.cpuVal * 0.22);

            const s = wrap.coreShown.slice();
            const rawCores = (wrap.f && wrap.f.pCores && wrap.f.pCores.length > 0)
                ? wrap.f.pCores.concat(wrap.f.eCores || [])
                : [];
            for (let i = 0; i < 8; i++) {
                const base = rawCores.length > 0
                    ? Math.max(0.08, Math.min(0.95, Number(rawCores[i % rawCores.length] || 0) / 100.0))
                    : Math.max(0.08, Math.min(0.95, wrap.cpuVal + Math.sin(i * 1.4) * 0.10));
                const rpm = 3.2 + base * 7.5;
                const strokeOsc = Math.sin(wrap.vfxT * rpm + i * 1.15) * (0.05 + base * 0.08);
                const goal = Math.max(0.06, Math.min(0.96, base + strokeOsc));
                s[i] += (goal - s[i]) * Math.min(1.0, dt * 11.0);
            }
            wrap.coreShown = s;

            wrap.netPhaseDown = (wrap.netPhaseDown + dt * 0.36) % 1.0;
            wrap.netPhaseUp   = (wrap.netPhaseUp   + dt * 0.24) % 1.0;
        }
    }

    Rectangle {
        id: root
        width: 625
        height: 537
        transform: Scale { xScale: wrap.sx; yScale: wrap.sy }
        radius: wrap.frameless ? 0 : Math.min(ThemeBackend.clampedBorderRadius, 22)
        color: wrap.frameless
            ? "transparent"
            : (wrap.glass
                ? Qt.rgba(ThemeBackend.base.r, ThemeBackend.base.g, ThemeBackend.base.b, wrap.isLight ? 0.58 : 0.46)
                : ThemeBackend.base)
        border.width: wrap.frameless ? 0 : 1
        border.color: wrap.cOutline
        clip: !wrap.frameless

        // ── WHISPER-SOFT ENDLESS AMBIENT TELEMETRY ORBS ──
        Rectangle { id: sClipMask; anchors.fill: parent; radius: root.radius; visible: false; layer.enabled: !wrap.frameless }
        Item {
            anchors.fill: parent
            visible: !wrap.frameless
            layer.enabled: visible
            layer.effect: MultiEffect { maskEnabled: true; maskSource: sClipMask }

            Item {
                id: sOrbsSrc
                anchors.fill: parent
                visible: false
                layer.enabled: true

                Rectangle {
                    width: 340; height: 340; radius: 170
                    x: parent.width * 0.35 - 170 + Math.cos(wrap.orbitTime) * 110
                    y: parent.height * 0.36 - 170 + Math.sin(wrap.orbitTime * 0.73) * 80
                    color: wrap.thermalNorm > 0.35 ? wrap.cPeach : wrap.cAccent
                    Behavior on color { ColorAnimation { duration: 600 } }
                    opacity: wrap.isLight ? 0.16 : 0.14
                }
                Rectangle {
                    width: 360; height: 360; radius: 180
                    x: parent.width * 0.68 - 180 + Math.sin(wrap.orbitTime * 0.61 + 2.0) * -120
                    y: parent.height * 0.70 - 180 + Math.cos(wrap.orbitTime * 0.85 + 0.9) * 85
                    color: wrap.cAccent2
                    opacity: wrap.isLight ? 0.13 : 0.11
                }
            }
            MultiEffect {
                anchors.fill: parent
                source: sOrbsSrc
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
            spacing: 9

            // ── 1. HEADER STRIP (26px) ──
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                Layout.maximumHeight: 26
                spacing: 8

                // Live breathing telemetry indicator dot
                Item {
                    width: 12; height: 12
                    Rectangle {
                        anchors.centerIn: parent
                        width: 12; height: 12; radius: 6
                        color: Qt.alpha(wrap.cAccent, 0.22 + 0.16 * Math.sin(wrap.vfxT * 2.4))
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 6; height: 6; radius: 3
                        color: wrap.cAccent
                    }
                }

                Text {
                    text: (wrap.f && wrap.f.uptimeText) ? ("Up " + wrap.f.uptimeText) : "System"
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: ThemeBackend.text
                }

                Item { Layout.fillWidth: true }

                // Power Profile Switcher
                Rectangle {
                    height: 26; width: 108; radius: 13
                    color: wrap.cCard
                    border.width: 1; border.color: wrap.cOutline

                    Rectangle {
                        y: 2; width: (parent.width - 4) / 3; height: parent.height - 4; radius: 11
                        x: 2 + wrap.perfProfile * width
                        Behavior on x { SpringAnimation { spring: ExMotion.qtSpring("spatialFast"); damping: ExMotion.qtDamping("spatialFast") } }
                        color: wrap.cAccentCont
                        border.width: 1; border.color: Qt.alpha(wrap.cAccent, 0.45)
                    }

                    Row {
                        anchors.fill: parent; anchors.margins: 2
                        Repeater {
                            model: ["󰌪", "󰾅", "󱐋"]
                            Item {
                                required property string modelData
                                required property int index
                                width: parent.width / 3; height: parent.height
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData
                                    font.family: ThemeBackend.iconFont
                                    font.pixelSize: 13
                                    color: wrap.perfProfile === index ? wrap.cAccent : ThemeBackend.subtext1
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Sounds.playSfx("reusables/clickbutton/click.wav", 0.7);
                                        if (wrap.f) wrap.f.setPowerProfile(index);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── 2. TWO-COLUMN MAIN BODY ──
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // LEFT COLUMN (344px): Tall 8-Piston CPU Engine Hero + Top Processes
                ColumnLayout {
                    Layout.preferredWidth: 344
                    Layout.maximumWidth: 344
                    Layout.fillHeight: true
                    spacing: 9

                    SystemMinimalCpu {
                        sys: wrap
                        Layout.fillWidth: true
                        Layout.preferredHeight: 256
                    }
                    SystemMinimalProcs {
                        sys: wrap
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    }
                }

                // RIGHT COLUMN: hardware (the top eight behind it) | disk, network, battery
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 9

                    SystemMinimalVault {
                        sys: wrap
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    }
                    SystemMinimalFooter {
                        sys: wrap
                        Layout.fillWidth: true
                        Layout.preferredHeight: 176
                        Layout.maximumHeight: 176
                    }
                }
            }
        }
    }
}
