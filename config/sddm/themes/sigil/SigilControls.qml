import QtQuick

// Weightless Floating Celestial Nodes for Sigil SDDM:
// - Bottom-center: User (slot-glide) · Session (slot-glide) · Anserin (spinning mini binary star) · Eye (morphing eyelid)
// - Bottom-right: Sleep / Reboot / Power celestial orbs that glide open their label on hover.
// - Every node has magnetic spring attraction toward the pointer (driven by stepMagnetic(dt, mx, my)).
Item {
    id: ctrlRoot

    property real uiScale: 1.0
    property real time: 0.0
    property real anserinMix: 1.0
    property real eyeVal: 0.0
    property color accentColor: "#cba6f7"
    property color secondaryColor: "#94e2d5"
    property string uiFont: "sans-serif"
    property string userName: "User"
    property string sessionName: "Hyprland"
    property bool anserinAvailable: true
    property bool anserinOn: true
    property bool showPassword: false
    property bool canSuspend: true
    property bool canReboot: true
    property bool canPowerOff: true

    signal cycleUser(real stageX, real stageY)
    signal cycleSession(real stageX, real stageY)
    signal toggleAnserin(real stageX, real stageY)
    signal toggleReveal(real stageX, real stageY)
    signal triggerPower(string action, real stageX, real stageY)
    signal hovered()

    property var _mags: []

    function _makeSpring(initial, k, d) {
        return {
            x: initial, target: initial, v: 0, k: k, d: d,
            step: function(dt) {
                const f = -this.k * (this.x - this.target) - this.d * this.v;
                this.v += f * dt;
                this.x += this.v * dt;
                return this.x;
            },
            impulse: function(dv) { this.v += dv; }
        };
    }

    function _registerMag(item) {
        if (!item) return;
        _mags.push({
            item: item,
            sx: _makeSpring(0, 175, 14),
            sy: _makeSpring(0, 175, 14),
            sc: _makeSpring(1, 240, 16),
            tx: 0, ty: 0
        });
    }

    function _magEntry(item) {
        for (let i = 0; i < _mags.length; i++) {
            if (_mags[i].item === item) return _mags[i];
        }
        return null;
    }

    function _onHover(item, inside) {
        const m = _magEntry(item);
        if (m) m.sc.target = inside ? 1.05 : 1.0;
        if (inside) hovered();
    }

    function _onPress(item) {
        const m = _magEntry(item);
        if (m) m.sc.impulse(-1.8);
    }

    function _centerInStage(item) {
        if (!ctrlRoot.parent) return Qt.point(0, 0);
        return item.mapToItem(ctrlRoot.parent, item.width * 0.5, item.height * 0.5);
    }

    function stepMagnetic(dt, mx, my) {
        if (!ctrlRoot.parent) return;
        const rad = 110 * uiScale;
        const maxPull = 9.5 * uiScale;
        for (let i = 0; i < _mags.length; i++) {
            const m = _mags[i];
            if (!m.item.visible) continue;
            const p = m.item.mapToItem(ctrlRoot.parent, m.item.width * 0.5, m.item.height * 0.5);
            const rcx = p.x - m.tx;
            const rcy = p.y - m.ty;
            const dx = mx - rcx;
            const dy = my - rcy;
            const dist = Math.sqrt(dx * dx + dy * dy);
            if (dist < rad) {
                const pull = Math.pow(1.0 - dist / rad, 1.5) * maxPull;
                m.sx.target = (dx / Math.max(1.0, dist)) * pull;
                m.sy.target = (dy / Math.max(1.0, dist)) * pull;
            } else {
                m.sx.target = 0;
                m.sy.target = 0;
            }
            m.tx = m.sx.step(dt);
            m.ty = m.sy.step(dt);
            const sc = m.sc.step(dt);
            m.item.magX = m.tx;
            m.item.magY = m.ty;
            m.item.scale = sc;
        }
        eyeCanvas.requestPaint();
    }

    Component.onCompleted: {
        _registerMag(nodeUser);
        _registerMag(nodeSession);
        _registerMag(nodeAnserin);
        _registerMag(nodeEye);
    }

    // ---- Bottom-Center Floating Celestial Cluster ----
    Row {
        id: centerCluster
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(32 * ctrlRoot.uiScale)
        spacing: Math.round(14 * ctrlRoot.uiScale)

        // 1. User Celestial Node
        Item {
            id: nodeUser
            property real magX: 0
            property real magY: 0
            property bool hov: userMa.containsMouse
            width: userRow.implicitWidth + Math.round(28 * ctrlRoot.uiScale)
            height: Math.round(40 * ctrlRoot.uiScale)
            transform: Translate { x: nodeUser.magX; y: nodeUser.magY }

            // Soft radial hover aura
            Rectangle {
                anchors.centerIn: parent
                width: parent.width + Math.round(26 * ctrlRoot.uiScale)
                height: parent.height + Math.round(18 * ctrlRoot.uiScale)
                radius: height * 0.5
                color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.14)
                opacity: nodeUser.hov ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }

            // Soft hairline underline on hover
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Math.round(4 * ctrlRoot.uiScale)
                width: nodeUser.hov ? Math.max(12, parent.width - Math.round(26 * ctrlRoot.uiScale)) : 0
                height: 1
                color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.72)
                opacity: nodeUser.hov ? 1.0 : 0.0
                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }

            Row {
                id: userRow
                anchors.centerIn: parent
                spacing: Math.round(9 * ctrlRoot.uiScale)

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property int sz: Math.max(6, Math.round(7 * ctrlRoot.uiScale))
                    width: sz; height: sz; radius: sz * 0.5
                    color: nodeUser.hov ? ctrlRoot.accentColor : "transparent"
                    border.width: 1.4
                    border.color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.85)
                    scale: nodeUser.hov ? 1.2 : 1.0
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                }

                Text {
                    id: userLbl
                    anchors.verticalCenter: parent.verticalCenter
                    text: ctrlRoot.userName
                    font.family: ctrlRoot.uiFont
                    font.pixelSize: Math.max(11, Math.round(13.5 * ctrlRoot.uiScale))
                    color: nodeUser.hov ? "#ffffff" : Qt.rgba(0.93, 0.95, 0.97, 0.80)
                    Behavior on color { ColorAnimation { duration: 180 } }
                }
            }

            MouseArea {
                id: userMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: ctrlRoot._onHover(nodeUser, containsMouse)
                onPressed: ctrlRoot._onPress(nodeUser)
                onClicked: {
                    const p = ctrlRoot._centerInStage(nodeUser);
                    ctrlRoot.cycleUser(p.x, p.y);
                }
            }
        }

        // Tiny constellation divider dot
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 3; height: 3; radius: 1.5
            color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.36)
        }

        // 2. Session Celestial Node
        Item {
            id: nodeSession
            property real magX: 0
            property real magY: 0
            property bool hov: sessMa.containsMouse
            width: sessRow.implicitWidth + Math.round(28 * ctrlRoot.uiScale)
            height: Math.round(40 * ctrlRoot.uiScale)
            transform: Translate { x: nodeSession.magX; y: nodeSession.magY }

            Rectangle {
                anchors.centerIn: parent
                width: parent.width + Math.round(26 * ctrlRoot.uiScale)
                height: parent.height + Math.round(18 * ctrlRoot.uiScale)
                radius: height * 0.5
                color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.14)
                opacity: nodeSession.hov ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Math.round(4 * ctrlRoot.uiScale)
                width: nodeSession.hov ? Math.max(12, parent.width - Math.round(26 * ctrlRoot.uiScale)) : 0
                height: 1
                color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.72)
                opacity: nodeSession.hov ? 1.0 : 0.0
                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }

            Row {
                id: sessRow
                anchors.centerIn: parent
                spacing: Math.round(9 * ctrlRoot.uiScale)

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "❖"
                    font.pixelSize: Math.max(10, Math.round(11 * ctrlRoot.uiScale))
                    color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.80)
                    rotation: nodeSession.hov ? 90 : 0
                    Behavior on rotation { NumberAnimation { duration: 280; easing.type: Easing.OutBack } }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: ctrlRoot.sessionName
                    font.family: ctrlRoot.uiFont
                    font.pixelSize: Math.max(11, Math.round(13.5 * ctrlRoot.uiScale))
                    color: nodeSession.hov ? "#ffffff" : Qt.rgba(0.93, 0.95, 0.97, 0.80)
                    Behavior on color { ColorAnimation { duration: 180 } }
                }
            }

            MouseArea {
                id: sessMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: ctrlRoot._onHover(nodeSession, containsMouse)
                onPressed: ctrlRoot._onPress(nodeSession)
                onClicked: {
                    const p = ctrlRoot._centerInStage(nodeSession);
                    ctrlRoot.cycleSession(p.x, p.y);
                }
            }
        }

        Rectangle {
            visible: ctrlRoot.anserinAvailable
            anchors.verticalCenter: parent.verticalCenter
            width: 3; height: 3; radius: 1.5
            color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.36)
        }

        // 3. ANSERIN Binary-Star Resonance Node
        Item {
            id: nodeAnserin
            visible: ctrlRoot.anserinAvailable
            property real magX: 0
            property real magY: 0
            property bool hov: ansMa.containsMouse
            width: ansRow.implicitWidth + Math.round(28 * ctrlRoot.uiScale)
            height: Math.round(40 * ctrlRoot.uiScale)
            transform: Translate { x: nodeAnserin.magX; y: nodeAnserin.magY }

            // Soft feathered radial aura (zero hard pill edge)
            Canvas {
                id: ansAura
                anchors.centerIn: parent
                width: parent.width + Math.round(40 * ctrlRoot.uiScale)
                height: parent.height + Math.round(28 * ctrlRoot.uiScale)
                opacity: nodeAnserin.hov ? 1.0 : (ctrlRoot.anserinOn ? 0.58 : 0.0)
                Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                property color col: ctrlRoot.accentColor
                onColChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const rx = width * 0.5, ry = height * 0.5;
                    ctx.save();
                    ctx.translate(rx, ry);
                    ctx.scale(1.0, ry / Math.max(1, rx));
                    const g = ctx.createRadialGradient(0, 0, 0, 0, 0, rx);
                    const r = Math.round(col.r * 255), gr = Math.round(col.g * 255), b = Math.round(col.b * 255);
                    g.addColorStop(0.0, "rgba(" + r + "," + gr + "," + b + ",0.22)");
                    g.addColorStop(0.65, "rgba(" + r + "," + gr + "," + b + ",0.06)");
                    g.addColorStop(1.0, "rgba(" + r + "," + gr + "," + b + ",0.0)");
                    ctx.fillStyle = g;
                    ctx.beginPath();
                    ctx.arc(0, 0, rx, 0, Math.PI * 2);
                    ctx.fill();
                    ctx.restore();
                }
            }

            Row {
                id: ansRow
                anchors.centerIn: parent
                spacing: Math.round(9 * ctrlRoot.uiScale)

                // Live Spinning Mini Binary-Star Emblem
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property int sz: Math.round(22 * ctrlRoot.uiScale)
                    width: sz; height: sz
                    readonly property real sep: 4.0 * Math.max(0, ctrlRoot.anserinMix) * ctrlRoot.uiScale
                    readonly property real ang: ctrlRoot.time * 1.9

                    Rectangle {
                        anchors.fill: parent
                        radius: width * 0.5
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, ctrlRoot.anserinOn ? 0.58 : 0.28)
                    }
                    Rectangle {
                        readonly property int d: Math.max(3, Math.round(4.4 * ctrlRoot.uiScale))
                        width: d; height: d; radius: d * 0.5
                        color: ctrlRoot.accentColor
                        x: parent.width * 0.5 - width * 0.5 + Math.cos(parent.ang) * parent.sep
                        y: parent.height * 0.5 - height * 0.5 + Math.sin(parent.ang) * parent.sep
                    }
                    Rectangle {
                        readonly property int d: Math.max(3, Math.round(4.0 * ctrlRoot.uiScale))
                        width: d; height: d; radius: d * 0.5
                        color: ctrlRoot.secondaryColor
                        opacity: ctrlRoot.anserinOn ? 1.0 : 0.25
                        x: parent.width * 0.5 - width * 0.5 - Math.cos(parent.ang) * parent.sep
                        y: parent.height * 0.5 - height * 0.5 - Math.sin(parent.ang) * parent.sep
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Anserin"
                    font.family: ctrlRoot.uiFont
                    font.pixelSize: Math.max(11, Math.round(13.5 * ctrlRoot.uiScale))
                    color: ctrlRoot.anserinOn ? ctrlRoot.accentColor : Qt.rgba(0.93, 0.95, 0.97, 0.48)
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
            }

            MouseArea {
                id: ansMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: ctrlRoot._onHover(nodeAnserin, containsMouse)
                onPressed: ctrlRoot._onPress(nodeAnserin)
                onClicked: {
                    const p = ctrlRoot._centerInStage(nodeAnserin);
                    ctrlRoot.toggleAnserin(p.x, p.y);
                }
            }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 3; height: 3; radius: 1.5
            color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.36)
        }

        // 4. Morphing Eyelid Reveal Orb (no arrow button beside it!)
        Item {
            id: nodeEye
            property real magX: 0
            property real magY: 0
            property bool hov: eyeMa.containsMouse
            readonly property int sz: Math.round(42 * ctrlRoot.uiScale)
            width: sz; height: sz
            transform: Translate { x: nodeEye.magX; y: nodeEye.magY }

            Rectangle {
                anchors.centerIn: parent
                width: parent.width + Math.round(18 * ctrlRoot.uiScale)
                height: parent.height + Math.round(18 * ctrlRoot.uiScale)
                radius: width * 0.5
                color: Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.16)
                opacity: nodeEye.hov || ctrlRoot.showPassword ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 240 } }
            }

            Rectangle {
                anchors.fill: parent
                radius: width * 0.5
                color: ctrlRoot.showPassword
                    ? Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.15)
                    : (nodeEye.hov ? Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.08) : Qt.rgba(0.06, 0.07, 0.12, 0.34))
                border.width: 1
                border.color: ctrlRoot.showPassword
                    ? Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.65)
                    : (nodeEye.hov ? Qt.rgba(ctrlRoot.accentColor.r, ctrlRoot.accentColor.g, ctrlRoot.accentColor.b, 0.42) : Qt.rgba(1, 1, 1, 0.10))
            }

            Canvas {
                id: eyeCanvas
                anchors.centerIn: parent
                width: Math.round(24 * ctrlRoot.uiScale)
                height: Math.round(24 * ctrlRoot.uiScale)
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const s = width / 26.0;
                    const ev = Math.max(0, Math.min(1.15, ctrlRoot.eyeVal));
                    const c = (ctrlRoot.showPassword || nodeEye.hov) ? ctrlRoot.accentColor : Qt.rgba(0.93, 0.95, 0.97, 0.66);
                    const strokeStr = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a.toFixed(2) + ")";
                    const topY = 13.0 - ev * 8.2;
                    const botY = 13.0 + ev * 8.2;
                    const shutDip = (1.0 - Math.min(1.0, ev)) * 2.4;

                    ctx.strokeStyle = strokeStr;
                    ctx.lineWidth = Math.max(1.2, 1.65 * s);
                    ctx.lineCap = "round";

                    ctx.beginPath();
                    ctx.moveTo(3 * s, 13 * s);
                    ctx.quadraticCurveTo(13 * s, (topY + shutDip) * s, 23 * s, 13 * s);
                    ctx.stroke();

                    ctx.beginPath();
                    ctx.moveTo(3 * s, 13 * s);
                    ctx.quadraticCurveTo(13 * s, (botY + shutDip) * s, 23 * s, 13 * s);
                    ctx.stroke();

                    const pr = Math.max(0, ev - 0.15) * 3.4 * s;
                    if (pr > 0.3) {
                        ctx.fillStyle = strokeStr;
                        ctx.beginPath();
                        ctx.arc(13 * s, 13 * s, pr, 0, Math.PI * 2);
                        ctx.fill();
                    }
                }
            }

            MouseArea {
                id: eyeMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: ctrlRoot._onHover(nodeEye, containsMouse)
                onPressed: ctrlRoot._onPress(nodeEye)
                onClicked: {
                    const p = ctrlRoot._centerInStage(nodeEye);
                    ctrlRoot.toggleReveal(p.x, p.y);
                }
            }
        }
    }

    // ---- Bottom-Right Floating Celestial Power Orbs ----
    Row {
        anchors.right: parent.right
        anchors.rightMargin: Math.round(38 * ctrlRoot.uiScale)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(34 * ctrlRoot.uiScale)
        spacing: Math.round(8 * ctrlRoot.uiScale)

        Repeater {
            model: [
                { action: "suspend",  icon: "⏾", label: "Sleep",  danger: false },
                { action: "reboot",   icon: "↺", label: "Reboot", danger: false },
                { action: "poweroff", icon: "⏻", label: "Power",  danger: true  }
            ]
            Item {
                id: pwrItem
                required property var modelData
                visible: modelData.action === "suspend" ? ctrlRoot.canSuspend
                       : (modelData.action === "reboot" ? ctrlRoot.canReboot : ctrlRoot.canPowerOff)
                property real magX: 0
                property real magY: 0
                property bool hov: pwrMa.containsMouse
                readonly property color tintCol: modelData.danger ? "#f38ba8" : ctrlRoot.accentColor
                height: Math.round(38 * ctrlRoot.uiScale)
                width: hov ? (pwrRow.implicitWidth + Math.round(26 * ctrlRoot.uiScale)) : height
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                transform: Translate { x: pwrItem.magX; y: pwrItem.magY }
                Component.onCompleted: ctrlRoot._registerMag(pwrItem)

                Rectangle {
                    anchors.fill: parent
                    radius: height * 0.5
                    color: pwrItem.hov
                        ? Qt.rgba(pwrItem.tintCol.r, pwrItem.tintCol.g, pwrItem.tintCol.b, pwrItem.modelData.danger ? 0.14 : 0.10)
                        : Qt.rgba(0.06, 0.07, 0.12, 0.30)
                    border.width: 1
                    border.color: pwrItem.hov
                        ? Qt.rgba(pwrItem.tintCol.r, pwrItem.tintCol.g, pwrItem.tintCol.b, pwrItem.modelData.danger ? 0.52 : 0.40)
                        : Qt.rgba(1, 1, 1, 0.09)
                }
                Row {
                    id: pwrRow
                    anchors.centerIn: parent
                    spacing: pwrItem.hov ? Math.round(7 * ctrlRoot.uiScale) : 0
                    Text {
                        text: pwrItem.modelData.icon
                        font.pixelSize: Math.max(12, Math.round(14 * ctrlRoot.uiScale))
                        color: pwrItem.modelData.danger ? "#f38ba8" : (pwrItem.hov ? "#ffffff" : Qt.rgba(0.93, 0.95, 0.97, 0.65))
                    }
                    Text {
                        text: pwrItem.modelData.label
                        visible: pwrItem.hov
                        font.family: ctrlRoot.uiFont
                        font.pixelSize: Math.max(11, Math.round(12 * ctrlRoot.uiScale))
                        color: pwrItem.modelData.danger ? "#f38ba8" : "#ffffff"
                    }
                }
                MouseArea {
                    id: pwrMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onContainsMouseChanged: ctrlRoot._onHover(pwrItem, containsMouse)
                    onPressed: ctrlRoot._onPress(pwrItem)
                    onClicked: {
                        const p = ctrlRoot._centerInStage(pwrItem);
                        ctrlRoot.triggerPower(pwrItem.modelData.action, p.x, p.y);
                    }
                }
            }
        }
    }
}
