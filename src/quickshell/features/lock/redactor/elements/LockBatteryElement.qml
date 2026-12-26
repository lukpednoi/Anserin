import QtQuick
import "../../../../"

Item {
    id: el

    property string variant: "button"
    property var ctx: null
    property bool previewMode: false
    property bool isPreview: false

    visible: !el.ctx || !el.ctx.lockController || !el.ctx.lockController.isDesktop
    implicitWidth: faceLoader.item ? faceLoader.item.implicitWidth : 0
    implicitHeight: faceLoader.item ? faceLoader.item.implicitHeight : 0

    QtObject {
        id: host

        property string batStyle: el.variant
        property bool batShowPercent: true
        property bool batShowIcon: true
        property bool isCompact: false
        property bool lockLook: true
        property bool isPreview: el.isPreview || el.previewMode
        property bool moduleActive: !isPreview
        property string orientation: "horizontal"
        property real thickness: Math.round(Scaler.s(34))
        property var barWindow: null
    }

    Loader {
        id: faceLoader
        anchors.centerIn: parent
        source: Qt.resolvedUrl("../../../bar/faces/bat/BatFace.qml")
        onLoaded: item.module = host
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }
}
