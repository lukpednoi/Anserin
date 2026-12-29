import QtQuick
import "../.."
import "../../../../night" as NightLooks
import "KeyNames.js" as KN

// One shortcut: its name, its keys as chips and (for apps) the command it runs. Click to record new keys: hold the
// modifiers and press the key; it saves on that key press. Esc alone cancels; so do clicking it again, losing focus
// or 10 s without a key. A moved shortcut shows a reset arrow; a fixed one (mouse binds, Lua functions) a lock.
Item {
    id: tile
    property var app: null
    property var store: null           // KeybindData
    property string kind: "user"       // user | anserin | info
    property string bindId: ""
    property string title: ""
    property string detail: ""
    property string icon: "󰌌"
    property string keys: ""
    property bool changed: false
    property bool editable: true
    property string why: ""

    readonly property string who: kind + ":" + bindId
    readonly property bool listening: store !== null && store.recordingId === who
    readonly property bool isEmpty: keys === "" || keys === "None"
    readonly property bool canClear: editable && kind !== "info" && !isEmpty
    property var held: []

    readonly property color cAccent: app ? app.cAccent : "#a5c8ff"
    readonly property color cText: app ? app.cText : "#edf1f8"
    readonly property color cSub: app ? app.cSub : "#8d96a8"
    readonly property bool dark: app ? app.darkMode : true

    readonly property bool night: app ? app.night : false

    implicitHeight: night ? 50 : detail !== "" ? 76 : 64
    height: implicitHeight

    function arm() {
        if (!store || !editable || kind === "info" || store.saving) return;
        held = [];
        store.suspend(who);
        keyCatcher.forceActiveFocus();
        giveUp.restart();
        if (app && app.sfx) app.sfx.playClick();
    }
    function stop() {
        giveUp.stop();
        held = [];
        if (store) store.resume(who);
    }
    function commit(combo) {
        stop();
        if (combo === "") return;
        store.setKeys(kind, bindId, combo, title);
    }
    function clear() {
        stop();
        if (!store || !canClear) return;
        if (app && app.sfx) app.sfx.playClick();
        store.clearKeys(kind, bindId, title);
    }

    Timer { id: giveUp; interval: 10000; onTriggered: tile.stop() }

    Item {
        id: keyCatcher
        focus: tile.listening
        onActiveFocusChanged: if (!activeFocus && tile.listening) tile.stop()
        // keep the Control tab's own key shortcuts (Left/Right switch category) from taking the keys
        Keys.onShortcutOverride: (ev) => { if (tile.listening) ev.accepted = true; }
        Keys.onPressed: (ev) => {
            if (!tile.listening) return;
            ev.accepted = true;
            if (ev.isAutoRepeat) return;
            const mods = KN.mods(ev.modifiers);
            const modKey = KN.modifierName(ev.key);
            if (modKey !== "") {
                if (mods.indexOf(modKey) < 0) mods.push(modKey);
                tile.held = mods;
                giveUp.restart();
                return;
            }
            if (ev.key === Qt.Key_Escape && mods.length === 0) { tile.stop(); return; }
            const name = KN.keyName(ev.key, ev.nativeScanCode);
            if (name === "") return;
            tile.commit(mods.concat([name]).join(" + "));
        }
        Keys.onReleased: (ev) => {
            if (!tile.listening) return;
            ev.accepted = true;
            const modKey = KN.modifierName(ev.key);
            tile.held = KN.mods(ev.modifiers).filter(m => m !== modKey);
        }
    }

    Loader {
        id: nightLoader
        anchors.fill: parent
        active: tile.night
        sourceComponent: NightLooks.NightKeyRow { src: tile; parts: tile.listening ? tile.held : KN.parts(tile.keys) }
    }

    Rectangle {
        visible: !tile.night
        anchors.fill: parent
        radius: tile.app ? Math.max(10, Math.min(20, tile.app.cornerRadius - 2)) : 16
        readonly property color base: tile.app ? (hov.hovered && tile.editable && tile.kind !== "info" ? tile.app.cTileHov : tile.app.cTile) : "#171a20"
        color: tile.app && tile.app.liquidGlass ? Qt.rgba(base.r, base.g, base.b, tile.dark ? 0.56 : 0.68) : base
        border.width: tile.listening ? 1.6 : 1
        border.color: tile.listening ? tile.cAccent : (tile.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.06))
        Behavior on border.color { ColorAnimation { duration: 150 } }
    }

    readonly property bool nightBtnHovered: nightLoader.item ? Boolean(nightLoader.item.btnHovered) : false
    HoverHandler { id: hov; cursorShape: tile.editable && tile.kind !== "info" ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler {
        enabled: tile.editable && tile.kind !== "info" && !resetHov.hovered && !noneHov.hovered && !tile.nightBtnHovered
        onTapped: tile.listening ? tile.stop() : tile.arm()
    }

    // name (+ command)
    Column {
        visible: !tile.night
        anchors.left: parent.left; anchors.right: sideIcon.left; anchors.top: parent.top
        anchors.leftMargin: 13; anchors.rightMargin: 6; anchors.topMargin: 9
        spacing: 2
        Row {
            spacing: 7
            width: parent.width
            Text { id: ic; text: tile.icon; font.family: tile.app ? tile.app.iconFont : "Symbols Nerd Font Mono"; font.pixelSize: 13; color: tile.cAccent; anchors.verticalCenter: parent.verticalCenter }
            Text {
                width: parent.width - ic.width - 7
                text: tile.title; elide: Text.ElideRight
                font.family: tile.app ? tile.app.uiFont : "Noto Sans"; font.pixelSize: 11; font.weight: Font.Medium
                color: tile.cText; anchors.verticalCenter: parent.verticalCenter
            }
        }
        Text {
            visible: tile.detail !== ""
            width: parent.width
            text: tile.detail; elide: Text.ElideRight
            font.family: "monospace"; font.pixelSize: 9
            color: tile.cSub
        }
    }

    // reset (moved) / lock (fixed)
    Item {
        id: sideIcon
        visible: !tile.night
        anchors.right: parent.right; anchors.top: parent.top
        anchors.rightMargin: 8; anchors.topMargin: 6
        width: (tile.changed && tile.kind !== "info") || !tile.editable ? 24 : 0
        height: 24
        Rectangle {
            anchors.fill: parent; radius: 12
            visible: tile.changed && tile.editable && tile.kind !== "info"
            color: resetHov.hovered ? Qt.rgba(tile.cAccent.r, tile.cAccent.g, tile.cAccent.b, 0.22) : "transparent"
            Text { anchors.centerIn: parent; text: "󰑓"; font.family: tile.app ? tile.app.iconFont : "Symbols Nerd Font Mono"; font.pixelSize: 13; color: tile.cAccent }
            HoverHandler { id: resetHov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: { tile.stop(); if (tile.store) tile.store.resetKeys(tile.kind, tile.bindId, tile.title); } }
        }
        Text {
            anchors.centerIn: parent
            visible: !tile.editable
            text: "󰌾"; font.family: tile.app ? tile.app.iconFont : "Symbols Nerd Font Mono"; font.pixelSize: 11
            color: tile.cSub; opacity: 0.8
        }
    }

    // keys
    Item {
        visible: !tile.night
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.leftMargin: 12; anchors.rightMargin: 12; anchors.bottomMargin: 8
        height: 24
        clip: true

        Row {
            spacing: 4
            anchors.left: parent.left
            anchors.right: noneBtn.visible ? noneBtn.left : parent.right
            anchors.rightMargin: noneBtn.visible ? 6 : 0
            anchors.verticalCenter: parent.verticalCenter
            visible: !tile.listening || tile.held.length > 0
            Repeater {
                model: tile.listening ? tile.held : KN.parts(tile.keys)
                Row {
                    required property var modelData
                    required property int index
                    spacing: 4
                    Text { visible: index > 0; anchors.verticalCenter: parent.verticalCenter; text: "+"; font.pixelSize: 10; color: tile.cSub }
                    Rectangle {
                        height: 22; width: Math.max(22, kTxt.implicitWidth + 12); radius: 7
                        color: tile.listening
                            ? tile.cAccent
                            : (tile.isEmpty
                                ? "transparent"
                                : (tile.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07)))
                        border.width: 1
                        border.color: tile.listening
                            ? Qt.rgba(tile.cAccent.r, tile.cAccent.g, tile.cAccent.b, 0.9)
                            : (tile.isEmpty
                                ? (tile.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.14))
                                : Qt.rgba(tile.cAccent.r, tile.cAccent.g, tile.cAccent.b, 0.32))
                        Text {
                            id: kTxt; anchors.centerIn: parent; text: modelData
                            font.family: tile.app ? tile.app.uiFont : "Noto Sans"; font.pixelSize: 9; font.bold: !tile.isEmpty
                            color: tile.listening
                                ? (tile.app ? tile.app.cOnAccent : "#0c0e13")
                                : (tile.isEmpty ? tile.cSub : tile.cText)
                        }
                    }
                }
            }
        }
        Text {
            visible: tile.listening && tile.held.length === 0
            anchors.left: parent.left
            anchors.right: noneBtn.visible ? noneBtn.left : parent.right
            anchors.rightMargin: noneBtn.visible ? 6 : 0
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: "Press keys… (Esc cancels)"
            font.family: tile.app ? tile.app.uiFont : "Noto Sans"; font.pixelSize: 10; font.italic: true; color: tile.cAccent
        }
        Rectangle {
            id: noneBtn
            visible: tile.listening && tile.canClear
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 22
            width: noneTxt.implicitWidth + 14
            radius: 7
            color: noneHov.hovered
                ? Qt.rgba(tile.cAccent.r, tile.cAccent.g, tile.cAccent.b, 0.24)
                : (tile.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
            border.width: 1
            border.color: noneHov.hovered
                ? tile.cAccent
                : Qt.rgba(tile.cText.r, tile.cText.g, tile.cText.b, 0.18)
            Behavior on color { ColorAnimation { duration: 120 } }
            Text {
                id: noneTxt
                anchors.centerIn: parent
                text: "None"
                font.family: tile.app ? tile.app.uiFont : "Noto Sans"; font.pixelSize: 9; font.weight: Font.DemiBold
                color: noneHov.hovered ? tile.cAccent : tile.cText
            }
            HoverHandler { id: noneHov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: tile.clear() }
        }
    }

    Component.onDestruction: if (listening) stop()
}
