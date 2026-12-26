import QtQuick
import "../../../"
import "."

// Style 6: Glass Stack Toss — Centered 3D tactile deck where scrolling tosses the top card off-side.
// Clean, zero UP NEXT pill clutter; 5-slot modular ring pool for locked 60 FPS.
Item {
    id: root
    anchors.fill: parent

    property var stage: null
    readonly property int poolSize: 5

    readonly property real cardW: Math.round(Math.max(460, Math.min(width * 0.43, 640)))
    readonly property real cardH: Math.round(cardW * 9 / 16)

    function activeCardItem() {
        for (let i = 0; i < sRep.count; i++) {
            const it = sRep.itemAt(i);
            if (it && it.rel === 0) return it.cardHitItem;
        }
        return root;
    }

    Item {
        id: deckHost
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 4
        width: root.cardW
        height: root.cardH

        Repeater {
            id: sRep
            model: root.poolSize

            delegate: Item {
                id: sSlot
                required property int index

                readonly property int vPos: root.stage ? root.stage.virtualPos : 0
                readonly property int count: root.stage ? root.stage.itemCount : 0
                readonly property int rel: {
                    // Maps ring slots cleanly to: -1 (tossed left), 0 (top hero), +1, +2, +3 (staggered underneath)
                    let d = ((index - (vPos % root.poolSize)) + root.poolSize * 2) % root.poolSize;
                    if (d === root.poolSize - 1) d = -1;
                    return d;
                }
                readonly property var entry: {
                    void (root.stage ? root.stage.dataRev : 0);
                    return root.stage ? root.stage.itemForVirtual(vPos + rel) : null;
                }
                readonly property bool visibleSlot: {
                    if (count <= 0 || !entry) return false;
                    if (rel === -1) return false; // tossed away (fades to 0)
                    return rel >= 0 && rel < Math.min(4, count);
                }
                readonly property bool isTop: rel === 0
                readonly property bool hov: sMa.containsMouse

                property int _prevRel: 99
                property bool animOn: true
                onRelChanged: {
                    if (_prevRel !== 99 && Math.abs(rel - _prevRel) > 2) {
                        animOn = false;
                        Qt.callLater(() => { sSlot.animOn = true; });
                    }
                    _prevRel = rel;
                }

                readonly property real ox: {
                    if (rel === -1) return -430;
                    if (rel === 0)  return 0;
                    if (rel === 1)  return 38;
                    if (rel === 2)  return -42;
                    return 52;
                }
                readonly property real oy: {
                    if (rel === -1) return -46;
                    if (rel === 0)  return hov ? -6 : 0;
                    if (rel === 1)  return 16;
                    if (rel === 2)  return 28;
                    return 40;
                }

                width: root.cardW
                height: root.cardH
                x: ox
                y: oy
                z: rel === -1 ? 36 : (30 - rel * 6)
                opacity: visibleSlot ? (rel === 0 ? 1.0 : Math.max(0.48, 1.0 - rel * 0.16)) : 0.0
                visible: opacity > 0.01

                Behavior on x { enabled: sSlot.animOn; NumberAnimation { duration: 460; easing.type: Easing.OutQuart } }
                Behavior on y { enabled: sSlot.animOn; NumberAnimation { duration: 460; easing.type: Easing.OutQuart } }
                Behavior on opacity { enabled: sSlot.animOn; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

                readonly property alias cardHitItem: sScale

                // Nested GPU wrapper 1: Staggered 2D Z tilt (and dramatic toss angle on -1)
                Item {
                    anchors.fill: parent
                    rotation: {
                        if (sSlot.rel === -1) return -18;
                        if (sSlot.rel === 0)  return 0;
                        if (sSlot.rel === 1)  return 4.6;
                        if (sSlot.rel === 2)  return -5.6;
                        return 7.2;
                    }
                    Behavior on rotation { enabled: sSlot.animOn; NumberAnimation { duration: 460; easing.type: Easing.OutQuart } }

                    // Nested GPU wrapper 2: Scale + Media
                    Item {
                        id: sScale
                        anchors.fill: parent
                        scale: sSlot.isTop ? (sSlot.hov ? 1.016 : 1.0) : (sSlot.rel === -1 ? 0.90 : Math.max(0.84, 1.0 - sSlot.rel * 0.05))
                        Behavior on scale { enabled: sSlot.animOn; NumberAnimation { duration: 400; easing.type: Easing.OutQuart } }

                        ShortcutMedia {
                            id: sMedia
                            anchors.fill: parent
                            itemData: sSlot.entry
                            cornerRadius: Math.min(ThemeBackend.borderRadius, 22)
                            pixelScale: root.stage ? root.stage.pixelScale : 1.0
                            decodeWidth: root.cardW
                            decodeHeight: root.cardH
                            previewPlayer: (root.stage && root.stage.hostWin) ? root.stage.hostWin.shortcutPreviewPlayer : null
                            playingVideo: !!(sSlot.isTop && root.stage && sSlot.entry && root.stage.playingFileName === sSlot.entry.fileName)
                            veilOpacity: sSlot.isTop ? 0.0 : Math.min(0.76, sSlot.rel * 0.28)
                            borderWidth: sSlot.isTop ? 2.0 : 1.2
                            borderColor: sSlot.isTop ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.18)
                        }

                        MouseArea {
                            id: sMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: sSlot.visibleSlot
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (ev) => {
                                ev.accepted = true;
                                if (!root.stage || !sSlot.entry) return;
                                if (sSlot.isTop) root.stage.applyFromItem(sSlot.entry, sScale);
                                else root.stage.step(1);
                            }
                        }

                        ShortcutCardActions {
                            stage: root.stage
                            itemData: sSlot.entry
                            activeCard: sSlot.isTop && sSlot.visibleSlot
                            isPlayingVideo: sMedia.playingVideo
                            onToggleVideo: if (root.stage && sSlot.entry) root.stage.toggleVideoFor(sSlot.entry, sMedia.videoOutput)
                        }
                    }
                }
            }
        }
    }
}
