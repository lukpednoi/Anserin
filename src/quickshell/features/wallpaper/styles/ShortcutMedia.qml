import QtQuick
import QtQuick.Effects
import QtMultimedia
import "../../../"

// GPU-friendly rounded wallpaper media card used across all 6 shortcut styles.
// Decodes thumbnail-first at exact monitor pixel scale (never 4K on preview cards).
Item {
    id: media

    property var itemData: null
    property real cornerRadius: 20
    property real pixelScale: 1.0
    property real decodeWidth: 720
    property real decodeHeight: 405
    property var previewPlayer: null
    property bool playingVideo: false
    property real veilOpacity: 0.0
    property color borderColor: Qt.rgba(1, 1, 1, 0.16)
    property real borderWidth: 1.5
    property bool circleMask: false

    property bool videoFrameReady: false

    function _checkVideoReady() {
        if (!playingVideo || !previewPlayer) { videoFrameReady = false; return; }
        const sink = vidOut.videoSink;
        const hasSize = sink && sink.videoSize && sink.videoSize.width > 0 && sink.videoSize.height > 0;
        if (hasSize && previewPlayer.playbackState === MediaPlayer.PlayingState && previewPlayer.position > 0) {
            videoFrameReady = true;
        }
    }

    onPlayingVideoChanged: {
        if (!playingVideo) videoFrameReady = false;
        else _checkVideoReady();
    }

    Connections {
        target: media.previewPlayer
        enabled: media.playingVideo && media.previewPlayer !== null
        function onPositionChanged(pos) { if (pos > 0 && !media.videoFrameReady) media._checkVideoReady(); }
        function onPlaybackStateChanged() { media._checkVideoReady(); }
    }
    Connections {
        target: vidOut.videoSink
        enabled: media.playingVideo
        function onVideoSizeChanged() { media._checkVideoReady(); }
    }

    readonly property string imageSrc: {
        if (!itemData) return "";
        if (itemData.isVideo) return String(itemData.posterUrl || "");
        return String(itemData.thumbUrl || itemData.fileUrl || "");
    }

    Rectangle {
        id: maskShape
        anchors.fill: parent
        radius: media.circleMask ? Math.min(width, height) / 2 : media.cornerRadius
        visible: false
        layer.enabled: true
    }

    Rectangle {
        anchors.fill: parent
        radius: media.circleMask ? Math.min(width, height) / 2 : media.cornerRadius
        color: ThemeBackend.surface0
    }

    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: maskShape
        }

        Image {
            id: img
            anchors.fill: parent
            source: media.imageSrc
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            mipmap: true
            sourceSize.width: Math.max(64, Math.round(media.decodeWidth * media.pixelScale))
            sourceSize.height: Math.max(64, Math.round(media.decodeHeight * media.pixelScale))
            opacity: status === Image.Ready ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }

        VideoOutput {
            id: vidOut
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectCrop
            visible: media.playingVideo || opacity > 0.01
            opacity: (media.playingVideo && media.videoFrameReady) ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            anchors.fill: parent
            color: "#080a10"
            opacity: media.veilOpacity
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: media.circleMask ? Math.min(width, height) / 2 : media.cornerRadius
        color: "transparent"
        border.color: media.borderColor
        border.width: media.borderWidth
        Behavior on border.color { ColorAnimation { duration: 180 } }
    }

    readonly property alias videoOutput: vidOut
}
