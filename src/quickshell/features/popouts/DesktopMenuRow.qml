import QtQuick
import QtQuick.Shapes
import "../../ui/expressive"
import "../../"

// One row of the desktop menu: a round icon badge that turns into a cookie on hover, the label, a hover/press
// tint, and a small dip when pressed. `enter` (0..1, may overshoot) slides the row in when the menu opens.
Item {
    id: row
    property string icon: ""
    property string iconPath: ""        // 24x24 SVG path for logos no font has (Claude / Antigravity)
    property string label: ""
    property bool primary: false
    property bool interactive: true
    property real enter: 1
    signal activated()

    implicitHeight: Scaler.s(38)
    opacity: Math.min(1, enter * 1.3)
    transform: Translate { x: (1 - row.enter) * Scaler.s(14) }

    readonly property bool hovered: ma.containsMouse && row.interactive
    readonly property bool pressed: ma.pressed && row.interactive
    readonly property bool lit: hovered || row.primary
    readonly property color badgeColor: lit ? ThemeBackend.mauve : Qt.alpha(ThemeBackend.mauve, 0.2)
    readonly property color glyphColor: lit ? ThemeBackend.crust : ThemeBackend.mauve

    ExSpring { id: press; token: "spatialFast"; eps: 0.0005; target: row.pressed ? 0.965 : 1 }

    Item {
        anchors.fill: parent
        scale: press.value

        ExStateLayer {
            anchors.fill: parent
            radius: row.pressed ? Scaler.s(10) : Scaler.s(14)
            color: ThemeBackend.text
            hovered: row.hovered
            pressed: row.pressed
        }

        ExShape {
            id: badge
            x: Scaler.s(6)
            anchors.verticalCenter: parent.verticalCenter
            width: Scaler.s(28); height: width
            shape: row.hovered ? "cookie" : "circle"
            lobes: 9
            spin: row.hovered ? 20 : 0
            color: row.badgeColor
            Behavior on color { ColorAnimation { duration: ExMotion.fast } }
        }

        Text {
            visible: row.iconPath === ""
            anchors.centerIn: badge
            text: row.icon
            font.family: ThemeBackend.iconFont
            font.pixelSize: Math.round(Scaler.s(15))
            color: row.glyphColor
        }

        Shape {
            visible: row.iconPath !== ""
            anchors.centerIn: badge
            width: 24; height: 24
            scale: Scaler.s(15) / 24
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                fillColor: row.glyphColor
                PathSvg { path: row.iconPath }
            }
        }

        Text {
            anchors.left: badge.right; anchors.leftMargin: Scaler.s(10)
            anchors.right: parent.right; anchors.rightMargin: Scaler.s(8)
            anchors.verticalCenter: parent.verticalCenter
            text: row.label
            elide: Text.ElideRight
            font.family: ThemeBackend.fontFamily
            font.pixelSize: Math.round(Scaler.s(12))
            font.weight: row.primary ? Font.DemiBold : Font.Medium
            color: ThemeBackend.text
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: row.interactive
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            Sounds.playSfx("reusables/clickbutton/click.wav", 0.7);
            row.activated();
        }
    }
}
