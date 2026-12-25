import QtQuick
import QtQuick.Effects
import QtMultimedia
import "../../"
import "../../ui"

Item {
    id: delegateRoot

    property var hostWin: null
    property var previewPlayer: null
    property int itemIndex: 0
    property string safeFileName: ""
    property string itemFileUrl: ""
    property string itemPosterUrl: ""
    property var itemIsVideoRaw: undefined

    property bool isFailed: false

    function handleFailedImage() {
        if (delegateRoot.isFailed) return;
        delegateRoot.isFailed = true;
        if (hostWin) hostWin.removeFailedWallpaper(delegateRoot.safeFileName);
    }

    ListView.onPooled: {
        imageRetryTimer.stop();
        if (delegateRoot.isPlayingVideo || (previewPlayer && previewPlayer.videoOutput === previewOutput)) {
            if (hostWin) hostWin.resetPreviewPlayer();
            delegateRoot.isPlayingVideo = false;
        }
    }

    ListView.onReused: {
        delegateRoot.isPlayingVideo = false;
        delegateRoot.isFailed = false;
        paperImage.retryCount = 0;
    }

    // the small copy Anserin core's indexer made (decodes far faster than the full picture), else the picture
    readonly property string itemThumbUrl: {
        const e = hostWin && hostWin.thumbLookup ? hostWin.thumbLookup[safeFileName] : null;
        return e && e.thumbUrl ? String(e.thumbUrl) : "";
    }
    readonly property bool isVideo: (itemIsVideoRaw !== undefined && itemIsVideoRaw !== null) ? !!itemIsVideoRaw : (safeFileName.toLowerCase().match(/\.(mp4|mkv|mov|webm)$/) !== null || safeFileName.startsWith("000_"))
    readonly property bool isAnserin: AnserinWallpapers.isAnserinPath(safeFileName) || (hostWin && hostWin.currentFilter === "Anserin")

    readonly property bool isCurrent: ListView.isCurrentItem && hostWin && !hostWin.isScrollingBlocked
    readonly property bool isFakeSelected: hostWin && hostWin.isScrollingBlocked && itemIndex === 0
    readonly property bool isVisuallyEnlarged: isCurrent || isFakeSelected

    readonly property int dist: Math.abs(itemIndex - ((hostWin && hostWin.isScrollingBlocked) ? 0 : ((hostWin && hostWin.activeView) ? hostWin.activeView.currentIndex : 0)))
    readonly property real sideScale: Math.max(0.58, Math.pow(0.88, Math.max(0, dist - 1)))
    readonly property real sideOpacity: 1.0

    readonly property real dynamicRadius: {
        let baseR = ThemeBackend.borderRadius;
        if (baseR <= 0) return 0;
        let k = Math.min(1.0, Math.pow(baseR / 48, 2));
        let decay = Math.max(0.45, Math.pow(0.85, dist));
        return baseR * (1.0 - k * (1.0 - decay));
    }

    readonly property real itemW: hostWin ? hostWin.itemWidth : 400
    readonly property real itemH: hostWin ? hostWin.itemHeight : 250
    readonly property real cellWidth: isVisuallyEnlarged ? (itemW * 1.5 + (hostWin ? hostWin.s(4) : 4)) : (itemW * 0.48 * sideScale)
    readonly property real targetWidth: isVisuallyEnlarged ? (itemW * 1.5) : (itemW * 0.48 * sideScale)
    readonly property real targetHeight: isVisuallyEnlarged ? (itemH + (hostWin ? hostWin.s(30) : 30)) : (itemH * Math.max(0.62, Math.pow(0.90, Math.max(0, dist - 1))))
    property bool isPlayingVideo: false

    function toggleVideoPlay() {
        if (!hostWin || !previewPlayer) return;
        if (isPlayingVideo) {
            hostWin.resetPreviewPlayer();
            isPlayingVideo = false;
        } else {
            hostWin.resetPreviewPlayer();
            previewPlayer.videoOutput = previewOutput;
            previewPlayer.source = delegateRoot.itemFileUrl !== "" ? delegateRoot.itemFileUrl : ("file://" + hostWin.srcDir + "/" + hostWin.getOriginalFileName(delegateRoot.safeFileName));
            isPlayingVideo = true;
            previewPlayer.play();
        }
    }

    onIsVisuallyEnlargedChanged: {
        if (!isVisuallyEnlarged) {
            if (previewPlayer && previewPlayer.videoOutput === previewOutput && hostWin) {
                hostWin.resetPreviewPlayer();
            }
            isPlayingVideo = false;
        }
    }

    readonly property bool isRemoving: hostWin && hostWin.removingFavoriteKey !== "" && hostWin.getCleanBaseName(safeFileName) === hostWin.removingFavoriteKey
    width: (isFailed || (isRemoving && hostWin && hostWin.collapsingFavorite)) ? 0 : cellWidth
    visible: (opacity > 0.01) && !isFailed
    opacity: isFailed ? 0.0 : sideOpacity
    height: isFailed ? 0 : targetHeight
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    anchors.verticalCenterOffset: hostWin ? hostWin.s(25) : 25
    z: isVisuallyEnlarged ? 100 : Math.max(1, 50 - dist)

    Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    Behavior on width { enabled: hostWin ? (hostWin.initialFocusSet && !hostWin.isModelChanging && !hostWin.isFilterAnimating) : false; NumberAnimation { duration: isRemoving ? 280 : 400; easing.type: Easing.OutCubic } }
    Behavior on height { enabled: hostWin ? (hostWin.initialFocusSet && !hostWin.isModelChanging && !hostWin.isFilterAnimating) : false; NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }

    Item {
        id: skewedWrapper
        anchors.centerIn: parent

        readonly property real targetCenterIndex: (delegateRoot.hostWin && delegateRoot.hostWin.isScrollingBlocked) ? 0 : ((delegateRoot.hostWin && delegateRoot.hostWin.activeView) ? delegateRoot.hostWin.activeView.currentIndex : 0)
        anchors.horizontalCenterOffset: -((delegateRoot.hostWin ? delegateRoot.hostWin.skewFactor : 0) * height) / 2

        property real targetPadding: 0
        Behavior on targetPadding { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }

        width: parent.width - targetPadding
        height: parent ? parent.height : 0
        opacity: delegateRoot.isRemoving ? 0.0 : 1.0
        scale: delegateRoot.isRemoving ? 0.85 : 1.0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.InOutQuad } }
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.InOutQuad } }
        transform: Matrix4x4 { property real s: delegateRoot.hostWin ? delegateRoot.hostWin.skewFactor : 0; matrix: Qt.matrix4x4(1, s, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

        MouseArea {
            anchors.fill: parent
            enabled: delegateRoot.hostWin ? (!delegateRoot.hostWin.isScrollingBlocked && !delegateRoot.hostWin.isApplying && !delegateRoot.isFailed) : false
            onClicked: {
                if (!delegateRoot.hostWin) return;
                delegateRoot.hostWin.initialFocusSet = true;
                delegateRoot.hostWin.activeView.currentIndex = delegateRoot.itemIndex;
                delegateRoot.hostWin.applyWallpaper(delegateRoot.safeFileName, delegateRoot.isVideo);
            }
        }

        Item {
            id: paperContentFrame
            anchors.fill: parent
            anchors.margins: delegateRoot.hostWin ? delegateRoot.hostWin.borderWidth : 0

            Rectangle {
                anchors.fill: parent
                radius: delegateRoot.dynamicRadius
                color: delegateRoot.isFailed ? "transparent" : ThemeBackend.surface0
            }

            Rectangle {
                id: paperMask
                anchors.fill: parent
                radius: delegateRoot.dynamicRadius
                visible: false
                layer.enabled: true
            }

            Item {
                anchors.fill: parent
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: paperMask
                }

                Image {
                    id: paperImage
                    anchors.centerIn: parent ? parent : undefined
                    anchors.horizontalCenterOffset: delegateRoot.hostWin ? delegateRoot.hostWin.s(-50) : -50
                    width: (delegateRoot.itemW * 1.5) + ((delegateRoot.itemH + (delegateRoot.hostWin ? delegateRoot.hostWin.s(30) : 30)) * Math.abs(delegateRoot.hostWin ? delegateRoot.hostWin.skewFactor : 0)) + (delegateRoot.hostWin ? delegateRoot.hostWin.s(50) : 50)
                    height: delegateRoot.itemH + (delegateRoot.hostWin ? delegateRoot.hostWin.s(30) : 30)
                    fillMode: Image.PreserveAspectCrop
                    source: delegateRoot.isVideo ? (delegateRoot.itemPosterUrl !== "" ? delegateRoot.itemPosterUrl : "") : (delegateRoot.itemThumbUrl || delegateRoot.itemFileUrl)
                    asynchronous: true
                    cache: false
                    opacity: (status === Image.Ready && source.toString() !== "") ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    sourceSize.width: Math.round((delegateRoot.itemW * 1.5) + ((delegateRoot.itemH + (delegateRoot.hostWin ? delegateRoot.hostWin.s(30) : 30)) * 0.35) + (delegateRoot.hostWin ? delegateRoot.hostWin.s(50) : 50))
                    sourceSize.height: Math.round(delegateRoot.itemH + (delegateRoot.hostWin ? delegateRoot.hostWin.s(30) : 30))

                    property int retryCount: 0
                    onStatusChanged: {
                        if (status === Image.Error) {
                            if (retryCount < 2) {
                                retryCount++;
                                imageRetryTimer.restart();
                            } else {
                                delegateRoot.handleFailedImage();
                            }
                        } else if (status === Image.Ready) {
                            retryCount = 0;
                        }
                    }
                    Timer {
                        id: imageRetryTimer
                        interval: 300
                        onTriggered: {
                            if (paperImage.status === Image.Error) {
                                let currentSrc = paperImage.source;
                                paperImage.source = "";
                                paperImage.source = currentSrc;
                            }
                        }
                    }
                    transform: Matrix4x4 { property real s: -(delegateRoot.hostWin ? delegateRoot.hostWin.skewFactor : 0); matrix: Qt.matrix4x4(1, s, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                }

                VideoOutput {
                    id: previewOutput
                    anchors.centerIn: parent ? parent : undefined
                    anchors.horizontalCenterOffset: delegateRoot.hostWin ? delegateRoot.hostWin.s(-50) : -50
                    width: (delegateRoot.itemW * 1.5) + ((delegateRoot.itemH + (delegateRoot.hostWin ? delegateRoot.hostWin.s(30) : 30)) * Math.abs(delegateRoot.hostWin ? delegateRoot.hostWin.skewFactor : 0)) + (delegateRoot.hostWin ? delegateRoot.hostWin.s(50) : 50)
                    height: delegateRoot.itemH + (delegateRoot.hostWin ? delegateRoot.hostWin.s(30) : 30)
                    fillMode: VideoOutput.PreserveAspectCrop
                    visible: delegateRoot.isPlayingVideo && delegateRoot.previewPlayer && delegateRoot.previewPlayer.playbackState === MediaPlayer.PlayingState
                    transform: Matrix4x4 { property real s: -(delegateRoot.hostWin ? delegateRoot.hostWin.skewFactor : 0); matrix: Qt.matrix4x4(1, s, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                }

                IconButton {
                    id: videoActionButton
                    visible: delegateRoot.isVideo
                    anchors.centerIn: parent ? parent : undefined
                    size: delegateRoot.hostWin ? delegateRoot.hostWin.s(50) : 50
                    cornerRadius: delegateRoot.hostWin ? delegateRoot.hostWin.s(16) : 16
                    iconFontSize: delegateRoot.hostWin ? delegateRoot.hostWin.s(20) : 20
                    buttonIcon: (delegateRoot.isPlayingVideo && delegateRoot.previewPlayer && delegateRoot.previewPlayer.playbackState === MediaPlayer.PlayingState) ? "󰏤" : "󰐊"
                    accentColor: Qt.rgba(ThemeBackend.surface0.r, ThemeBackend.surface0.g, ThemeBackend.surface0.b, 0.65)
                    textColor: ThemeBackend.text
                    opacity: (delegateRoot.isPlayingVideo && delegateRoot.previewPlayer && delegateRoot.previewPlayer.playbackState === MediaPlayer.PlayingState) ? (isHoveredOrHighlighted ? 0.9 : 0.18) : 0.88
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    enabled: delegateRoot.hostWin ? !delegateRoot.hostWin.isApplying : false
                    onClicked: delegateRoot.toggleVideoPlay()
                    transform: Matrix4x4 { property real s: -(delegateRoot.hostWin ? delegateRoot.hostWin.skewFactor : 0); matrix: Qt.matrix4x4(1, s, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                }
            }

            Item {
                id: favoriteButton
                readonly property bool isFavorite: (delegateRoot.hostWin && delegateRoot.hostWin.favoriteKeys) ? (delegateRoot.hostWin.favoriteKeys[delegateRoot.hostWin.getCleanBaseName(delegateRoot.safeFileName)] === true) : false
                visible: delegateRoot.hostWin && delegateRoot.hostWin.currentFilter !== "Search" && delegateRoot.isCurrent
                anchors.left: parent ? parent.left : undefined
                anchors.top: parent ? parent.top : undefined
                anchors.leftMargin: delegateRoot.hostWin ? delegateRoot.hostWin.s(4) : 4
                anchors.topMargin: delegateRoot.hostWin ? delegateRoot.hostWin.s(8) : 8
                width: delegateRoot.hostWin ? delegateRoot.hostWin.s(30) : 30
                height: delegateRoot.hostWin ? delegateRoot.hostWin.s(30) : 30
                scale: favoriteMouse.pressed ? 0.9 : (favoriteMouse.containsMouse ? 1.15 : 1.0)
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutQuint } }
                transform: Matrix4x4 { property real s: -(delegateRoot.hostWin ? delegateRoot.hostWin.skewFactor : 0); matrix: Qt.matrix4x4(1, s, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                Text {
                    anchors.centerIn: parent
                    text: favoriteButton.isFavorite ? "󰓎" : "󰓒"
                    font.family: ThemeBackend.iconFont
                    font.pixelSize: delegateRoot.hostWin ? delegateRoot.hostWin.s(20) : 20
                    color: favoriteButton.isFavorite ? ThemeBackend.mauve : ThemeBackend.text
                    style: Text.Outline
                    styleColor: Qt.rgba(0, 0, 0, 0.45)
                }

                MouseArea {
                    id: favoriteMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: delegateRoot.hostWin ? !delegateRoot.hostWin.isApplying : false
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (delegateRoot.hostWin) delegateRoot.hostWin.toggleFavorite(delegateRoot.safeFileName); }
                }
            }

            Rectangle {
                id: gearButton
                visible: delegateRoot.isAnserin && delegateRoot.isCurrent
                anchors.right: parent ? parent.right : undefined
                anchors.top: parent ? parent.top : undefined
                anchors.rightMargin: delegateRoot.hostWin ? delegateRoot.hostWin.s(14) : 14
                anchors.topMargin: delegateRoot.hostWin ? delegateRoot.hostWin.s(12) : 12
                width: delegateRoot.hostWin ? delegateRoot.hostWin.s(34) : 34
                height: width
                radius: width / 2
                color: gearMouse.containsMouse ? ThemeBackend.mauve : Qt.rgba(8 / 255, 12 / 255, 20 / 255, 0.78)
                border.width: 1
                border.color: gearMouse.containsMouse ? ThemeBackend.mauve : Qt.rgba(1, 1, 1, 0.25)
                scale: gearMouse.pressed ? 0.9 : (gearMouse.containsMouse ? 1.12 : 1.0)
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutQuint } }
                Behavior on color { ColorAnimation { duration: 150 } }
                transform: Matrix4x4 { property real s: -(delegateRoot.hostWin ? delegateRoot.hostWin.skewFactor : 0); matrix: Qt.matrix4x4(1, s, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                Text {
                    anchors.centerIn: parent
                    text: "󰒓"
                    font.family: ThemeBackend.iconFont
                    font.pixelSize: Math.round(delegateRoot.hostWin ? delegateRoot.hostWin.s(18) : 18)
                    color: gearMouse.containsMouse ? ThemeBackend.crust : ThemeBackend.onScrim
                }

                MouseArea {
                    id: gearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: delegateRoot.hostWin ? !delegateRoot.hostWin.isApplying : false
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Sounds.playSfx("reusables/clickbutton/click.wav");
                        if (delegateRoot.hostWin) delegateRoot.hostWin.openAnserinSettings(delegateRoot.safeFileName);
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: delegateRoot.dynamicRadius
                color: "transparent"
                border.width: 0
                border.color: "transparent"
            }
        }
    }
}
