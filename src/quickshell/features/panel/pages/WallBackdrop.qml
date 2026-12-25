import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import "../../../"

// The current wallpaper (still images, or the preview cover for *.Anserin special wallpapers), blurred,
// filling the page and drifting a little with the pointer, darkened toward the bottom so text stays readable.
// `px` / `py` (-1..1) let content drift along with it.
ClippingRectangle {
    id: frame
    property string screenName: ""
    property bool frameless: false
    radius: frameless ? 0 : ThemeBackend.clampedBorderRadius
    color: frameless ? "transparent" : ThemeBackend.surface0

    property string path: ""
    property bool isAnserinCover: false
    function refresh() {
        const raw = Wallpaper.getWallpaperPath(screenName);
        if (AnserinWallpapers.isAnserinPath(raw)) {
            const cover = AnserinWallpapers.previewPathFor(raw);
            isAnserinCover = true;
            path = cover ? "file://" + cover : "";
        } else {
            isAnserinCover = false;
            path = /\.(jpe?g|png|webp|bmp)$/i.test(raw) ? "file://" + raw : "";
        }
    }
    onVisibleChanged: if (visible) refresh()
    onScreenNameChanged: refresh()
    Component.onCompleted: refresh()
    Connections {
        target: Wallpaper
        function onWallpaperChanged() { frame.refresh(); }
        function onScreenWallpaperPathsChanged() { frame.refresh(); }
    }
    Connections {
        target: AnserinWallpapers
        function onItemsChanged() {
            if (frame.isAnserinCover || AnserinWallpapers.isAnserinPath(Wallpaper.getWallpaperPath(frame.screenName)))
                frame.refresh();
        }
    }

    HoverHandler { id: hover }
    property real px: hover.hovered ? (hover.point.position.x / width - 0.5) * 2 : 0
    property real py: hover.hovered ? (hover.point.position.y / height - 0.5) * 2 : 0
    Behavior on px { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
    Behavior on py { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }

    Image {
        id: wp
        anchors.fill: parent
        anchors.margins: -24
        source: frame.path
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: frame.isAnserinCover ? 720 : 360
        visible: false
    }
    MultiEffect {
        anchors.fill: wp
        source: wp
        visible: !frame.frameless && frame.visible && wp.status === Image.Ready
        blurEnabled: true
        blur: frame.isAnserinCover ? 0.22 : 0.6
        blurMax: frame.isAnserinCover ? 16 : 32
        saturation: frame.isAnserinCover ? 0.0 : -0.1
        brightness: frame.isAnserinCover ? 0.0 : -0.08
        transform: Translate { x: -frame.px * 14; y: -frame.py * 10 }
    }
    Rectangle {
        anchors.fill: parent
        visible: !frame.frameless
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(ThemeBackend.base, frame.isAnserinCover ? 0.04 : 0.15) }
            GradientStop { position: 0.55; color: Qt.alpha(ThemeBackend.base, frame.isAnserinCover ? 0.22 : 0.45) }
            GradientStop { position: 1.0; color: Qt.alpha(ThemeBackend.base, frame.isAnserinCover ? 0.86 : 0.92) }
        }
    }
}
