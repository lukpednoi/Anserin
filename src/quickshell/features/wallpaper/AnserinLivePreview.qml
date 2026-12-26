import QtQuick
import "../../"
import "."

// Lazy, zero-idle-cost live preview host for any *.Anserin GPU ASCII wallpaper.
// Strictly unloads the underlying engine (stopping FrameAnimation & releasing CursorTracker) whenever active is false.
Item {
    id: livePreview

    property bool active: false
    property string targetPath: ""
    property real pixelScale: 1.0
    property var hostScreen: null

    readonly property string engineName: targetPath !== "" ? AnserinWallpapers.engineFor(targetPath) : ""
    readonly property string wallpaperId: targetPath !== "" ? AnserinWallpapers.idFor(targetPath) : ""
    readonly property url engineUrl: {
        if (!active || targetPath === "") return "";
        if (engineName === "ascii-scorpion") return Qt.resolvedUrl("AsciiScorpionWallpaper.qml");
        if (engineName === "ascii-blackhole") return Qt.resolvedUrl("AsciiBlackHoleWallpaper.qml");
        if (engineName === "ascii-koipond") return Qt.resolvedUrl("AsciiKoiPondWallpaper.qml");
        if (engineName === "ascii-waterfall") return Qt.resolvedUrl("AsciiWaterfallWallpaper.qml");
        if (engineName === "ascii-spider") return Qt.resolvedUrl("AsciiSpiderWallpaper.qml");
        return Qt.resolvedUrl("AsciiEyeWallpaper.qml");
    }

    Loader {
        id: ldr
        anchors.fill: parent
        active: livePreview.active && livePreview.targetPath !== ""
        source: livePreview.engineUrl
        opacity: status === Loader.Ready ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        onLoaded: {
            if (!item) return;
            item.screen = Qt.binding(() => livePreview.hostScreen);
            item.wallpaperId = Qt.binding(() => livePreview.wallpaperId);
            item.pixelScale = Qt.binding(() => livePreview.pixelScale);
            item.active = Qt.binding(() => livePreview.active && livePreview.visible);
        }
    }
}
