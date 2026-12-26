import QtQuick
import "../../../"

// Lightweight pure-GPU miniature live preview of all 6 Wallpaper Shortcut styles
// for Control Center -> Desktop (PanelPage.qml via ModuleStyleCards).
// Zero timers, zero heavy decodes, enabled: false so wheel scroll always passes through.
Item {
    id: root
    property var widget: null   // { styleId: "triwing" | "orbital" | "vinyl" | "fan" | "cinema" | "stack" }

    implicitWidth: 340
    implicitHeight: 132
    width: implicitWidth
    height: implicitHeight

    readonly property string sid: (widget && widget.styleId) ? String(widget.styleId) : "triwing"
    readonly property color cAccent: ThemeBackend.mauve
    readonly property color cAccent2: ThemeBackend.peach
    readonly property color cCard: ThemeBackend.surface1
    readonly property color cCardDark: ThemeBackend.surface0
    readonly property color cLine: Qt.rgba(ThemeBackend.text.r, ThemeBackend.text.g, ThemeBackend.text.b, 0.22)

    // 1. Tri-Wing (Center 16:9 + Left/Right 50° half-turned wings)
    Item {
        anchors.fill: parent
        visible: root.sid === "triwing"

        Rectangle {
            width: 54; height: 64; radius: 7; x: 48; y: 34
            color: root.cCardDark; border.width: 1; border.color: root.cLine
            transform: Rotation { axis { x: 0; y: 1; z: 0 } origin.x: 54; origin.y: 32; angle: -48 }
        }
        Rectangle {
            width: 54; height: 64; radius: 7; x: 238; y: 34
            color: root.cCardDark; border.width: 1; border.color: root.cLine
            transform: Rotation { axis { x: 0; y: 1; z: 0 } origin.x: 0; origin.y: 32; angle: 48 }
        }
        Rectangle {
            width: 118; height: 68; radius: 9; anchors.centerIn: parent
            border.width: 1.5; border.color: root.cAccent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.alpha(root.cAccent, 0.36) }
                GradientStop { position: 1.0; color: root.cCard }
            }
        }
    }

    // 2. Half-Orbital (Full-bleed left + Right-Edge 180° semi-disc with curved cards & 4 icons)
    Item {
        anchors.fill: parent
        visible: root.sid === "orbital"
        clip: true

        Rectangle {
            anchors.fill: parent; radius: 10
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.alpha(root.cAccent, 0.22) }
                GradientStop { position: 1.0; color: Qt.alpha(root.cCardDark, 0.85) }
            }
        }
        // Bottom-left title bar stand-in
        Rectangle { x: 16; y: 92; width: 92; height: 11; radius: 5; color: Qt.alpha(ThemeBackend.text, 0.82) }
        Rectangle { x: 16; y: 108; width: 46; height: 6; radius: 3; color: root.cAccent }

        // Right-edge half-circle dial
        Rectangle {
            x: root.width - 74; y: -8; width: 148; height: 148; radius: 74
            color: Qt.rgba(0, 0, 0, 0.42); border.width: 1; border.color: root.cLine
        }
        // Orbiting mini cards
        Rectangle { x: 248; y: 14; width: 32; height: 20; radius: 4; rotation: 22; color: root.cCardDark; border.width: 1; border.color: root.cLine }
        Rectangle { x: 230; y: 53; width: 42; height: 26; radius: 5; color: Qt.alpha(root.cAccent, 0.42); border.width: 1.5; border.color: root.cAccent }
        Rectangle { x: 248; y: 98; width: 32; height: 20; radius: 4; rotation: -22; color: root.cCardDark; border.width: 1; border.color: root.cLine }
        // Inner category hub
        Rectangle {
            x: root.width - 36; y: 30; width: 72; height: 72; radius: 36
            color: root.cCardDark; border.width: 1; border.color: Qt.alpha(root.cAccent, 0.5)
        }
        Rectangle { x: 311; y: 48; width: 8; height: 8; radius: 4; color: root.cAccent }
        Rectangle { x: 307; y: 62; width: 8; height: 8; radius: 4; color: root.cLine }
        Rectangle { x: 311; y: 76; width: 8; height: 8; radius: 4; color: root.cLine }
    }

    // 3. Vinyl Deck (3D sleeve stack + peeking spinning disc + tonearm)
    Item {
        anchors.fill: parent
        visible: root.sid === "vinyl"

        // Peeking vinyl disc
        Rectangle {
            x: 184; y: 26; width: 80; height: 80; radius: 40
            color: "#12151e"; border.width: 1.5; border.color: root.cLine
            Rectangle { anchors.centerIn: parent; width: 32; height: 32; radius: 16; color: Qt.alpha(root.cAccent, 0.55); border.width: 1.2; border.color: root.cAccent }
            Rectangle { anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: "#0b0d12" }
        }
        // Tonearm
        Rectangle { x: 256; y: 24; width: 3; height: 48; radius: 1.5; rotation: 22; color: root.cAccent }
        // Stacked sleeves
        Rectangle { x: 76; y: 34; width: 98; height: 68; radius: 8; color: root.cCardDark; opacity: 0.45; border.width: 1; border.color: root.cLine }
        Rectangle { x: 94; y: 31; width: 102; height: 72; radius: 8; color: root.cCardDark; opacity: 0.72; border.width: 1; border.color: root.cLine }
        Rectangle {
            x: 112; y: 27; width: 108; height: 78; radius: 9
            border.width: 1.5; border.color: root.cAccent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.alpha(root.cAccent, 0.36) }
                GradientStop { position: 1.0; color: root.cCard }
            }
        }
    }

    // 4. Card Fan (Fanned poker hand + popped center hero card)
    Item {
        anchors.fill: parent
        visible: root.sid === "fan"

        Rectangle { x: 60;  y: 62; width: 72; height: 44; radius: 7; rotation: -22; color: root.cCardDark; opacity: 0.65; border.width: 1; border.color: root.cLine }
        Rectangle { x: 96;  y: 52; width: 76; height: 46; radius: 7; rotation: -11; color: root.cCardDark; opacity: 0.85; border.width: 1; border.color: root.cLine }
        Rectangle { x: 208; y: 62; width: 72; height: 44; radius: 7; rotation: 22;  color: root.cCardDark; opacity: 0.65; border.width: 1; border.color: root.cLine }
        Rectangle { x: 168; y: 52; width: 76; height: 46; radius: 7; rotation: 11;  color: root.cCardDark; opacity: 0.85; border.width: 1; border.color: root.cLine }
        Rectangle {
            x: 118; y: 16; width: 104; height: 62; radius: 9; z: 5
            border.width: 1.5; border.color: root.cAccent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.alpha(root.cAccent, 0.40) }
                GradientStop { position: 1.0; color: root.cCard }
            }
        }
    }

    // 5. Cinema Ribbon (Upper IMAX screen + Ambilight + 35mm sprocket strip below)
    Item {
        anchors.fill: parent
        visible: root.sid === "cinema"

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; y: 10; width: 128; height: 68; radius: 9
            border.width: 1.5; border.color: root.cAccent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.alpha(root.cAccent, 0.36) }
                GradientStop { position: 1.0; color: root.cCard }
            }
        }
        // 35mm Film Rail
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; y: 88; width: 296; height: 34; radius: 8
            color: Qt.rgba(0, 0, 0, 0.42); border.width: 1; border.color: root.cLine
            Row {
                anchors.centerIn: parent; spacing: 8
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        width: index === 2 ? 44 : 36; height: index === 2 ? 22 : 18; radius: 4
                        anchors.verticalCenter: parent.verticalCenter
                        color: index === 2 ? Qt.alpha(root.cAccent, 0.42) : root.cCardDark
                        border.width: index === 2 ? 1.5 : 1
                        border.color: index === 2 ? root.cAccent : root.cLine
                    }
                }
            }
        }
    }

    // 6. Stack Toss (Centered 3D deck with staggered cards underneath)
    Item {
        anchors.fill: parent
        visible: root.sid === "stack"

        Rectangle { x: 112; y: 38; width: 114; height: 66; radius: 9; rotation: -6; color: root.cCardDark; opacity: 0.55; border.width: 1; border.color: root.cLine }
        Rectangle { x: 120; y: 34; width: 114; height: 66; radius: 9; rotation: 5;  color: root.cCardDark; opacity: 0.80; border.width: 1; border.color: root.cLine }
        Rectangle {
            x: 113; y: 26; width: 114; height: 66; radius: 9
            border.width: 1.5; border.color: root.cAccent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.alpha(root.cAccent, 0.40) }
                GradientStop { position: 1.0; color: root.cCard }
            }
        }
    }
}
