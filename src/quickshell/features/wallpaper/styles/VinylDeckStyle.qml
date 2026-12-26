import QtQuick
import "../../../"
import "."

// Style 3: Vinyl Deck — 3D stacked collector sleeve crate + peeking spinning vinyl record + laser tonearm.
// Uses a 5-slot modular ring pool (O(1) items) and strictly gates RotationAnimation on visible && active.
Item {
    id: root
    anchors.fill: parent

    property var stage: null
    readonly property int poolSize: 5
    readonly property int halfPool: 2

    readonly property real sleeveW: Math.round(Math.max(400, Math.min(width * 0.34, 490)))
    readonly property real sleeveH: Math.round(sleeveW * 0.74)
    readonly property real discDiam: Math.round(sleeveH * 0.92)
    property bool hoveredAssembly: false

    function activeCardItem() {
        return discCarrier;
    }

    Item {
        id: assembly
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 8
        width: root.sleeveW + root.discDiam * 0.65
        height: root.sleeveH + 40

        // Peeking Spinning Vinyl Disc behind the front sleeve
        Item {
            id: discCarrier
            width: root.discDiam
            height: root.discDiam
            x: (assembly.width - root.discDiam) / 2 + (root.hoveredAssembly ? root.sleeveW * 0.36 : root.sleeveW * 0.30)
            y: (assembly.height - root.discDiam) / 2
            z: 14
            Behavior on x { NumberAnimation { duration: 360; easing.type: Easing.OutQuart } }

            Item {
                id: discSpinWrap
                anchors.fill: parent

                RotationAnimation on rotation {
                    from: 0; to: 360
                    duration: 8000
                    loops: Animation.Infinite
                    running: root.visible && root.stage !== null && root.stage.active && root.stage.itemCount > 0
                }

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "#0b0d12"
                    border.width: 2
                    border.color: Qt.rgba(1, 1, 1, 0.16)

                    // Subtle vinyl groove rings (pure GPU borders)
                    Repeater {
                        model: 5
                        delegate: Rectangle {
                            required property int index
                            anchors.centerIn: parent
                            width: parent.width * (0.88 - index * 0.11)
                            height: width
                            radius: width / 2
                            color: "transparent"
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.055)
                        }
                    }

                    // Circular wallpaper center label
                    ShortcutMedia {
                        anchors.centerIn: parent
                        width: Math.round(parent.width * 0.38)
                        height: width
                        circleMask: true
                        itemData: root.stage ? root.stage.currentItem : null
                        pixelScale: root.stage ? root.stage.pixelScale : 1.0
                        decodeWidth: width * 1.4
                        decodeHeight: height * 1.4
                        borderWidth: 2.2
                        borderColor: ThemeBackend.mauve
                    }

                    // Center spindle hole
                    Rectangle {
                        anchors.centerIn: parent
                        width: 14; height: 14; radius: 7
                        color: "#0d1016"
                        border.width: 2
                        border.color: Qt.rgba(1, 1, 1, 0.65)
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.hoveredAssembly = true
                onExited: root.hoveredAssembly = false
                onClicked: (ev) => {
                    ev.accepted = true;
                    if (root.stage && root.stage.currentItem) root.stage.applyFromItem(root.stage.currentItem, discCarrier);
                }
            }
        }

        // Futuristic Metallic Laser Tonearm
        Item {
            id: tonearm
            width: 80; height: Math.round(root.discDiam * 0.64)
            x: discCarrier.x + root.discDiam - 38
            y: discCarrier.y - 10
            z: 28
            transform: Rotation {
                origin.x: 54; origin.y: 22
                angle: root.hoveredAssembly ? 25 : 18
                Behavior on angle { NumberAnimation { duration: 320; easing.type: Easing.OutQuart } }
            }

            Rectangle {
                x: 38; y: 6; width: 32; height: 32; radius: 16
                color: "#1b202c"; border.width: 1.5; border.color: Qt.rgba(1, 1, 1, 0.24)
            }
            Rectangle {
                x: 52; y: 22; width: 4; height: tonearm.height - 40; radius: 2
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#cfd6e8" }
                    GradientStop { position: 1.0; color: "#69738a" }
                }
            }
            Rectangle {
                x: 46; y: tonearm.height - 26; width: 16; height: 24; radius: 4
                rotation: 16
                color: "#171b24"; border.width: 1.6; border.color: ThemeBackend.mauve
            }
        }

        // 3D Stacked Collector Sleeves (5-slot modular ring pool)
        Item {
            id: crate
            width: root.sleeveW
            height: root.sleeveH
            x: (assembly.width - root.sleeveW) / 2 - root.discDiam * 0.22
            y: (assembly.height - root.sleeveH) / 2
            z: 22

            Repeater {
                id: vRep
                model: root.poolSize

                delegate: Item {
                    id: vSlot
                    required property int index

                    readonly property int vPos: root.stage ? root.stage.virtualPos : 0
                    readonly property int count: root.stage ? root.stage.itemCount : 0
                    readonly property int rel: {
                        let d = ((index - (vPos % root.poolSize)) + root.poolSize * 2) % root.poolSize;
                        if (d > 1) d -= root.poolSize; // maps to -3, -2, -1, 0, +1
                        return d;
                    }
                    readonly property var entry: {
                        void (root.stage ? root.stage.dataRev : 0);
                        return root.stage ? root.stage.itemForVirtual(vPos + rel) : null;
                    }
                    readonly property bool visibleSlot: {
                        if (count <= 0 || !entry) return false;
                        if (rel === 1) return false; // offscreen incoming/exiting
                        if (count === 1) return rel === 0;
                        return rel <= 0 && Math.abs(rel) < Math.min(4, count);
                    }

                    property int _prevRel: 99
                    property bool animOn: true
                    onRelChanged: {
                        if (_prevRel !== 99 && Math.abs(rel - _prevRel) > 2) {
                            animOn = false;
                            Qt.callLater(() => { vSlot.animOn = true; });
                        }
                        _prevRel = rel;
                    }

                    width: root.sleeveW
                    height: root.sleeveH
                    x: rel === 0 ? (vMa.containsMouse ? -6 : 0) : (rel === 1 ? 110 : rel * 70)
                    y: rel === 0 ? (vMa.containsMouse ? -3 : 0) : (rel === 1 ? 38 : rel * 16)
                    z: rel === 1 ? 34 : (30 + rel * 6)
                    opacity: visibleSlot ? (rel === 0 ? 1.0 : Math.max(0.28, 1.0 + rel * 0.24)) : 0.0
                    visible: opacity > 0.01

                    Behavior on x { enabled: vSlot.animOn; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
                    Behavior on y { enabled: vSlot.animOn; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
                    Behavior on opacity { enabled: vSlot.animOn; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                    // Nested GPU wrapper 1: 3D tilt
                    Item {
                        anchors.fill: parent
                        transform: Rotation {
                            axis { x: 0; y: 1; z: 0 }
                            origin.x: vSlot.width / 2
                            origin.y: vSlot.height / 2
                            angle: vSlot.rel === 0 ? (vMa.containsMouse ? 8 : 4) : (vSlot.rel === 1 ? -12 : 4 - vSlot.rel * 8)
                            Behavior on angle { enabled: vSlot.animOn; NumberAnimation { duration: 420; easing.type: Easing.OutQuart } }
                        }

                        // Nested GPU wrapper 2: Scale + Media
                        Item {
                            id: vScale
                            anchors.fill: parent
                            scale: vSlot.rel === 0 ? (vMa.containsMouse ? 1.015 : 1.0) : (vSlot.rel === 1 ? 1.04 : Math.max(0.74, 1.0 + vSlot.rel * 0.08))
                            Behavior on scale { enabled: vSlot.animOn; NumberAnimation { duration: 380; easing.type: Easing.OutQuart } }

                            ShortcutMedia {
                                id: vMedia
                                anchors.fill: parent
                                itemData: vSlot.entry
                                cornerRadius: Math.min(ThemeBackend.borderRadius, 20)
                                pixelScale: root.stage ? root.stage.pixelScale : 1.0
                                decodeWidth: root.sleeveW
                                decodeHeight: root.sleeveH
                                previewPlayer: (root.stage && root.stage.hostWin) ? root.stage.hostWin.shortcutPreviewPlayer : null
                                playingVideo: !!(vSlot.rel === 0 && root.stage && vSlot.entry && root.stage.playingFileName === vSlot.entry.fileName)
                                veilOpacity: vSlot.rel === 0 ? 0.0 : Math.min(0.75, Math.abs(vSlot.rel) * 0.25)
                                borderWidth: vSlot.rel === 0 ? 1.8 : 1.2
                                borderColor: vSlot.rel === 0 ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.16)
                            }

                            MouseArea {
                                id: vMa
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: vSlot.visibleSlot
                                cursorShape: Qt.PointingHandCursor
                                onEntered: if (vSlot.rel === 0) root.hoveredAssembly = true
                                onExited: if (vSlot.rel === 0) root.hoveredAssembly = false
                                onClicked: (ev) => {
                                    ev.accepted = true;
                                    if (!root.stage || !vSlot.entry) return;
                                    if (vSlot.rel === 0) root.stage.applyFromItem(vSlot.entry, discCarrier);
                                    else root.stage.step(vSlot.rel);
                                }
                            }

                            ShortcutCardActions {
                                stage: root.stage
                                itemData: vSlot.entry
                                activeCard: vSlot.rel === 0 && vSlot.visibleSlot
                                isPlayingVideo: vMedia.playingVideo
                                onToggleVideo: if (root.stage && vSlot.entry) root.stage.toggleVideoFor(vSlot.entry, vMedia.videoOutput)
                            }
                        }
                    }
                }
            }
        }
    }
}
