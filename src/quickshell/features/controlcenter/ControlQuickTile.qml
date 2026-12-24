import QtQuick
import QtQuick.Layouts
import "../../"
import "../../ui"
import "smart" as Smart

// Minimal Icon-Only Quick Action Tile for Control Center Overview:
// - Pure centered icon with WaveFill water-wave wipe sweep on toggle
// - Spring-animated 2-pass diagonal strikethrough slash when OFF (optional)
Item {
    id: qaBtn
    property var ctrl
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.preferredWidth: 1

    property bool isActive: false
    property string iconText: ""
    property string dynamicText: ""
    property bool slashWhenOff: false
    property color activeColor: ctrl ? ctrl.cAccent : ThemeBackend.mauve
    property color activeColor2: ctrl ? ctrl.cAccent2 : ThemeBackend.mauve
    readonly property bool isHovered: qaMa.containsMouse

    signal leftClicked()
    signal rightClicked()

    Smart.SpringVal { id: qSc;     target: qaMa.pressed ? 0.94 : (qaMa.containsMouse ? 1.02 : 1.0); stiffness: 520; damping: 0.46; eps: 0.001 }
    Smart.SpringVal { id: slashSp; target: (qaBtn.slashWhenOff && !qaBtn.isActive) ? 1.0 : 0.0; stiffness: 360; damping: 0.56; eps: 0.003 }
    scale: qSc.value

    property color idleColor: {
        const dark = qaBtn.ctrl ? qaBtn.ctrl.darkMode : true;
        if (qaMa.containsMouse) return dark ? Qt.rgba(28 / 255, 36 / 255, 58 / 255, 0.42) : Qt.rgba(235 / 255, 240 / 255, 250 / 255, 0.65);
        return dark ? Qt.rgba(14 / 255, 19 / 255, 32 / 255, 0.26) : Qt.rgba(1, 1, 1, 0.36);
    }
    Behavior on idleColor {
        enabled: qaBtn.ctrl ? qaBtn.ctrl.visible : false
        ColorAnimation { duration: 150 }
    }
    readonly property color activeFillColor: Qt.rgba(qaBtn.activeColor.r, qaBtn.activeColor.g, qaBtn.activeColor.b, 0.16)
    readonly property color tileBgColor: qaBtn.isActive ? qaBtn.activeFillColor : qaBtn.idleColor

    property real sweep: 1
    property color sweptFrom: "transparent"
    onIsActiveChanged: {
        if (!ctrl || !ctrl.visible) return;
        sweptFrom = isActive ? idleColor : activeFillColor;
        sweepAnim.restart();
    }
    NumberAnimation { id: sweepAnim; target: qaBtn; property: "sweep"; from: 0; to: 1; duration: 560; easing.type: Easing.InOutCubic }

    Rectangle {
        id: qaRect
        anchors.fill: parent
        radius: Math.min(ThemeBackend.borderRadius, qaBtn.ctrl.s(10))
        color: qaBtn.isActive ? qaBtn.activeFillColor : (qaGlass.active ? "transparent" : qaBtn.idleColor)
        border.width: qaBtn.isActive ? 1.2 : 1
        border.color: qaBtn.isActive
            ? Qt.rgba(qaBtn.activeColor.r, qaBtn.activeColor.g, qaBtn.activeColor.b, 0.68)
            : Qt.rgba(qaBtn.activeColor.r, qaBtn.activeColor.g, qaBtn.activeColor.b, (qaBtn.ctrl && qaBtn.ctrl.darkMode) ? 0.18 : 0.22)
        clip: true

        GlassFill {
            id: qaGlass
            anchors.fill: parent
            radius: parent.radius
            tintColor: ThemeBackend.surface0
            tintAmount: ThemeBackend.glassTint
            sharp: true
            frost: ThemeBackend.glassFrost
            rim: 0.9
            z: -1
        }

        WaveFill {
            radius: qaRect.radius
            oldColor: qaBtn.sweptFrom
            sweep: qaBtn.sweep
        }
    }

    readonly property color activeInk: ThemeBackend.text

    // Precision Orbit glowing top-right status dot when tile is ON
    Rectangle {
        visible: qaBtn.isActive
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: qaBtn.ctrl.s(7)
        anchors.rightMargin: qaBtn.ctrl.s(7)
        width: qaBtn.ctrl.s(5)
        height: width
        radius: width * 0.5
        color: qaBtn.activeColor
        z: 6
    }

    Item {
        visible: qaBtn.dynamicText === ""
        anchors.centerIn: parent
        width: qaBtn.ctrl.s(32); height: qaBtn.ctrl.s(32)

        Text {
            anchors.centerIn: parent
            text: qaBtn.iconText
            font.family: ThemeBackend.iconFont
            font.pixelSize: qaBtn.ctrl.s(19)
            color: qaBtn.isActive ? qaBtn.activeInk : (qaMa.containsMouse ? ThemeBackend.text : ThemeBackend.subtext0)
            opacity: qaBtn.isActive ? 1.0 : (qaBtn.slashWhenOff ? 0.78 : 0.88)
            Behavior on color { enabled: qaBtn.ctrl.visible; ColorAnimation { duration: 150 } }
            Behavior on opacity { enabled: qaBtn.ctrl.visible; NumberAnimation { duration: 150 } }
        }

        Canvas {
            anchors.fill: parent
            visible: slashSp.value > 0.01
            readonly property var _k: [slashSp.value, qaBtn.idleColor.toString(), ThemeBackend.subtext0.toString(), width, height]
            on_KChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const t = Math.max(0, Math.min(1.08, slashSp.value));
                if (t <= 0.01 || width <= 4) return;
                const pad = qaBtn.ctrl.s(6.5);
                const x0 = pad, y0 = pad;
                const x1 = x0 + (width - pad * 2) * Math.min(1.0, t);
                const y1 = y0 + (height - pad * 2) * Math.min(1.0, t);

                ctx.beginPath();
                ctx.moveTo(x0, y0);
                ctx.lineTo(x1, y1);
                ctx.lineWidth = qaBtn.ctrl.s(4.8);
                ctx.lineCap = "round";
                ctx.strokeStyle = qaBtn.idleColor;
                ctx.stroke();

                ctx.beginPath();
                ctx.moveTo(x0, y0);
                ctx.lineTo(x1, y1);
                ctx.lineWidth = qaBtn.ctrl.s(2.1);
                ctx.lineCap = "round";
                ctx.strokeStyle = ThemeBackend.subtext0;
                ctx.stroke();
            }
        }
    }

    Text {
        visible: qaBtn.dynamicText !== ""
        anchors.centerIn: parent
        text: qaBtn.dynamicText
        font.family: ThemeBackend.fontFamily
        font.pixelSize: qaBtn.ctrl.s(12)
        font.bold: true
        color: qaBtn.isActive ? qaBtn.activeInk : ThemeBackend.text
    }

    MouseArea {
        id: qaMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            qSc.kick(1.14);
            if (mouse.button === Qt.RightButton) qaBtn.rightClicked();
            else qaBtn.leftClicked();
        }
    }
}
