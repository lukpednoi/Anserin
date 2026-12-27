import QtQuick
import QtQuick.Effects
import QtMultimedia
import "../../../"
import "."

// Style 5: Curved Cinema Ribbon (35mm Edition) — Clean, zero REEL text clutter.
// - Soft dual-tone Theater Ambilight backglow + floor light bar
// - Directional horizontal Film-Gate curtain wipe with luminous projector hairline (zero zoom!)
// - Advancing 35mm sprocket perforation rail + central Projector Gate brackets + 7-slot curved ribbon
Item {
    id: root
    anchors.fill: parent

    property var stage: null
    readonly property int poolSize: 7
    readonly property int halfPool: 3

    readonly property real screenW: Math.round(Math.max(480, Math.min(width * 0.46, 680)))
    readonly property real screenH: Math.round(screenW * 9 / 16 - 24)
    readonly property real thumbW: 152
    readonly property real thumbH: 86

    property int activeSlot: 0
    property string srcA: ""
    property string srcB: ""
    property string lastSrc: ""
    property bool wipeFromRight: true
    property real wipeProgress: 1.0
    property real sprocketOffset: 0
    readonly property var previewPlayer: (root.stage && root.stage.hostWin) ? root.stage.hostWin.shortcutPreviewPlayer : null
    readonly property bool playingCinVideo: !!(root.stage && root.stage.currentItem && root.stage.playingFileName === root.stage.currentItem.fileName)
    property bool cinVideoReady: false

    function _checkCinVideoReady() {
        if (!playingCinVideo || !previewPlayer) { cinVideoReady = false; return; }
        const sink = cinVidOut.videoSink;
        const hasSize = sink && sink.videoSize && sink.videoSize.width > 0 && sink.videoSize.height > 0;
        if (hasSize && previewPlayer.playbackState === MediaPlayer.PlayingState && previewPlayer.position > 0) {
            cinVideoReady = true;
        }
    }

    onPlayingCinVideoChanged: {
        if (!playingCinVideo) cinVideoReady = false;
        else _checkCinVideoReady();
    }

    Connections {
        target: root.previewPlayer
        enabled: root.playingCinVideo && root.previewPlayer !== null
        function onPositionChanged(pos) { if (pos > 0 && !root.cinVideoReady) root._checkCinVideoReady(); }
        function onPlaybackStateChanged() { root._checkCinVideoReady(); }
    }
    Connections {
        target: cinVidOut.videoSink
        enabled: root.playingCinVideo
        function onVideoSizeChanged() { root._checkCinVideoReady(); }
    }

    function activeCardItem() { return cinemaScreen; }

    function syncScreen(animate) {
        const cur = root.stage ? root.stage.itemForVirtual(root.stage.virtualPos) : null;
        const nextSrc = cur ? String(cur.isVideo ? (cur.posterUrl || cur.thumbUrl || "") : (cur.thumbUrl || cur.fileUrl || "")) : "";
        if (!nextSrc || nextSrc === lastSrc) return;
        lastSrc = nextSrc;

        const dir = root.stage ? root.stage.lastStepDir : 0;
        if (animate && dir !== 0) {
            sprocketOffset -= dir * 72;
            wipeFromRight = dir > 0;
            activeSlot = 1 - activeSlot;
            if (activeSlot === 0) srcA = nextSrc;
            else srcB = nextSrc;
            wipeProgress = 0.0;
            wipeAnim.restart();
        } else {
            activeSlot = 0;
            srcA = nextSrc;
            srcB = nextSrc;
            wipeProgress = 1.0;
        }
    }

    NumberAnimation {
        id: wipeAnim
        target: root
        property: "wipeProgress"
        from: 0.0
        to: 1.0
        duration: 360
        easing.type: Easing.OutQuart
    }

    Connections {
        target: root.stage
        enabled: root.stage !== null
        function onVirtualPosChanged() { root.syncScreen(true); }
        function onDataRevChanged() { root.syncScreen(false); }
        function onCurrentItemChanged() { root.syncScreen(false); }
    }
    Component.onCompleted: syncScreen(false)

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 8
        spacing: Math.round(Scaler.s(18))
        width: Math.min(root.width * 0.94, 1400)

        // ── Upper Cinema Projection Stage ──
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.screenW
            height: root.screenH + 14

            // Seamless true radial dual-tone Theater Ambilight (static-painted Canvas = 0% steady-state GPU)
            Canvas {
                id: ambilightCanvas
                anchors.centerIn: cinemaScreen
                width: root.screenW + 300
                height: root.screenH + 170
                visible: root.stage && root.stage.itemCount > 0
                property color c1: ThemeBackend.mauve
                property color c2: ThemeBackend.peach
                onC1Changed: requestPaint()
                onC2Changed: requestPaint()
                onWidthChanged: requestPaint()
                Component.onCompleted: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const g1 = ctx.createRadialGradient(width * 0.34, height * 0.48, 8, width * 0.34, height * 0.48, width * 0.34);
                    g1.addColorStop(0.0, Qt.rgba(c1.r, c1.g, c1.b, 0.30));
                    g1.addColorStop(0.55, Qt.rgba(c1.r, c1.g, c1.b, 0.10));
                    g1.addColorStop(1.0, Qt.rgba(c1.r, c1.g, c1.b, 0.0));
                    ctx.fillStyle = g1;
                    ctx.fillRect(0, 0, width, height);

                    const g2 = ctx.createRadialGradient(width * 0.66, height * 0.52, 8, width * 0.66, height * 0.52, width * 0.34);
                    g2.addColorStop(0.0, Qt.rgba(c2.r, c2.g, c2.b, 0.24));
                    g2.addColorStop(0.55, Qt.rgba(c2.r, c2.g, c2.b, 0.08));
                    g2.addColorStop(1.0, Qt.rgba(c2.r, c2.g, c2.b, 0.0));
                    ctx.fillStyle = g2;
                    ctx.fillRect(0, 0, width, height);
                }
            }

            Rectangle {
                id: cinemaScreen
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.screenW
                height: root.screenH
                radius: Math.min(ThemeBackend.borderRadius, 20)
                color: ThemeBackend.surface0
                scale: cinMa.containsMouse ? 1.012 : 1.0
                Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                Rectangle {
                    id: screenMask
                    anchors.fill: parent
                    radius: cinemaScreen.radius
                    visible: false
                    layer.enabled: true
                }

                Item {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: screenMask
                    }

                    // Outgoing base image
                    Image {
                        anchors.fill: parent
                        source: root.activeSlot === 0 ? root.srcB : root.srcA
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true; cache: true
                        sourceSize.width: Math.round(root.screenW * (root.stage ? root.stage.pixelScale : 1))
                        sourceSize.height: Math.round(root.screenH * (root.stage ? root.stage.pixelScale : 1))
                    }

                    // Incoming directional Film-Gate Curtain Wipe (pure horizontal clip, zero zoom!)
                    Item {
                        clip: true
                        y: 0
                        height: parent.height
                        x: root.wipeFromRight ? parent.width * (1.0 - root.wipeProgress) : 0
                        width: parent.width * root.wipeProgress

                        Image {
                            x: root.wipeFromRight ? -parent.x : 0
                            y: 0
                            width: cinemaScreen.width
                            height: cinemaScreen.height
                            source: root.activeSlot === 0 ? root.srcA : root.srcB
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true; cache: true
                            sourceSize.width: Math.round(root.screenW * (root.stage ? root.stage.pixelScale : 1))
                            sourceSize.height: Math.round(root.screenH * (root.stage ? root.stage.pixelScale : 1))
                        }
                    }

                    // Video preview layer on top when manually playing a video (zero-black-flash fade)
                    VideoOutput {
                        id: cinVidOut
                        anchors.fill: parent
                        fillMode: VideoOutput.PreserveAspectCrop
                        visible: root.playingCinVideo || opacity > 0.01
                        opacity: (root.playingCinVideo && root.cinVideoReady) ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    }

                    // Luminous projector wipe edge hairline
                    Rectangle {
                        visible: root.wipeProgress > 0.01 && root.wipeProgress < 0.99
                        y: 0; height: parent.height; width: 3
                        x: root.wipeFromRight ? parent.width * (1.0 - root.wipeProgress) : parent.width * root.wipeProgress
                        opacity: 1.0 - root.wipeProgress * 0.7
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.alpha(ThemeBackend.mauve, 0) }
                            GradientStop { position: 0.5; color: "#ffffff" }
                            GradientStop { position: 1.0; color: Qt.alpha(ThemeBackend.mauve, 0) }
                        }
                    }
                }

                // Crisp border ring
                Rectangle {
                    anchors.fill: parent
                    radius: cinemaScreen.radius
                    color: "transparent"
                    border.width: 2
                    border.color: ThemeBackend.mauve
                }

                MouseArea {
                    id: cinMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (ev) => {
                        ev.accepted = true;
                        if (root.stage && root.stage.currentItem) root.stage.applyFromItem(root.stage.currentItem, cinemaScreen);
                    }
                }

                ShortcutCardActions {
                    stage: root.stage
                    itemData: root.stage ? root.stage.currentItem : null
                    activeCard: root.stage && root.stage.currentItem !== null
                    isPlayingVideo: root.playingCinVideo
                    onToggleVideo: if (root.stage && root.stage.currentItem) root.stage.toggleVideoFor(root.stage.currentItem, cinVidOut)
                }
            }

            // Subtle theater stage floor reflection bar
            Rectangle {
                anchors.top: cinemaScreen.bottom
                anchors.topMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.round(root.screenW * 0.68)
                height: 3
                radius: 2
                opacity: 0.72
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.alpha(ThemeBackend.mauve, 0) }
                    GradientStop { position: 0.5; color: ThemeBackend.mauve }
                    GradientStop { position: 1.0; color: Qt.alpha(ThemeBackend.mauve, 0) }
                }
            }
        }

        // ── Lower 35mm Advancing Sprocket Film Rail + 7-Slot Curved Ribbon ──
        Item {
            id: railWrap
            width: parent.width
            height: 128

            // 35mm Film Chassis
            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 32
                anchors.rightMargin: 32
                anchors.topMargin: 4
                anchors.bottomMargin: 4
                radius: 16
                color: Qt.rgba(9 / 255, 11 / 255, 16 / 255, 0.76)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.11)
                clip: true

                // Top & bottom advancing sprocket rows (smooth GPU translate!)
                Row {
                    y: 5
                    x: ((root.sprocketOffset % 24) - 24)
                    spacing: 14
                    Behavior on x { NumberAnimation { duration: 360; easing.type: Easing.OutQuart } }
                    Repeater {
                        model: Math.ceil(railWrap.width / 24) + 4
                        Rectangle { width: 10; height: 8; radius: 2; color: Qt.rgba(1, 1, 1, 0.24) }
                    }
                }
                Row {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 5
                    x: ((root.sprocketOffset % 24) - 24)
                    spacing: 14
                    Behavior on x { NumberAnimation { duration: 360; easing.type: Easing.OutQuart } }
                    Repeater {
                        model: Math.ceil(railWrap.width / 24) + 4
                        Rectangle { width: 10; height: 8; radius: 2; color: Qt.rgba(1, 1, 1, 0.24) }
                    }
                }
            }

            // Central Projector Gate Brackets (4 corner L-bars)
            Item {
                anchors.centerIn: parent
                width: root.thumbW + 36
                height: root.thumbH + 22
                z: 26

                Rectangle { x: 0; y: 0; width: 16; height: 2.2; color: ThemeBackend.mauve }
                Rectangle { x: 0; y: 0; width: 2.2; height: 16; color: ThemeBackend.mauve }
                Rectangle { anchors.right: parent.right; y: 0; width: 16; height: 2.2; color: ThemeBackend.mauve }
                Rectangle { anchors.right: parent.right; y: 0; width: 2.2; height: 16; color: ThemeBackend.mauve }
                Rectangle { x: 0; anchors.bottom: parent.bottom; width: 16; height: 2.2; color: ThemeBackend.mauve }
                Rectangle { x: 0; anchors.bottom: parent.bottom; width: 2.2; height: 16; color: ThemeBackend.mauve }
                Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 16; height: 2.2; color: ThemeBackend.mauve }
                Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 2.2; height: 16; color: ThemeBackend.mauve }
            }

            // 7-Slot Modular Curved Film Ribbon
            Repeater {
                model: root.poolSize
                delegate: Item {
                    id: rSlot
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
                            Qt.callLater(() => { rSlot.animOn = true; });
                        }
                        _prevRel = rel;
                    }

                    width: root.thumbW
                    height: root.thumbH
                    x: (railWrap.width - width) / 2 + rel * 168
                    y: (railWrap.height - height) / 2 + Math.abs(rel) * Math.abs(rel) * 1.4
                    z: rel === 0 ? 20 : (14 - Math.abs(rel))
                    opacity: visibleSlot ? (rel === 0 ? 1.0 : Math.max(0.36, 0.90 - Math.abs(rel) * 0.16)) : 0.0
                    visible: opacity > 0.01

                    Behavior on x { enabled: rSlot.animOn; NumberAnimation { duration: 400; easing.type: Easing.OutQuart } }
                    Behavior on y { enabled: rSlot.animOn; NumberAnimation { duration: 400; easing.type: Easing.OutQuart } }
                    Behavior on opacity { enabled: rSlot.animOn; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                    Item {
                        anchors.fill: parent
                        transform: Rotation {
                            axis { x: 0; y: 1; z: 0 }
                            origin.x: rSlot.width / 2
                            origin.y: rSlot.height / 2
                            angle: -rSlot.rel * 11
                            Behavior on angle { enabled: rSlot.animOn; NumberAnimation { duration: 400; easing.type: Easing.OutQuart } }
                        }

                        Item {
                            anchors.fill: parent
                            scale: rSlot.rel === 0 ? 1.08 : Math.max(0.80, 1.0 - Math.abs(rSlot.rel) * 0.065)
                            Behavior on scale { enabled: rSlot.animOn; NumberAnimation { duration: 360; easing.type: Easing.OutQuart } }

                            ShortcutMedia {
                                anchors.fill: parent
                                itemData: rSlot.entry
                                cornerRadius: 10
                                pixelScale: root.stage ? root.stage.pixelScale : 1.0
                                decodeWidth: root.thumbW * 1.3
                                decodeHeight: root.thumbH * 1.3
                                veilOpacity: rSlot.rel === 0 ? 0.0 : (rMa.containsMouse ? 0.10 : 0.46)
                                borderWidth: rSlot.rel === 0 ? 2.0 : 1.2
                                borderColor: rSlot.rel === 0 ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.16)
                            }

                            MouseArea {
                                id: rMa
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: rSlot.visibleSlot
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (ev) => {
                                    ev.accepted = true;
                                    if (!root.stage || !rSlot.entry) return;
                                    if (rSlot.rel === 0) root.stage.applyFromItem(rSlot.entry, cinemaScreen);
                                    else root.stage.step(rSlot.rel);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
