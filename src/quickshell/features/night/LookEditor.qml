import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../"
import "."

// Edit panel: how each edge panel looks. A header with the only Done, a card that lists the looks of the Hub and of the
// Control Center, and beside it the looks themselves in a stack, one in front. Choosing one saves at once; Done or Esc
// goes back to the panel it was opened from. (What the Hub's sidebar holds is Edit module: features/panel/PanelEditor.)
PanelWindow {   // perf-guard: allow. A full-screen editor with the keyboard to itself, as Edit module (PanelEditor); made only while open
    id: win
    color: "transparent"
    screen: Quickshell.screens.find(s => s.name === Night.editScreen) || Quickshell.screens[0]
    WlrLayershell.namespace: "qs-panel-editor"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; left: true; right: true; bottom: true }

    readonly property var sides: ["hub", "control"]
    property string side: Night.editPanel
    readonly property var looks: Night.looks[side]
    readonly property int at: indexIn(side)
    readonly property string currentLookId: win.looks[win.at] ? win.looks[win.at].id : "default"
    readonly property bool isDefaultLook: win.currentLookId === "default"
    readonly property int rowH: 64
    readonly property int rows: Math.max(Night.looks.hub.length, Night.looks.control.length)
    property bool colorMode: false
    onColorModeChanged: if (!colorMode) Qt.callLater(shine, false)
    property real shown: 0
    function indexIn(s) { return Math.max(0, Night.looks[s].findIndex(x => x.id === Night[s])); }

    // where the sign of a row is on the screen (fallback when the row's delegate is not there yet)
    function signAt() {
        const p = list.mapToItem(root, 0, 0);
        return sign.sign.stars.map(q => [p.x + 16 + q[0], p.y + at * rowH - list.contentY + 7 + q[1]]);
    }
    LookSign { id: sign; visible: false; look: win.looks[win.at].id }
    property bool pendingHop: false
    // The card grows and shrinks (300 ms) when the colour picker opens or closes, so the row's place on
    // screen is only final after that: wait for the card to settle, then measure from the row's own
    // delegate instead of arithmetic taken from a card that was still moving.
    function shine(hop) { pendingHop = hop; settle.restart(); }
    function shineNow() {
        if (!win.colorMode) list.positionViewAtIndex(at, ListView.Contain);
        const row = list.itemAtIndex(at);
        const pts = row ? sign.sign.stars.map(q => {
            const p = row.mapToItem(root, 0, 0);
            return [p.x + 16 + q[0], p.y + 7 + q[1]];
        }) : signAt();
        stars.fly(pts, sign.sign.lines, pendingHop);
    }
    Timer { id: settle; interval: 340; onTriggered: win.shineNow() }
    function take(i) {
        if (i < 0 || i >= looks.length) return;
        if (i === at) { shine(true); return; }
        Night.wear(side, looks[i].id);
        Sounds.playSfx("reusables/clickbutton/click.wav");
        Qt.callLater(shine, false);
    }
    property double turned: 0
    function turn(e) {
        if (Date.now() - turned < 220 || Math.abs(e.angleDelta.y) < 8) return;
        turned = Date.now();
        const i = at + (e.angleDelta.y < 0 ? 1 : -1);
        if (i >= 0 && i < looks.length) take(i);
    }
    function go(s) {
        if (s === side) return;
        side = s;
        Sounds.playSfx("reusables/iconbutton/click.wav");
        Qt.callLater(shine, false);
    }

    Component.onCompleted: { fadeIn.start(); begin.start(); }
    Timer {
        id: begin
        interval: 60
        onTriggered: {
            const p = badge.mapToItem(root, badge.width / 2, badge.height / 2);
            stars.place(sign.sign.stars.map(() => [p.x, p.y]));
            win.shine(false);
        }
    }
    NumberAnimation { id: fadeIn; target: win; property: "shown"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: fadeOut
        NumberAnimation { target: win; property: "shown"; to: 0; duration: 200; easing.type: Easing.InCubic }
        ScriptAction { script: Night.endEdit() }
    }
    function done() { Night.previewHex = ""; StarFieldConfig.clearPreview(); if (!fadeOut.running) { fadeIn.stop(); fadeOut.start(); } }
    Component.onDestruction: { Night.previewHex = ""; StarFieldConfig.clearPreview(); }

    Item {
        id: root
        anchors.fill: parent
        focus: true
        opacity: win.shown
        Keys.onEscapePressed: { if (win.colorMode) { win.colorMode = false; return; } win.done(); }
        Keys.onReturnPressed: win.done()
        Keys.onDownPressed: if (win.at < win.looks.length - 1) win.take(win.at + 1)
        Keys.onUpPressed: if (win.at > 0) win.take(win.at - 1)
        Keys.onLeftPressed: win.go("hub")
        Keys.onRightPressed: win.go("control")

        readonly property real cw: Math.min(860, width - 620)
        readonly property real ch: cw * height / Math.max(1, width)
        readonly property real x0: Math.max(76, (width - 340 - 64 - cw) / 2)
        readonly property real mid: height / 2 + 26

        Rectangle { anchors.fill: parent; color: Qt.rgba(5 / 255, 7 / 255, 10 / 255, 0.86) }
        MouseArea {
            anchors.fill: parent
            // the wheel turns the looks only on the empty backdrop: inside the colour picker every wheel event
            // (over a chip or a slider) used to fall through here and silently switched the look in use
            onWheel: (e) => { if (!win.colorMode) win.turn(e); }
        }

        // ---------- the header ----------
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 20 - 20 * (1 - win.shown)
            width: head.width + 30; height: 60; radius: 30
            color: "#161c21"
            Row {
                id: head
                x: 22
                height: parent.height
                spacing: 14
                NightIcon { id: badge; anchors.verticalCenter: parent.verticalCenter; text: "󰏫"; color: Night.accent }
                NightText { id: titleText; anchors.verticalCenter: parent.verticalCenter; text: "Edit panel"; font.pixelSize: 16; weight: Font.Medium }
                Item { width: 8; height: 1 }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: doneText.implicitWidth + 44; height: 44; radius: 22
                    color: Night.accent
                    scale: doneArea.pressed ? 0.95 : doneArea.containsMouse ? 1.05 : 1
                    Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: Night.spring } }
                    NightText { id: doneText; anchors.centerIn: parent; text: "Done"; weight: Font.DemiBold; color: Night.ink }
                    MouseArea { id: doneArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.done() }
                }
            }
        }

        // ---------- outer gear button beside Hub (outside card) for global Night colour ----------
        Rectangle {
            id: gearBtn
            x: card.x - width - 12
            y: card.y + 14
            width: 48; height: 48; radius: 24
            color: win.colorMode ? Qt.alpha(Night.accent, 0.24) : (gearMa.containsMouse ? "#202830" : "#161c21")
            border.width: 1
            border.color: win.colorMode ? Qt.alpha(Night.accent, 0.65) : Qt.rgba(1, 1, 1, 0.08)
            scale: gearMa.pressed ? 0.92 : gearMa.containsMouse ? 1.06 : 1
            Behavior on color { ColorAnimation { duration: 180 } }
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.BezierSpline; easing.bezierCurve: Night.spring } }
            NightIcon {
                anchors.centerIn: parent
                text: "󰒓"
                font.pixelSize: 20
                color: win.colorMode || gearMa.containsMouse ? Night.text : Night.sub
                rotation: win.colorMode ? 60 : 0
                Behavior on rotation { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
            }
            MouseArea {
                id: gearMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    Sounds.playSfx("reusables/clickbutton/click.wav");
                    win.colorMode = !win.colorMode;
                }
            }
        }

        // ---------- the list (or colour picker when gear is toggled) ----------
        Rectangle {
            id: card
            x: root.x0; y: root.mid - height / 2
            width: 340
            height: 14 + 48 + 14 + (win.colorMode ? (win.isDefaultLook ? starPicker.implicitHeight : colorPicker.implicitHeight) + 14 : list.height + 6)
            radius: 28
            color: "#161c21"
            Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: Night.out } }
            MouseArea { anchors.fill: parent }
            Rectangle {
                id: tabs
                x: 14; y: 14; width: parent.width - 28; height: 48; radius: 24
                color: Night.veil
                Rectangle {
                    y: 4; width: parent.width / 2 - 4; height: 40; radius: 20
                    x: 4 + (win.side === "control" ? width : 0)
                    color: Qt.rgba(1, 1, 1, 0.1)
                    Behavior on x { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: Night.spring } }
                }
                Repeater {
                    model: win.sides
                    Item {
                        id: tab
                        required property string modelData
                        required property int index
                        x: index * width; width: tabs.width / 2; height: 48
                        NightText { anchors.centerIn: parent; text: Night.names[tab.modelData]; color: win.side === tab.modelData || tabArea.containsMouse ? Night.text : Night.sub; Behavior on color { ColorAnimation { duration: 250 } } }
                        MouseArea { id: tabArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.go(tab.modelData) }
                    }
                }
            }
            ListView {
                id: list
                visible: !win.colorMode
                x: 14; y: 74; width: parent.width - 28
                height: Math.min(win.rows * win.rowH, root.height - 380)
                interactive: false
                clip: true
                model: win.looks
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool on: index === win.at
                    width: list.width; height: win.rowH
                    Rectangle {
                        width: parent.width; height: 58; radius: 18
                        color: row.on ? Qt.alpha(Night.accent, 0.15) : rowArea.containsMouse ? Night.veil : Qt.alpha(Night.accent, 0)
                        Behavior on color { ColorAnimation { duration: 200 } }
                    }
                    LookSign { x: 16; y: 7; look: row.modelData.id; opacity: row.on ? 0 : 0.6; Behavior on opacity { NumberAnimation { duration: 200 } } }
                    NightText {
                        x: 90 + (row.on ? 6 : 0); height: 58; verticalAlignment: Text.AlignVCenter
                        Behavior on x { NumberAnimation { duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: Night.spring } }
                        text: row.modelData.name; font.pixelSize: 17
                        color: row.on || rowArea.containsMouse ? Night.text : Night.sub
                    }
                    MouseArea { id: rowArea; width: parent.width; height: 58; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.take(row.index) }
                }
            }
            NightColorPicker {
                id: colorPicker
                visible: win.colorMode && !win.isDefaultLook
                x: 16; y: 76; width: parent.width - 32
            }
            StarFieldPicker {
                id: starPicker
                visible: win.colorMode && win.isDefaultLook
                x: 16; y: 76; width: parent.width - 32
            }
        }

        // ---------- the looks, one in front, its neighbours half showing above and below ----------
        Item {
            x: root.x0 + 404; y: root.mid - height / 2
            width: root.cw; height: root.ch
            Repeater {
                model: win.looks
                Item {
                    id: pic
                    required property var modelData
                    required property int index
                    readonly property int off: index - win.at
                    readonly property bool front: off === 0
                    width: parent.width; height: parent.height
                    z: 9 - Math.abs(off)
                    y: Math.max(-2, Math.min(2, off)) * height * 0.42
                    scale: front ? 1 : 0.72
                    opacity: front ? 1 : Math.abs(off) > 1 ? 0 : picArea.containsMouse ? 0.55 : 0.3
                    visible: opacity > 0.01
                    Behavior on y { NumberAnimation { duration: 600; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.25, 1.22, 0.4, 1, 1, 1] } }
                    Behavior on scale { NumberAnimation { duration: 600; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.25, 1.22, 0.4, 1, 1, 1] } }
                    Behavior on opacity { NumberAnimation { duration: 300 } }
                    LookPreview {
                        anchors.fill: parent
                        radius: 26
                        panel: win.side; look: pic.modelData.id
                        full: Qt.size(root.width, root.height)
                        live: pic.front
                    }
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -2
                        radius: 28; color: "transparent"
                        border.width: 2; border.color: Night.accent
                        opacity: pic.front ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 250 } }
                    }
                    MouseArea { id: picArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.take(pic.index); onWheel: (e) => win.turn(e) }
                }
            }
        }

        LookStars { id: stars; anchors.fill: parent; enabled: false; visible: !win.colorMode }
    }
}
