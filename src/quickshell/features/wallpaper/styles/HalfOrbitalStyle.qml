import QtQuick
import "../../../"
import "."

// Style 2: Right-Edge Half-Circle Orbital Dial.
// - Fullscreen live preview with pure flat opacity crossfade (zero zoom, zero scan, zero motion sickness)
// - Right-edge 180° half-circle wheel with 7-slot modular ring pool
// - Baked 11-color rainbow arc + 4 curved category icon buttons + 00 / 00 counter inside hub
// - Zero instructional hint text.
Item {
    id: root
    anchors.fill: parent

    property var stage: null
    readonly property int poolSize: 7
    readonly property int halfPool: 3
    readonly property var colorGroups: [
        { name: "Red",    hex: "#FF4500" }, { name: "Orange", hex: "#FFA500" },
        { name: "Yellow", hex: "#FFD700" }, { name: "Green",  hex: "#32CD32" },
        { name: "Blue",   hex: "#1E90FF" }, { name: "Purple", hex: "#8A2BE2" },
        { name: "Pink",   hex: "#FF69B4" }, { name: "Brown",  hex: "#8B5A2B" },
        { name: "Black",  hex: "#181818" }, { name: "Gray",   hex: "#A9A9A9" },
        { name: "White",  hex: "#F0F0F0" }
    ]

    readonly property real dialDiam: Math.round(Math.min(height * 0.80, 680))
    readonly property real dialRadius: dialDiam / 2
    readonly property real hubX: width
    readonly property real hubY: height / 2
    readonly property real orbitR: dialRadius * 0.80
    readonly property real cardW: Math.round(Math.min(138, dialDiam * 0.205))
    readonly property real cardH: Math.round(cardW * 0.62)
    readonly property real openP: root.stage ? root.stage.openProgress : 1.0
    // Keep real desktop visible on open; only fade in full-bleed preview once the user scrolls/browses.
    readonly property bool showBackdrop: !!(root.stage && root.stage.userBrowsed && root.stage.itemCount > 0)

    function activeCardItem() {
        for (let i = 0; i < orbRep.count; i++) {
            const it = orbRep.itemAt(i);
            if (it && it.rel === 0) return it.cardHitItem;
        }
        return root;
    }

    // 100% opaque zero-bleed crossfade: bottom `bgBase` stays solid opacity 1.0 (NEVER faded out),
    // while `bgTop` fades 0.0 -> 1.0 on top once Image.Ready, then promotes to `bgBase`.
    // Zero desktop bleed-through even during frantic fast wheel scrolling!
    property real topOpacity: 0.0
    property int loadGen: 0
    property int fadingGen: 0
    property string lastBgSrc: ""
    property bool hasLockedBase: false

    function resolvePreviewSrc(cur) {
        if (!cur) return "";
        if (cur.isAnserin) return String(cur.posterUrl || cur.thumbUrl || "");
        if (cur.isVideo) return String(cur.posterUrl || cur.thumbUrl || "");
        return String(cur.fullUrl || cur.thumbUrl || cur.fileUrl || "");
    }

    function _beginTopFade(gen) {
        if (gen !== loadGen || fadingGen === gen) return;
        fadingGen = gen;
        topFadeAnim.stop();
        topOpacity = 0.0;
        topFadeAnim.restart();
    }

    function syncBackdrop() {
        if (!root.showBackdrop) return;
        const cur = root.stage ? root.stage.itemForVirtual(root.stage.virtualPos) : null;
        const nextSrc = resolvePreviewSrc(cur);
        if (!nextSrc) return;
        if (nextSrc === lastBgSrc && (hasLockedBase || topFadeAnim.running || topOpacity > 0.0)) return;
        lastBgSrc = nextSrc;

        // If we stepped back to the image already locked in bgBase, reveal it immediately without a stale fade.
        if (hasLockedBase && bgBase.status === Image.Ready && bgBase.source.toString() === nextSrc) {
            topFadeAnim.stop();
            topOpacity = 0.0;
            loadGen++;
            fadingGen = loadGen;
            return;
        }

        // If a previous incoming image was already mostly faded in, lock it into the opaque base first
        if (topOpacity >= 0.60 && bgTop.status === Image.Ready && bgTop.source.toString() !== "") {
            bgBase.source = bgTop.source;
            hasLockedBase = true;
        }

        topFadeAnim.stop();
        topOpacity = 0.0;

        const gen = ++loadGen;
        bgTop.slotGen = gen;
        // Assign bgTop.source directly (NOT through an indirect binding) so Qt immediately updates
        // bgTop.status synchronously (Image.Loading for disk decode, or Image.Ready for RAM cache hit).
        bgTop.source = nextSrc;
        if (bgTop.status === Image.Ready && bgTop.slotGen === root.loadGen) {
            _beginTopFade(gen);
        }
    }

    NumberAnimation {
        id: topFadeAnim
        target: root
        property: "topOpacity"
        from: 0.0
        to: 1.0
        duration: 210
        easing.type: Easing.OutCubic
        onFinished: {
            if (bgTop.status === Image.Ready && bgTop.source.toString() !== "") {
                bgBase.source = bgTop.source;
                root.hasLockedBase = true;
                Qt.callLater(() => {
                    if (!topFadeAnim.running && bgBase.status === Image.Ready && bgBase.source === bgTop.source) {
                        root.topOpacity = 0.0;
                    }
                });
            }
        }
    }

    Connections {
        target: root.stage
        enabled: root.stage !== null
        function onVirtualPosChanged() { root.syncBackdrop(); }
        function onDataRevChanged() { root.syncBackdrop(); }
        function onCurrentItemChanged() { root.syncBackdrop(); }
        function onUserBrowsedChanged() {
            if (root.stage.userBrowsed) {
                root.syncBackdrop();
            } else {
                topFadeAnim.stop();
                root.lastBgSrc = "";
                root.loadGen++;
                root.fadingGen = 0;
                bgBase.source = "";
                bgTop.source = "";
                root.topOpacity = 0.0;
                root.hasLockedBase = false;
            }
        }
    }
    Component.onCompleted: syncBackdrop()

    Item {
        id: backdropWrap
        anchors.fill: parent
        z: 0
        // Directly follows openProgress (1.0 -> 0.0 on close with NO stacked Behavior lag!)
        // so closing without applying smoothly fades all the way back to the original desktop.
        opacity: root.openP

        Item {
            anchors.fill: parent
            // Only animates the first-scroll reveal (0 -> 1); stays 1.0 during close so openP drives the fade-back!
            opacity: root.showBackdrop ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            // Solid dark safety backing once first preview has locked in (guarantees 0% desktop flash)
            Rectangle {
                anchors.fill: parent
                z: 0
                color: "#0a0a0f"
                visible: root.hasLockedBase
            }

            // Bottom opaque layer: stays at opacity 1.0 continuously once loaded (sync RAM cache hit from bgTop!)
            Image {
                id: bgBase
                anchors.fill: parent
                z: 1
                fillMode: Image.PreserveAspectCrop
                asynchronous: false
                cache: true
                sourceSize.width: Math.max(320, Math.round(root.width * (root.stage ? root.stage.pixelScale : 1)))
                sourceSize.height: Math.max(180, Math.round(root.height * (root.stage ? root.stage.pixelScale : 1)))
                opacity: status === Image.Ready ? 1.0 : 0.0
            }

            // Top incoming layer: fades cleanly 0.0 -> 1.0 over the solid base
            Image {
                id: bgTop
                property int slotGen: 0
                anchors.fill: parent
                z: 2
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                sourceSize.width: Math.max(320, Math.round(root.width * (root.stage ? root.stage.pixelScale : 1)))
                sourceSize.height: Math.max(180, Math.round(root.height * (root.stage ? root.stage.pixelScale : 1)))
                opacity: status === Image.Ready ? root.topOpacity : 0.0
                onStatusChanged: {
                    if (status === Image.Ready && slotGen === root.loadGen && root.showBackdrop) {
                        root._beginTopFade(slotGen);
                    }
                }
            }

            // Subtle vignette so right dial and bottom-left title read cleanly over preview
            Rectangle {
                anchors.fill: parent
                z: 3
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: Qt.rgba(8 / 255, 10 / 255, 16 / 255, 0.34) }
                    GradientStop { position: 0.55; color: Qt.rgba(8 / 255, 10 / 255, 16 / 255, 0.04) }
                    GradientStop { position: 1.0; color: Qt.rgba(8 / 255, 10 / 255, 16 / 255, 0.72) }
                }
            }
        }
    }

    // Bottom-left clean editorial title + Star/Gear (ZERO hint bar, glides in/out from left)
    Column {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: Math.round(Scaler.s(42))
        anchors.bottomMargin: Math.round(Scaler.s(48))
        spacing: Math.round(Scaler.s(10))
        z: 18
        visible: root.stage && root.stage.currentItem !== null
        opacity: root.openP
        transform: Translate { x: (1.0 - root.openP) * -32 }

        Text {
            text: root.stage && root.stage.currentItem ? root.stage.currentItem.title : ""
            width: Math.min(implicitWidth, Math.round(root.width * 0.44))
            elide: Text.ElideRight
            font.family: ThemeBackend.fontFamily
            font.pixelSize: Math.round(Scaler.s(38))
            font.weight: Font.ExtraBold
            color: "#f4f6fc"
            style: Text.Outline
            styleColor: Qt.rgba(0, 0, 0, 0.45)
        }

        Row {
            spacing: Math.round(Scaler.s(8))

            // Favorite pill
            Rectangle {
                readonly property bool isFav: root.stage && root.stage.currentItem ? root.stage.isFavorite(root.stage.currentItem.fileName) : false
                height: Math.round(Scaler.s(32))
                width: Math.round(Scaler.s(32))
                radius: height / 2
                color: Qt.rgba(14 / 255, 17 / 255, 24 / 255, 0.80)
                border.width: 1
                border.color: isFav || orbFavMa.containsMouse ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.20)
                Text {
                    anchors.centerIn: parent
                    text: parent.isFav ? "󰓎" : "󰓒"
                    font.family: ThemeBackend.iconFont
                    font.pixelSize: Math.round(Scaler.s(16))
                    color: parent.isFav ? ThemeBackend.mauve : "#eef2fa"
                }
                MouseArea {
                    id: orbFavMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (ev) => { ev.accepted = true; if (root.stage && root.stage.currentItem) root.stage.toggleFavorite(root.stage.currentItem.fileName); }
                }
            }

            // Settings gear (only for .Anserin)
            Rectangle {
                visible: !!(root.stage && root.stage.currentItem && root.stage.currentItem.isAnserin)
                height: Math.round(Scaler.s(32))
                width: Math.round(Scaler.s(32))
                radius: height / 2
                color: orbGearMa.containsMouse ? ThemeBackend.mauve : Qt.rgba(14 / 255, 17 / 255, 24 / 255, 0.80)
                border.width: 1
                border.color: orbGearMa.containsMouse ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.20)
                Text {
                    anchors.centerIn: parent
                    text: "󰒓"
                    font.family: ThemeBackend.iconFont
                    font.pixelSize: Math.round(Scaler.s(16))
                    color: orbGearMa.containsMouse ? ThemeBackend.crust : "#eef2fa"
                }
                MouseArea {
                    id: orbGearMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (ev) => { ev.accepted = true; if (root.stage && root.stage.currentItem) root.stage.openSettings(root.stage.currentItem.fileName); }
                }
            }
        }
    }

    // ── Right-Edge 180° Half-Circle Dial Rig (clean, no scan, glides in/out from right edge) ──
    Item {
        id: dialRig
        x: root.hubX - root.dialRadius
        y: root.hubY - root.dialRadius
        width: root.dialDiam
        height: root.dialDiam
        z: 12
        opacity: root.openP
        transform: Translate { x: (1.0 - root.openP) * (root.dialRadius * 0.80) }

        // Outer semi-disc backing
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Qt.rgba(10 / 255, 12 / 255, 18 / 255, 0.72)
            border.width: 1.5
            border.color: Qt.rgba(1, 1, 1, 0.14)
        }

        // Inner guide circle cleanly tucked inside the rainbow corridor
        Rectangle {
            anchors.centerIn: parent
            width: root.dialDiam * 0.515
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)
        }

        // Diamond pointer cleanly outside the active 9-o'clock card
        Rectangle {
            width: 12
            height: 12
            radius: 2
            rotation: 45
            x: root.dialRadius - root.orbitR - root.cardW * 0.62 - 18
            y: root.dialRadius - height / 2
            color: ThemeBackend.mauve
        }

        // Static-painted 11-Color Half-Circle Rainbow Arc tucked cleanly inside the open corridor
        // between innerHub (r=137) and focused card right edge (r=186) so zero cards ever overlap it!
        Canvas {
            id: rainbowArc
            anchors.centerIn: parent
            width: Math.round(root.dialDiam * 0.57)
            height: width
            z: 23
            readonly property bool supported: root.stage ? root.stage.colorFilterSupported : true
            property string activeColor: (root.stage && supported) ? root.stage.colorFilter : ""
            opacity: supported ? 1.0 : 0.24
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            onActiveColorChanged: requestPaint()
            onWidthChanged: requestPaint()
            Component.onCompleted: requestPaint()

            function hitColorIndex(px, py) {
                if (!supported) return -1;
                const dx = px - width / 2;
                const dy = py - height / 2;
                const dist = Math.hypot(dx, dy);
                const r = width * 0.415;
                if (Math.abs(dist - r) > 22) return -1;
                let deg = Math.atan2(dy, dx) * 180 / Math.PI;
                if (deg < 0) deg += 360;
                if (deg < 110 || deg > 250) return -1;
                const t = Math.max(0, Math.min(0.9999, (deg - 112) / (248 - 112)));
                return Math.floor(t * root.colorGroups.length);
            }

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const cx = width / 2, cy = height / 2;
                const r = width * 0.415;
                const startDeg = 112, endDeg = 248;
                const span = (endDeg - startDeg) / root.colorGroups.length;
                for (let i = 0; i < root.colorGroups.length; i++) {
                    const col = root.colorGroups[i];
                    const a0 = (startDeg + i * span + 0.6) * Math.PI / 180;
                    const a1 = (startDeg + (i + 1) * span - 0.6) * Math.PI / 180;
                    const isAct = col.name === activeColor;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, a0, a1, false);
                    ctx.strokeStyle = col.hex;
                    ctx.lineWidth = isAct ? 17 : 10;
                    ctx.lineCap = "butt";
                    ctx.stroke();
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: rainbowArc.supported
                cursorShape: Qt.PointingHandCursor
                property int pressedIdx: -1
                onPressed: (ev) => {
                    pressedIdx = rainbowArc.hitColorIndex(ev.x, ev.y);
                    if (pressedIdx < 0) ev.accepted = false;
                }
                onClicked: (ev) => {
                    const idx = rainbowArc.hitColorIndex(ev.x, ev.y);
                    const pick = idx >= 0 ? idx : pressedIdx;
                    if (pick >= 0 && root.stage && root.colorGroups[pick]) {
                        root.stage.pickColor(root.colorGroups[pick].name);
                    }
                    ev.accepted = true;
                }
            }
        }

        // Orbiting 7-slot modular ring pool along 180° left-facing half-circle
        Repeater {
            id: orbRep
            model: root.poolSize

            delegate: Item {
                id: orbSlot
                required property int index

                readonly property int vPos: root.stage ? root.stage.virtualPos : 0
                readonly property int count: root.stage ? root.stage.itemCount : 0
                readonly property int rel: {
                    let d = ((index - (vPos % root.poolSize)) + root.poolSize * 2) % root.poolSize;
                    if (d > root.halfPool) d -= root.poolSize;
                    return d;
                }
                readonly property var entry: {
                    void (root.stage ? root.stage.dataRev : 0);
                    return root.stage ? root.stage.itemForVirtual(vPos + rel) : null;
                }
                readonly property bool visibleSlot: {
                    if (count <= 0 || !entry) return false;
                    if (count === 1) return rel === 0;
                    if (count === 2) return rel === 0 || rel === 1;
                    return Math.abs(rel) <= Math.min(3, Math.floor(count / 2));
                }

                property int _prevRel: 99
                property bool animOn: true
                onRelChanged: {
                    if (_prevRel !== 99 && Math.abs(rel - _prevRel) > 2) {
                        animOn = false;
                        Qt.callLater(() => { orbSlot.animOn = true; });
                    }
                    _prevRel = rel;
                }

                readonly property real angleDeg: 180 + rel * 22
                readonly property real rad: angleDeg * Math.PI / 180

                width: root.cardW
                height: root.cardH
                x: root.dialRadius + Math.cos(rad) * root.orbitR - width / 2
                y: root.dialRadius + Math.sin(rad) * root.orbitR - height / 2
                z: rel === 0 ? 22 : (16 - Math.abs(rel))
                opacity: visibleSlot ? (rel === 0 ? 1.0 : Math.max(0.32, 0.92 - Math.abs(rel) * 0.2)) : 0.0
                visible: opacity > 0.01

                Behavior on x { enabled: orbSlot.animOn; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
                Behavior on y { enabled: orbSlot.animOn; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
                Behavior on opacity { enabled: orbSlot.animOn; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                readonly property alias cardHitItem: orbScale

                Item {
                    anchors.fill: parent
                    rotation: (orbSlot.angleDeg - 180) * 0.52
                    Behavior on rotation { enabled: orbSlot.animOn; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }

                    Item {
                        id: orbScale
                        anchors.fill: parent
                        scale: orbSlot.rel === 0 ? 1.24 : Math.max(0.78, 1.0 - Math.abs(orbSlot.rel) * 0.085)
                        Behavior on scale { enabled: orbSlot.animOn; NumberAnimation { duration: 360; easing.type: Easing.OutQuart } }

                        ShortcutMedia {
                            anchors.fill: parent
                            itemData: orbSlot.entry
                            cornerRadius: 12
                            pixelScale: root.stage ? root.stage.pixelScale : 1.0
                            decodeWidth: root.cardW * 1.4
                            decodeHeight: root.cardH * 1.4
                            veilOpacity: orbSlot.rel === 0 ? 0.0 : (orbCardMa.containsMouse ? 0.10 : 0.42)
                            borderWidth: orbSlot.rel === 0 ? 2.2 : 1.2
                            borderColor: orbSlot.rel === 0 ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.18)
                        }

                        MouseArea {
                            id: orbCardMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: orbSlot.visibleSlot
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (ev) => {
                                ev.accepted = true;
                                if (!root.stage || !orbSlot.entry) return;
                                if (orbSlot.rel === 0) root.stage.applyFromItem(orbSlot.entry, orbScale);
                                else root.stage.step(orbSlot.rel);
                            }
                        }
                    }
                }
            }
        }

        // Right-Edge Half-Circle Category Hub (4 curved category icons + 00 / 00 counter)
        Rectangle {
            id: innerHub
            anchors.centerIn: parent
            width: Math.round(root.dialDiam * 0.405)
            height: width
            radius: width / 2
            z: 24
            color: Qt.rgba(14 / 255, 17 / 255, 25 / 255, 0.94)
            border.width: 1.5
            border.color: Qt.alpha(ThemeBackend.mauve, 0.35)

            // True circular click-blocker (reject outside circle in onPressed so square corners never swallow rainbowArc clicks!)
            MouseArea {
                anchors.fill: parent
                onPressed: (ev) => {
                    const dx = ev.x - width / 2;
                    const dy = ev.y - height / 2;
                    if (Math.hypot(dx, dy) > width / 2) ev.accepted = false;
                }
                onClicked: (ev) => { ev.accepted = true; }
            }

            readonly property var angles: [228, 196, 164, 132]
            readonly property real iconR: width * 0.34

            Repeater {
                model: root.stage ? root.stage.categoryDefs : []
                delegate: Rectangle {
                    id: oCatBtn
                    required property var modelData
                    required property int index
                    readonly property bool selected: root.stage && root.stage.category === modelData.id
                    readonly property real rad: (innerHub.angles[index] || 180) * Math.PI / 180

                    width: Math.round(Scaler.s(38))
                    height: width
                    radius: width / 2
                    x: innerHub.width / 2 + Math.cos(rad) * innerHub.iconR - width / 2
                    y: innerHub.height / 2 + Math.sin(rad) * innerHub.iconR - height / 2
                    color: selected ? ThemeBackend.mauve : (oCatMa.containsMouse ? ThemeBackend.surface2 : Qt.rgba(28 / 255, 32 / 255, 44 / 255, 0.92))
                    border.width: selected ? 0 : 1
                    border.color: oCatMa.containsMouse ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.14)
                    Behavior on color { ColorAnimation { duration: 150 } }

                    Text {
                        anchors.centerIn: parent
                        text: oCatBtn.modelData.icon
                        font.family: ThemeBackend.iconFont
                        font.pixelSize: Math.round(Scaler.s(15))
                        color: oCatBtn.selected ? ThemeBackend.crust : (oCatMa.containsMouse ? "#ffffff" : "#c6cddc")
                    }

                    MouseArea {
                        id: oCatMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (ev) => {
                            ev.accepted = true;
                            if (root.stage) root.stage.setCategory(oCatBtn.modelData.id);
                        }
                    }
                }
            }

            // Crisp 00 / 00 counter nestled inside the hub's right-edge hollow
            Column {
                x: innerHub.width / 2 - Math.round(Scaler.s(48)) - width / 2
                y: innerHub.height / 2 - height / 2
                spacing: 3

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.stage && root.stage.itemCount > 0 ? String(root.stage.activeIndex + 1).padStart(2, "0") : "00"
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: Math.round(Scaler.s(19))
                    font.weight: Font.ExtraBold
                    color: ThemeBackend.mauve
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 18; height: 1.5; radius: 1
                    color: Qt.rgba(1, 1, 1, 0.24)
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.stage ? String(root.stage.itemCount).padStart(2, "0") : "00"
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: Math.round(Scaler.s(12))
                    font.weight: Font.Bold
                    color: ThemeBackend.subtext1
                }
            }
        }
    }
}
