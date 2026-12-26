import QtQuick
import "../../../"
import "."

// Style 1: Tri-Wing Stage — Center 16:9 hero + Left & Right 50%-width / 50° half-turned 3D wings.
// Uses a 5-slot modular ring pool (O(1) GPU items regardless of wallpaper count) for locked 60 FPS.
Item {
    id: root
    anchors.fill: parent

    property var stage: null
    readonly property int poolSize: 5
    readonly property int halfPool: 2

    readonly property real centerW: Math.round(Math.max(460, Math.min(width * 0.43, 660)))
    readonly property real centerH: Math.round(centerW * 9 / 16)
    readonly property real wingW: Math.round(centerW * 0.50)
    readonly property real wingH: Math.round(centerH * 0.96)

    function activeCardItem() {
        for (let i = 0; i < poolRep.count; i++) {
            const it = poolRep.itemAt(i);
            if (it && it.rel === 0) return it.cardHitItem;
        }
        return root;
    }

    // Seamless radial accent halo behind the center card (static-painted Canvas = 0% steady-state GPU)
    Canvas {
        id: centerHaloCanvas
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 14
        width: root.centerW * 1.48
        height: root.centerH * 1.48
        visible: root.stage && root.stage.itemCount > 0
        property color haloColor: ThemeBackend.mauve
        onHaloColorChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Component.onCompleted: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            const cx = width / 2;
            const cy = height / 2;
            const r = Math.min(width, height) * 0.48;
            const g = ctx.createRadialGradient(cx, cy, 12, cx, cy, r);
            g.addColorStop(0.0, Qt.rgba(haloColor.r, haloColor.g, haloColor.b, 0.24));
            g.addColorStop(0.5, Qt.rgba(haloColor.r, haloColor.g, haloColor.b, 0.08));
            g.addColorStop(1.0, Qt.rgba(haloColor.r, haloColor.g, haloColor.b, 0.0));
            ctx.fillStyle = g;
            ctx.fillRect(0, 0, width, height);
        }
    }

    Repeater {
        id: poolRep
        model: root.poolSize

        delegate: Item {
            id: slot
            required property int index

            readonly property int vPos: root.stage ? root.stage.virtualPos : 0
            readonly property int count: root.stage ? root.stage.itemCount : 0
            readonly property int rel: {
                let d = ((index - (vPos % root.poolSize)) + root.poolSize * 2) % root.poolSize;
                if (d > root.halfPool) d -= root.poolSize;
                return d;
            }
            readonly property int itemVirtual: vPos + rel
            readonly property var entry: {
                void (root.stage ? root.stage.dataRev : 0);
                return root.stage ? root.stage.itemForVirtual(itemVirtual) : null;
            }
            readonly property bool slotAllowed: {
                if (count <= 0 || !entry) return false;
                if (count === 1) return rel === 0;
                if (count === 2) return rel === 0 || rel === 1;
                return Math.abs(rel) <= 1;
            }
            readonly property bool isCenter: rel === 0
            readonly property bool isWing: rel === -1 || rel === 1
            readonly property bool hovered: cardMa.containsMouse

            // Suppress cross-screen wrap animation when offscreen -2 <-> +2 recycles
            property int _prevRel: 99
            property bool animateMove: true
            onRelChanged: {
                if (_prevRel !== 99 && Math.abs(rel - _prevRel) > 2) {
                    animateMove = false;
                    Qt.callLater(() => { slot.animateMove = true; });
                }
                _prevRel = rel;
            }

            readonly property real targetW: isCenter ? root.centerW : root.wingW
            readonly property real targetH: isCenter ? root.centerH : root.wingH
            readonly property real targetX: {
                const cx = root.width / 2;
                if (rel === 0) return cx - root.centerW / 2;
                if (rel === -1) return cx - root.centerW * (hovered ? 0.775 : 0.795) - root.wingW / 2;
                if (rel === 1)  return cx + root.centerW * (hovered ? 0.775 : 0.795) - root.wingW / 2;
                if (rel === -2) return cx - root.centerW * 1.04 - root.wingW / 2;
                return cx + root.centerW * 1.04 - root.wingW / 2;
            }
            readonly property real targetY: (root.height / 2) - targetH / 2 + 8

            width: targetW
            height: targetH
            x: targetX
            y: targetY
            z: isCenter ? 30 : (isWing ? 18 : 4)
            opacity: slotAllowed ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on x { enabled: slot.animateMove; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
            Behavior on y { enabled: slot.animateMove; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
            Behavior on width { enabled: slot.animateMove; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
            Behavior on height { enabled: slot.animateMove; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
            Behavior on opacity { enabled: slot.animateMove; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            readonly property alias cardHitItem: scaleWrap

            // Nested GPU wrapper 1: 3D Y-axis half-turn Rotation (locked 50°)
            Item {
                anchors.fill: parent
                transform: Rotation {
                    axis { x: 0; y: 1; z: 0 }
                    origin.x: slot.rel < 0 ? slot.width : (slot.rel > 0 ? 0 : slot.width / 2)
                    origin.y: slot.height / 2
                    angle: {
                        if (slot.rel === 0) return 0;
                        if (slot.rel === -1) return slot.hovered ? -38 : -50;
                        if (slot.rel === 1)  return slot.hovered ? 38 : 50;
                        return slot.rel < 0 ? -74 : 74;
                    }
                    Behavior on angle { enabled: slot.animateMove; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
                }

                // Nested GPU wrapper 2: Hover scale + Media
                Item {
                    id: scaleWrap
                    anchors.fill: parent
                    scale: slot.isCenter ? (slot.hovered ? 1.016 : 1.0) : (slot.isWing ? (slot.hovered ? 1.03 : 1.0) : 0.82)
                    Behavior on scale { enabled: slot.animateMove; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                    ShortcutMedia {
                        id: media
                        anchors.fill: parent
                        itemData: slot.entry
                        cornerRadius: Math.min(ThemeBackend.borderRadius, 22)
                        pixelScale: root.stage ? root.stage.pixelScale : 1.0
                        decodeWidth: slot.isCenter ? root.centerW : root.wingW
                        decodeHeight: slot.isCenter ? root.centerH : root.wingH
                        previewPlayer: (root.stage && root.stage.hostWin) ? root.stage.hostWin.shortcutPreviewPlayer : null
                        playingVideo: !!(slot.isCenter && root.stage && slot.entry && root.stage.playingFileName === slot.entry.fileName)
                        veilOpacity: slot.isCenter ? 0.0 : (slot.hovered ? 0.16 : 0.38)
                        borderWidth: slot.isCenter ? 1.8 : 1.2
                        borderColor: slot.isCenter
                            ? (slot.hovered ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.24))
                            : Qt.rgba(1, 1, 1, 0.14)
                    }

                    // Inner edge specular highlight on half-turned wings
                    Rectangle {
                        visible: slot.isWing
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: slot.rel === -1 ? parent.right : undefined
                        anchors.left: slot.rel === 1 ? parent.left : undefined
                        width: 24
                        radius: Math.min(ThemeBackend.borderRadius, 22)
                        opacity: 0.45
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: slot.rel === 1 ? Qt.alpha(ThemeBackend.mauve, 0.45) : Qt.alpha(ThemeBackend.mauve, 0) }
                            GradientStop { position: 1.0; color: slot.rel === -1 ? Qt.alpha(ThemeBackend.mauve, 0.45) : Qt.alpha(ThemeBackend.mauve, 0) }
                        }
                    }

                    MouseArea {
                        id: cardMa
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: slot.slotAllowed
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (ev) => {
                            ev.accepted = true;
                            if (!root.stage || !slot.entry) return;
                            if (slot.isCenter) root.stage.applyFromItem(slot.entry, scaleWrap);
                            else if (slot.rel === -1) root.stage.step(-1);
                            else if (slot.rel === 1) root.stage.step(1);
                        }
                    }

                    ShortcutCardActions {
                        stage: root.stage
                        itemData: slot.entry
                        activeCard: slot.isCenter && slot.slotAllowed
                        isPlayingVideo: media.playingVideo
                        onToggleVideo: if (root.stage && slot.entry) root.stage.toggleVideoFor(slot.entry, media.videoOutput)
                    }
                }
            }
        }
    }
}
