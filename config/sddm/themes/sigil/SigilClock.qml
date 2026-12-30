import QtQuick

// Celestial Living Digits Clock — always-on HH:MM:SS, Starlight Roll digits,
// orbiting twin-star colons, constellation cradle arc, crisp date, ZERO hover glow.
Item {
    id: clockRoot
    property real uiScale: 1.0
    property real time: 0.0
    property real anserinMix: 1.0
    property color accentColor: "#cba6f7"
    property color secondaryColor: "#94e2d5"
    property string uiFont: "sans-serif"
    property string monoFont: "monospace"

    signal sparkRequested(real stageX, real stageY)

    property string h1: "0"
    property string h2: "0"
    property string m1: "0"
    property string m2: "0"
    property string s1: "0"
    property string s2: "0"
    property string dateText: "WED · 30 DEC"

    readonly property var _days: ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    readonly property var _months: ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]

    implicitWidth: colLayout.implicitWidth
    implicitHeight: colLayout.implicitHeight
    width: implicitWidth
    height: implicitHeight

    function refreshNow() {
        const d = new Date();
        const hh = String(d.getHours()).padStart(2, "0");
        const mm = String(d.getMinutes()).padStart(2, "0");
        const ss = String(d.getSeconds()).padStart(2, "0");
        h1 = hh.charAt(0);
        h2 = hh.charAt(1);
        m1 = mm.charAt(0);
        m2 = mm.charAt(1);
        s1 = ss.charAt(0);
        s2 = ss.charAt(1);
        dateText = _days[d.getDay()] + " · " + String(d.getDate()).padStart(2, "0") + " " + _months[d.getMonth()];
    }

    function _emitDigitSpark(item, lx, ly) {
        if (!parent) return;
        const p = item.mapToItem(clockRoot.parent, lx, ly);
        sparkRequested(p.x, p.y);
    }

    Component.onCompleted: refreshNow()
    Timer {
        interval: 250
        running: clockRoot.visible
        repeat: true
        onTriggered: clockRoot.refreshNow()
    }

    onAccentColorChanged: arcCanvas.requestPaint()
    onUiScaleChanged: arcCanvas.requestPaint()

    Column {
        id: colLayout
        spacing: Math.round(2 * clockRoot.uiScale)

        Row {
            id: digitRow
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 0

            SigilDigit {
                id: dH1
                width: Math.round(44 * clockRoot.uiScale); height: Math.round(74 * clockRoot.uiScale)
                digit: clockRoot.h1; fontFamily: clockRoot.uiFont; pixelSize: Math.round(72 * clockRoot.uiScale)
                textColor: Qt.rgba(0.96, 0.97, 1.0, 0.94)
                onRolled: (lx, ly) => clockRoot._emitDigitSpark(dH1, lx, ly)
            }
            SigilDigit {
                id: dH2
                width: Math.round(44 * clockRoot.uiScale); height: Math.round(74 * clockRoot.uiScale)
                digit: clockRoot.h2; fontFamily: clockRoot.uiFont; pixelSize: Math.round(72 * clockRoot.uiScale)
                textColor: Qt.rgba(0.96, 0.97, 1.0, 0.94)
                onRolled: (lx, ly) => clockRoot._emitDigitSpark(dH2, lx, ly)
            }

            // Orbiting Twin-Star Colon (HH : MM)
            Item {
                width: Math.round(20 * clockRoot.uiScale)
                height: Math.round(74 * clockRoot.uiScale)
                readonly property real orb: 1.6 * Math.max(0, clockRoot.anserinMix) * clockRoot.uiScale
                readonly property real ang: clockRoot.time * 1.4
                readonly property real breath: 0.55 + 0.45 * Math.sin(clockRoot.time * 2.2)

                Rectangle {
                    readonly property real sz: Math.max(3, Math.round(4.6 * clockRoot.uiScale))
                    width: sz; height: sz; radius: sz * 0.5
                    color: clockRoot.accentColor
                    opacity: 0.55 + parent.breath * 0.45
                    x: parent.width * 0.5 - width * 0.5 + Math.cos(parent.ang) * parent.orb
                    y: parent.height * 0.36 - height * 0.5 + Math.sin(parent.ang) * parent.orb * 0.7
                }
                Rectangle {
                    readonly property real sz: Math.max(3, Math.round(4.2 * clockRoot.uiScale))
                    width: sz; height: sz; radius: sz * 0.5
                    color: clockRoot.secondaryColor
                    opacity: 1.0 - parent.breath * 0.4
                    x: parent.width * 0.5 - width * 0.5 - Math.cos(parent.ang) * parent.orb
                    y: parent.height * 0.64 - height * 0.5 - Math.sin(parent.ang) * parent.orb * 0.7
                }
            }

            SigilDigit {
                id: dM1
                width: Math.round(44 * clockRoot.uiScale); height: Math.round(74 * clockRoot.uiScale)
                digit: clockRoot.m1; fontFamily: clockRoot.uiFont; pixelSize: Math.round(72 * clockRoot.uiScale)
                textColor: Qt.rgba(0.96, 0.97, 1.0, 0.94)
                onRolled: (lx, ly) => clockRoot._emitDigitSpark(dM1, lx, ly)
            }
            SigilDigit {
                id: dM2
                width: Math.round(44 * clockRoot.uiScale); height: Math.round(74 * clockRoot.uiScale)
                digit: clockRoot.m2; fontFamily: clockRoot.uiFont; pixelSize: Math.round(72 * clockRoot.uiScale)
                textColor: Qt.rgba(0.96, 0.97, 1.0, 0.94)
                onRolled: (lx, ly) => clockRoot._emitDigitSpark(dM2, lx, ly)
            }

            // Secondary Colon (: SS)
            Item {
                width: Math.round(16 * clockRoot.uiScale)
                height: Math.round(56 * clockRoot.uiScale)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Math.round(5 * clockRoot.uiScale)
                readonly property real breath: 0.55 + 0.45 * Math.sin(clockRoot.time * 2.2)

                Rectangle {
                    readonly property real sz: Math.max(2, Math.round(3.4 * clockRoot.uiScale))
                    width: sz; height: sz; radius: sz * 0.5
                    color: clockRoot.accentColor
                    opacity: 0.45 + parent.breath * 0.45
                    x: parent.width * 0.5 - width * 0.5
                    y: parent.height * 0.39 - height * 0.5
                }
                Rectangle {
                    readonly property real sz: Math.max(2, Math.round(3.2 * clockRoot.uiScale))
                    width: sz; height: sz; radius: sz * 0.5
                    color: clockRoot.secondaryColor
                    opacity: 0.9 - parent.breath * 0.4
                    x: parent.width * 0.5 - width * 0.5
                    y: parent.height * 0.61 - height * 0.5
                }
            }

            SigilDigit {
                id: dS1
                width: Math.round(31 * clockRoot.uiScale); height: Math.round(56 * clockRoot.uiScale)
                anchors.bottom: parent.bottom; anchors.bottomMargin: Math.round(5 * clockRoot.uiScale)
                digit: clockRoot.s1; fontFamily: clockRoot.uiFont; pixelSize: Math.round(48 * clockRoot.uiScale)
                textColor: Qt.rgba(0.95, 0.96, 0.99, 0.72)
                onRolled: (lx, ly) => clockRoot._emitDigitSpark(dS1, lx, ly)
            }
            SigilDigit {
                id: dS2
                width: Math.round(31 * clockRoot.uiScale); height: Math.round(56 * clockRoot.uiScale)
                anchors.bottom: parent.bottom; anchors.bottomMargin: Math.round(5 * clockRoot.uiScale)
                digit: clockRoot.s2; fontFamily: clockRoot.uiFont; pixelSize: Math.round(48 * clockRoot.uiScale)
                textColor: Qt.rgba(0.95, 0.96, 0.99, 0.72)
                onRolled: (lx, ly) => clockRoot._emitDigitSpark(dS2, lx, ly)
            }
        }

        // Delicate Constellation Cradle Arc
        Canvas {
            id: arcCanvas
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(256 * clockRoot.uiScale)
            height: Math.round(15 * clockRoot.uiScale)
            opacity: 0.8
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const c = clockRoot.accentColor;
                const r = Math.round(c.r * 255), g = Math.round(c.g * 255), b = Math.round(c.b * 255);
                const pad = 18 * clockRoot.uiScale;
                ctx.beginPath();
                ctx.moveTo(pad, 2 * clockRoot.uiScale);
                ctx.quadraticCurveTo(width * 0.5, height - 1, width - pad, 2 * clockRoot.uiScale);
                ctx.strokeStyle = "rgba(" + r + "," + g + "," + b + ",0.38)";
                ctx.lineWidth = Math.max(1, 1.1 * clockRoot.uiScale);
                ctx.stroke();

                ctx.fillStyle = "rgba(" + r + "," + g + "," + b + ",0.78)";
                const dr = 1.8 * clockRoot.uiScale;
                ctx.beginPath(); ctx.arc(pad, 2 * clockRoot.uiScale, dr, 0, Math.PI * 2); ctx.fill();
                ctx.beginPath(); ctx.arc(width - pad, 2 * clockRoot.uiScale, dr, 0, Math.PI * 2); ctx.fill();
            }
        }

        // Crisp Date Readout
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: clockRoot.dateText
            font.family: clockRoot.monoFont
            font.pixelSize: Math.max(11, Math.round(13 * clockRoot.uiScale))
            font.weight: Font.Medium
            font.letterSpacing: 3.0 * clockRoot.uiScale
            color: Qt.rgba(0.957, 0.965, 0.988, 0.78)
        }
    }
}
