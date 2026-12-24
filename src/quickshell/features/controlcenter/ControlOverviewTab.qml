import QtQuick
import QtQuick.Layouts
import "../../"
import "../../ui"
import "."

// Control Center Overview tab: 3 Wave Dials + 7 Quick Action Tiles + NotificationBox.
ColumnLayout {
    id: overviewTab
    property var ctrl
    property var actions


    anchors.fill: parent
    anchors.margins: ctrl.s(4)
    visible: ctrl.page === "overview"
    opacity: ctrl.pageFade
    spacing: ctrl.s(9)

    // ---- layer 1: brightness + volume + mic (3 Expressive Wave Dials) ----
    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: false
        Layout.preferredHeight: overviewTab.ctrl.s(138)
        Layout.maximumHeight: overviewTab.ctrl.s(138)
        spacing: overviewTab.ctrl.s(8)
        opacity: overviewTab.ctrl.introSliders
        transform: Translate { x: overviewTab.ctrl.rowSlideDistance * (1.0 - overviewTab.ctrl.introSliders) }

        WaveDial {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            tag: "BRT"
            active: overviewTab.ctrl.levelsActive
            icon: overviewTab.ctrl.briLevel > 66 ? "󰃠" : (overviewTab.ctrl.briLevel > 33 ? "󰃟" : "󰃞")
            mutedIcon: "󰃞"
            geoShape: "star6"
            accent: overviewTab.ctrl.cAccent
            accent2: overviewTab.ctrl.cAccent2
            value: overviewTab.ctrl.briLevel
            onAdjusted: (v) => overviewTab.ctrl.applyBrightness(v)
            onDragStarted: overviewTab.actions.hold("bri")
            onDragFinished: overviewTab.actions.release("bri")
            onStepped: Sounds.playSfx("reusables/draggable/tick.wav", 0.6)
            onLockedFull: Sounds.playSfx("reusables/draggable/lock.wav")
            onClicked: overviewTab.actions.flipBrightness()
        }

        WaveDial {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            tag: "VOL"
            active: overviewTab.ctrl.levelsActive
            icon: overviewTab.ctrl.volLevel > 50 ? "󰕾" : "󰖀"
            mutedIcon: "󰖁"
            geoShape: "clover4"
            accent: overviewTab.ctrl.cAccent
            accent2: overviewTab.ctrl.cAccent2
            muted: overviewTab.ctrl.sysMuted
            value: overviewTab.ctrl.volLevel
            onAdjusted: (v) => overviewTab.ctrl.applyVolume(v)
            onDragStarted: overviewTab.actions.hold("vol")
            onDragFinished: overviewTab.actions.release("vol")
            onStepped: Sounds.playSfx("reusables/draggable/tick.wav", 0.6)
            onLockedFull: Sounds.playSfx("reusables/draggable/lock.wav")
            onClicked: overviewTab.actions.flipVolume()
        }

        WaveDial {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            tag: "MIC"
            active: overviewTab.ctrl.levelsActive
            icon: "󰍬"
            mutedIcon: "󰍭"
            geoShape: "cookie6"
            accent: overviewTab.ctrl.cAccent
            accent2: overviewTab.ctrl.cAccent2
            muted: overviewTab.ctrl.sysMicMuted
            value: overviewTab.ctrl.micLevel
            onAdjusted: (v) => overviewTab.ctrl.applyMic(v)
            onDragStarted: overviewTab.actions.hold("mic")
            onDragFinished: overviewTab.actions.release("mic")
            onStepped: Sounds.playSfx("reusables/draggable/tick.wav", 0.6)
            onLockedFull: Sounds.playSfx("reusables/draggable/lock.wav")
            onClicked: overviewTab.actions.flipMic()
        }
    }

    // ---- layer 2: Wi-Fi, Bluetooth (slashWhenOff: true), Airplane ----
    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: false
        Layout.preferredHeight: overviewTab.ctrl.s(54)
        Layout.maximumHeight: overviewTab.ctrl.s(54)
        spacing: overviewTab.ctrl.s(8)
        opacity: overviewTab.ctrl.introQuickActions
        transform: Translate { x: overviewTab.ctrl.rowSlideDistance * (1.0 - overviewTab.ctrl.introQuickActions) }

        ControlQuickTile {
            ctrl: overviewTab.ctrl
            iconText: "󰤨"
            slashWhenOff: true
            activeColor: overviewTab.ctrl.cAccent
            activeColor2: overviewTab.ctrl.cAccent2
            isActive: overviewTab.ctrl.wifiRadioEnabled
            onLeftClicked: overviewTab.actions.flipWifi()
            onRightClicked: overviewTab.actions.openNetwork()
        }

        ControlQuickTile {
            ctrl: overviewTab.ctrl
            iconText: "󰂯"
            slashWhenOff: true
            activeColor: overviewTab.ctrl.cAccent
            activeColor2: overviewTab.ctrl.cAccent2
            isActive: overviewTab.ctrl.btRadioEnabled
            onLeftClicked: overviewTab.actions.flipBluetooth()
            onRightClicked: overviewTab.actions.openNetwork()
        }

        ControlQuickTile {
            ctrl: overviewTab.ctrl
            iconText: "󰀝"
            slashWhenOff: false
            activeColor: "#ff8c8c"
            activeColor2: "#ffb4a2"
            isActive: overviewTab.ctrl.airplaneOn
            onLeftClicked: overviewTab.actions.flipAirplane()
        }
    }

    // ---- layer 3: Night Light, Caffeine, Screenshot, Record ----
    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: false
        Layout.preferredHeight: overviewTab.ctrl.s(52)
        Layout.maximumHeight: overviewTab.ctrl.s(52)
        spacing: overviewTab.ctrl.s(8)
        opacity: overviewTab.ctrl.introQuickActions
        transform: Translate { x: overviewTab.ctrl.rowSlideDistance * (1.0 - overviewTab.ctrl.introQuickActions) }

        ControlQuickTile {
            ctrl: overviewTab.ctrl
            iconText: "󰖔"
            slashWhenOff: false
            activeColor: "#f5b971"
            activeColor2: "#f79d65"
            isActive: overviewTab.actions.nightLight
            onLeftClicked: overviewTab.actions.flipNightLight()
            onRightClicked: overviewTab.actions.openNightLight()
        }

        ControlQuickTile {
            id: coffeeBtn
            ctrl: overviewTab.ctrl
            iconText: "󰅶"
            slashWhenOff: false
            activeColor: "#e6b87d"
            activeColor2: overviewTab.ctrl.cAccent2
            isActive: Caffeine.enabled
            readonly property bool showsTime: isActive && isHovered && !Caffeine.forever
            dynamicText: showsTime ? Caffeine.remainingTimeString : ""
            onLeftClicked: overviewTab.actions.flipAwake()
            onRightClicked: overviewTab.actions.extendAwake()
        }

        ControlQuickTile {
            ctrl: overviewTab.ctrl
            iconText: "󰹑"
            slashWhenOff: false
            activeColor: overviewTab.ctrl.cAccent
            activeColor2: overviewTab.ctrl.cAccent2
            onLeftClicked: overviewTab.actions.capture()
        }

        ControlQuickTile {
            ctrl: overviewTab.ctrl
            iconText: "󰑊"
            slashWhenOff: false
            isActive: overviewTab.ctrl.isRecording
            activeColor: "#ff6b6b"
            activeColor2: "#ff9e7d"
            dynamicText: isActive ? overviewTab.ctrl.recTimeText : ""
            onLeftClicked: overviewTab.actions.flipRecording()
        }
    }

    // ---- layer 4: Original NotificationBox (Precision Orbit translucent frame) ----
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        opacity: overviewTab.ctrl.introNotifs
        transform: Translate { x: overviewTab.ctrl.rowSlideDistance * (1.0 - overviewTab.ctrl.introNotifs) }

        NotificationBox {
            id: notifBox
            anchors.fill: parent
            cornerRadius: Math.min(ThemeBackend.borderRadius, overviewTab.ctrl.s(10))
            cardRadius: Math.min(ThemeBackend.borderRadius, overviewTab.ctrl.s(8))
            baseColor: ThemeBackend.liquidGlass ? "transparent" : (overviewTab.ctrl.darkMode ? Qt.rgba(10 / 255, 14 / 255, 24 / 255, 0.24) : Qt.rgba(1, 1, 1, 0.36))
            borderColor: Qt.alpha(overviewTab.ctrl.cAccent, overviewTab.ctrl.darkMode ? 0.22 : 0.26)
            borderWidth: 1
            rootContext: overviewTab.ctrl
        }
        Text {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: overviewTab.ctrl.s(5)
            anchors.rightMargin: overviewTab.ctrl.s(8)
            text: "+"
            font.family: "JetBrains Mono"
            font.pixelSize: Math.round(overviewTab.ctrl.s(11))
            color: Qt.alpha(overviewTab.ctrl.cAccent, 0.48)
        }
    }
}
