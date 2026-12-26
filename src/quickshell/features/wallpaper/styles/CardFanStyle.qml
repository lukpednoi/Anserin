import QtQuick
import "../../../"
import "."

// Style 4: Kinetic Card Fan — 7-card fanned collector hand where the focused card leaps dramatically upward.
Item {
    id: root
    anchors.fill: parent

    property var stage: null
    readonly property int poolSize: 7
    readonly property int halfPool: 3

    readonly property real baseW: Math.round(Math.max(320, Math.min(width * 0.28, 430)))
    readonly property real baseH: Math.round(baseW * 9 / 16)

    function activeCardItem() {
        for (let i = 0; i < fanRep.count; i++) {
            const it = fanRep.itemAt(i);
            if (it && it.rel === 0) return it.cardHitItem;
        }
        return root;
    }

    Repeater {
        id: fanRep
        model: root.poolSize

        delegate: Item {
            id: fSlot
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
            readonly property bool isCenter: rel === 0
            readonly property bool hov: fMa.containsMouse

            property int _prevRel: 99
            property bool animOn: true
            onRelChanged: {
                if (_prevRel !== 99 && Math.abs(rel - _prevRel) > 2) {
                    animOn = false;
                    Qt.callLater(() => { fSlot.animOn = true; });
                }
                _prevRel = rel;
            }

            readonly property real ox: {
                if (rel === 0) return 0;
                const s = rel < 0 ? -1 : 1;
                const a = Math.abs(rel);
                if (a === 1) return s * (hov ? 260 : 248);
                if (a === 2) return s * (hov ? 448 : 434);
                return s * 572;
            }
            readonly property real oy: {
                if (rel === 0) return hov ? -68 : -60;
                const a = Math.abs(rel);
                if (a === 1) return hov ? 4 : 26;
                if (a === 2) return hov ? 50 : 74;
                return 126;
            }

            width: root.baseW
            height: root.baseH
            x: (root.width - width) / 2 + ox
            y: (root.height * 0.55) - height / 2 + oy
            z: isCenter ? 32 : (24 - Math.abs(rel) * 5)
            opacity: visibleSlot ? (isCenter ? 1.0 : Math.max(0.42, 1.0 - Math.abs(rel) * 0.18)) : 0.0
            visible: opacity > 0.01

            Behavior on x { enabled: fSlot.animOn; NumberAnimation { duration: 430; easing.type: Easing.OutQuart } }
            Behavior on y { enabled: fSlot.animOn; NumberAnimation { duration: 430; easing.type: Easing.OutQuart } }
            Behavior on opacity { enabled: fSlot.animOn; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            readonly property alias cardHitItem: fScale

            // Nested GPU wrapper 1: Fan rotation around bottom-center pivot
            Item {
                anchors.fill: parent
                transform: Rotation {
                    origin.x: fSlot.width / 2
                    origin.y: fSlot.height * 1.25
                    angle: fSlot.isCenter ? 0 : (fSlot.rel * (fSlot.hov ? 9.5 : 11.2))
                    Behavior on angle { enabled: fSlot.animOn; NumberAnimation { duration: 430; easing.type: Easing.OutQuart } }
                }

                // Nested GPU wrapper 2: Pop scale + Media
                Item {
                    id: fScale
                    anchors.fill: parent
                    scale: fSlot.isCenter ? (fSlot.hov ? 1.28 : 1.25) : Math.max(0.76, (fSlot.hov ? 0.96 : 0.92) - (Math.abs(fSlot.rel) - 1) * 0.08)
                    Behavior on scale { enabled: fSlot.animOn; NumberAnimation { duration: 380; easing.type: Easing.OutQuart } }

                    ShortcutMedia {
                        id: fMedia
                        anchors.fill: parent
                        itemData: fSlot.entry
                        cornerRadius: Math.min(ThemeBackend.borderRadius, 20)
                        pixelScale: root.stage ? root.stage.pixelScale : 1.0
                        decodeWidth: fSlot.isCenter ? root.baseW * 1.3 : root.baseW
                        decodeHeight: fSlot.isCenter ? root.baseH * 1.3 : root.baseH
                        previewPlayer: (root.stage && root.stage.hostWin) ? root.stage.hostWin.shortcutPreviewPlayer : null
                        playingVideo: !!(fSlot.isCenter && root.stage && fSlot.entry && root.stage.playingFileName === fSlot.entry.fileName)
                        veilOpacity: fSlot.isCenter ? 0.0 : (fSlot.hov ? 0.14 : 0.42)
                        borderWidth: fSlot.isCenter ? 2.0 : 1.2
                        borderColor: fSlot.isCenter ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.16)
                    }

                    MouseArea {
                        id: fMa
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: fSlot.visibleSlot
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (ev) => {
                            ev.accepted = true;
                            if (!root.stage || !fSlot.entry) return;
                            if (fSlot.isCenter) root.stage.applyFromItem(fSlot.entry, fScale);
                            else root.stage.step(fSlot.rel);
                        }
                    }

                    ShortcutCardActions {
                        stage: root.stage
                        itemData: fSlot.entry
                        activeCard: fSlot.isCenter && fSlot.visibleSlot
                        isPlayingVideo: fMedia.playingVideo
                        onToggleVideo: if (root.stage && fSlot.entry) root.stage.toggleVideoFor(fSlot.entry, fMedia.videoOutput)
                    }
                }
            }
        }
    }
}
