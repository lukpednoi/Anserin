import QtQuick
import "../../../"

// Minimal icon-only card overlay actions: Star (Fav), Gear (.Anserin settings), Play/Pause (Video).
// Zero explanatory labels or tutorial hints.
Item {
    id: actions
    anchors.fill: parent

    property var stage: null
    property var itemData: null
    property bool activeCard: false
    property bool isPlayingVideo: false
    signal toggleVideo()

    readonly property bool isFav: {
        if (!stage || !itemData || !itemData.fileName) return false;
        return stage.isFavorite(itemData.fileName);
    }
    readonly property bool isAnserin: !!(itemData && itemData.isAnserin)
    readonly property bool isVideo: !!(itemData && itemData.isVideo)

    // Top-left Favorite Star
    Rectangle {
        visible: actions.activeCard && actions.itemData !== null
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: Math.round(Scaler.s(12))
        width: Math.round(Scaler.s(34))
        height: width
        radius: width / 2
        color: starMa.containsMouse ? Qt.rgba(ThemeBackend.surface2.r, ThemeBackend.surface2.g, ThemeBackend.surface2.b, 0.92) : Qt.rgba(10 / 255, 13 / 255, 20 / 255, 0.78)
        border.width: 1
        border.color: actions.isFav ? Qt.alpha(ThemeBackend.mauve, 0.65) : Qt.rgba(1, 1, 1, 0.22)
        scale: starMa.pressed ? 0.90 : (starMa.containsMouse ? 1.10 : 1.0)
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutQuint } }

        Text {
            anchors.centerIn: parent
            text: actions.isFav ? "󰓎" : "󰓒"
            font.family: ThemeBackend.iconFont
            font.pixelSize: Math.round(Scaler.s(17))
            color: actions.isFav ? ThemeBackend.mauve : "#eef2fa"
        }

        MouseArea {
            id: starMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: (ev) => {
                ev.accepted = true;
                if (actions.stage && actions.itemData) actions.stage.toggleFavorite(actions.itemData.fileName);
            }
        }
    }

    // Top-right Settings Gear (only for .Anserin wallpapers)
    Rectangle {
        visible: actions.activeCard && actions.isAnserin
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(Scaler.s(12))
        width: Math.round(Scaler.s(34))
        height: width
        radius: width / 2
        color: gearMa.containsMouse ? ThemeBackend.mauve : Qt.rgba(10 / 255, 13 / 255, 20 / 255, 0.78)
        border.width: 1
        border.color: gearMa.containsMouse ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.24)
        scale: gearMa.pressed ? 0.90 : (gearMa.containsMouse ? 1.10 : 1.0)
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutQuint } }

        Text {
            anchors.centerIn: parent
            text: "󰒓"
            font.family: ThemeBackend.iconFont
            font.pixelSize: Math.round(Scaler.s(17))
            color: gearMa.containsMouse ? ThemeBackend.crust : "#eef2fa"
        }

        MouseArea {
            id: gearMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: (ev) => {
                ev.accepted = true;
                Sounds.playSfx("reusables/clickbutton/click.wav");
                if (actions.stage && actions.itemData) actions.stage.openSettings(actions.itemData.fileName);
            }
        }
    }

    // Center Play/Pause Preview (only for Video wallpapers)
    Rectangle {
        visible: actions.activeCard && actions.isVideo
        anchors.centerIn: parent
        width: Math.round(Scaler.s(48))
        height: width
        radius: Math.round(Scaler.s(15))
        color: (actions.isPlayingVideo || playMa.containsMouse) ? ThemeBackend.mauve : Qt.rgba(10 / 255, 13 / 255, 20 / 255, 0.72)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.22)
        opacity: actions.isPlayingVideo ? (playMa.containsMouse ? 0.90 : 0.0) : 0.86
        scale: playMa.pressed ? 0.92 : (playMa.containsMouse ? 1.08 : 1.0)
        Behavior on opacity { NumberAnimation { duration: 180 } }
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutQuint } }

        Text {
            anchors.centerIn: parent
            text: actions.isPlayingVideo ? "󰏤" : "󰐊"
            font.family: ThemeBackend.iconFont
            font.pixelSize: Math.round(Scaler.s(20))
            color: (actions.isPlayingVideo || playMa.containsMouse) ? ThemeBackend.crust : "#eef2fa"
        }

        MouseArea {
            id: playMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: (ev) => {
                ev.accepted = true;
                actions.toggleVideo();
            }
        }
    }
}
