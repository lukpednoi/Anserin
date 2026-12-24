import QtQuick
import QtQuick.Effects
import "../../night" as NightLooks
import "../../../"

// A2: Centered Minimal Studio Profile Account Card (chosen by Mo from 3-concept design stage).
// Supports Dark, Light, Liquid Glass, and Night looks cleanly.
SCard {
    id: card
    property string avatarUrl: ""
    property bool hasCustomAvatar: false
    property string hostName: SystemInfo.hostname || "linux"
    property string userName: (app && app.profileName) ? app.profileName : (SystemInfo.username || "user")
    property bool active: true

    signal pickRequested()
    signal resetRequested()

    readonly property bool isNight: app ? app.night : false
    readonly property bool isDark: app ? app.darkMode : true
    readonly property color cTile: app ? app.cTile : ThemeBackend.surface0
    readonly property color cTileHov: app ? app.cTileHov : ThemeBackend.surface1
    readonly property color cAccent: app ? app.cAccent : ThemeBackend.mauve
    readonly property color cAccent2: app ? app.cAccent2 : ThemeBackend.peach
    readonly property color cOnAccent: app ? app.cOnAccent : "#0b0e14"
    readonly property color cText: app ? app.cText : ThemeBackend.text
    readonly property color cSub: app ? app.cSub : ThemeBackend.subtext0
    readonly property string uiFont: app ? app.uiFont : ThemeBackend.fontFamily
    readonly property string iconFont: app ? app.iconFont : ThemeBackend.iconFont

    title: "Profile Account"
    icon: "󰀄"
    statusText: "ACTIVE"

    Rectangle {
        id: inner
        width: parent.width
        implicitHeight: contentCol.implicitHeight + (card.isNight ? 18 : 34)
        height: implicitHeight
        radius: 14
        color: card.isNight ? "transparent" : card.cTile
        border.width: card.isNight ? 0 : 1
        border.color: card.isNight
            ? "transparent"
            : Qt.rgba(card.cAccent.r, card.cAccent.g, card.cAccent.b, 0.22)
        clip: true

        // Subtle ambient glow behind centered avatar (pure GPU layered gradient rings, zero Canvas)
        Rectangle {
            visible: !card.isNight
            anchors.horizontalCenter: parent.horizontalCenter
            y: -36
            width: 240
            height: 150
            radius: 75
            color: Qt.rgba(card.cAccent.r, card.cAccent.g, card.cAccent.b, card.isDark ? 0.14 : 0.10)
        }
        Rectangle {
            visible: !card.isNight
            anchors.horizontalCenter: parent.horizontalCenter
            y: -12
            width: 148
            height: 112
            radius: 56
            color: Qt.rgba(card.cAccent2.r, card.cAccent2.g, card.cAccent2.b, card.isDark ? 0.10 : 0.08)
        }

        Column {
            id: contentCol
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: card.isNight ? 10 : 18
            spacing: 11

            // Centered 78×78 circular avatar + floating edit chip
            Item {
                id: avatarBox
                width: 78
                height: 78
                anchors.horizontalCenter: parent.horizontalCenter

                SpringVal {
                    id: avScale
                    target: avMa.pressed ? 0.94 : (avHov.hovered ? 1.04 : 1.0)
                    stiffness: 480
                    damping: 0.45
                    eps: 0.001
                }
                scale: avScale.value

                // Outer accent ring
                Rectangle {
                    anchors.fill: parent
                    radius: 39
                    color: Qt.rgba(card.cAccent.r, card.cAccent.g, card.cAccent.b, 0.16)
                    border.width: 2
                    border.color: card.cAccent
                }

                // Circular mask (active only while rendering an avatar photo)
                Rectangle {
                    id: circleMask
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: 37
                    visible: false
                    layer.enabled: card.active && card.avatarUrl !== ""
                }

                // Avatar photo (smooth circular crop)
                Item {
                    anchors.fill: parent
                    anchors.margins: 2
                    visible: card.avatarUrl !== ""
                    layer.enabled: visible && card.active
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: circleMask
                    }

                    Image {
                        anchors.fill: parent
                        source: (card.active && card.avatarUrl !== "") ? card.avatarUrl : ""
                        cache: false
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(160, 160)
                    }
                }

                // Fallback icon when no avatar image is set
                Text {
                    visible: card.avatarUrl === ""
                    anchors.centerIn: parent
                    text: "󰀄"
                    font.family: card.iconFont
                    font.pixelSize: 32
                    color: card.cAccent
                }

                // Hover camera overlay
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: 37
                    color: Qt.rgba(0.04, 0.05, 0.09, 0.56)
                    opacity: avHov.hovered ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    Text {
                        anchors.centerIn: parent
                        text: "󰄀"
                        font.family: card.iconFont
                        font.pixelSize: 20
                        color: "#ffffff"
                    }
                }

                HoverHandler { id: avHov }
                MouseArea {
                    id: avMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (card.app) card.app.sfx.playClick();
                        card.pickRequested();
                    }
                }

                // Floating bottom-right edit chip
                Rectangle {
                    width: 26
                    height: 26
                    radius: 13
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: -1
                    anchors.bottomMargin: -1
                    border.width: 2.5
                    border.color: card.isNight ? (card.app ? card.app.cBase : Night.ink) : card.cTile
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: card.cAccent }
                        GradientStop { position: 1.0; color: card.cAccent2 }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "󰏫"
                        font.family: card.iconFont
                        font.pixelSize: 12
                        color: card.cOnAccent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            avScale.kick(0.90);
                            if (card.app) card.app.sfx.playClick();
                            card.pickRequested();
                        }
                    }
                }
            }

            // Centered username & subtitle
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 3

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: card.userName
                    font.family: card.uiFont
                    font.pixelSize: card.isNight ? 18 : 17
                    font.weight: Font.DemiBold
                    color: card.cText
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: card.userName + "@" + card.hostName + " · Local Account"
                    font.family: card.uiFont
                    font.pixelSize: card.isNight ? 12 : 11
                    color: card.cSub
                }
            }

            // Action pills (Default / Light / Glass)
            Row {
                visible: !card.isNight
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8

                Item {
                    id: pickBtn
                    width: pickRow.implicitWidth + 26
                    height: 30

                    SpringVal {
                        id: pickSc
                        target: pickMa.pressed ? 0.94 : (pickHov.hovered ? 1.03 : 1.0)
                        stiffness: 520; damping: 0.45; eps: 0.001
                    }
                    scale: pickSc.value

                    Rectangle {
                        anchors.fill: parent
                        radius: 15
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: card.cAccent }
                            GradientStop { position: 1.0; color: card.cAccent2 }
                        }
                    }
                    Row {
                        id: pickRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰄀"
                            font.family: card.iconFont
                            font.pixelSize: 12
                            color: card.cOnAccent
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Change photo"
                            font.family: card.uiFont
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: card.cOnAccent
                        }
                    }
                    HoverHandler { id: pickHov }
                    MouseArea {
                        id: pickMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            pickSc.kick(0.88);
                            if (card.app) card.app.sfx.playClick();
                            card.pickRequested();
                        }
                    }
                }

                Item {
                    visible: card.hasCustomAvatar
                    width: resetRow.implicitWidth + 22
                    height: 30

                    SpringVal {
                        id: rstSc
                        target: rstMa.pressed ? 0.94 : (rstHov.hovered ? 1.03 : 1.0)
                        stiffness: 520; damping: 0.45; eps: 0.001
                    }
                    scale: rstSc.value

                    Rectangle {
                        anchors.fill: parent
                        radius: 15
                        color: rstHov.hovered
                            ? Qt.rgba(card.cAccent.r, card.cAccent.g, card.cAccent.b, 0.14)
                            : (card.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.05))
                        border.width: 1
                        border.color: card.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.09)
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                    Row {
                        id: resetRow
                        anchors.centerIn: parent
                        spacing: 5
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰑓"
                            font.family: card.iconFont
                            font.pixelSize: 12
                            color: rstHov.hovered ? card.cText : card.cSub
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Reset"
                            font.family: card.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: rstHov.hovered ? card.cText : card.cSub
                        }
                    }
                    HoverHandler { id: rstHov }
                    MouseArea {
                        id: rstMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            rstSc.kick(0.88);
                            if (card.app) card.app.sfx.playClick();
                            card.resetRequested();
                        }
                    }
                }
            }

            // Action pills (Night mode)
            Row {
                visible: card.isNight
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8

                NightLooks.NightButton {
                    icon: "󰄀"
                    text: "Change photo"
                    solid: true
                    onClicked: {
                        if (card.app) card.app.sfx.playClick();
                        card.pickRequested();
                    }
                }
                NightLooks.NightButton {
                    visible: card.hasCustomAvatar
                    icon: "󰑓"
                    text: "Reset"
                    onClicked: {
                        if (card.app) card.app.sfx.playClick();
                        card.resetRequested();
                    }
                }
            }
        }
    }
}
