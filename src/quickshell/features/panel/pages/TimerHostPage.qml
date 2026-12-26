import QtQuick
import "../../../"
import ".."
import "../../night" as NightLooks

// Lazy-loaded host for BlankPanel's Timer page.
Item {
    id: host
    property var panel: null
    property bool active: false
    property bool frameless: false

    function s(v) { return panel ? panel.s(v) : Scaler.s(v); }

    property string style: PanelLayout.style("timer")
    readonly property bool horizon: style === "horizon"

    Loader {
        active: !host.horizon
        readonly property real factor: (host.width > 0 && host.height > 0)
            ? Math.max(0.55, Math.min(1.3, host.width / Math.max(1, host.s(380)), host.height / Math.max(1, host.s(330))))
            : 1.3
        property var scaleFunc: v => host.s(v) * factor
        property string activeEdge: "left"
        property bool isCurrentTarget: host.active
        anchors.centerIn: parent
        width: host.s(380) * factor
        height: host.s(330) * factor
        asynchronous: true
        source: Qt.resolvedUrl("../../quickactions/actions/Timer.qml")
        onLoaded: if (item && "frameless" in item) item.frameless = Qt.binding(() => host.frameless)
    }
    Loader {
        anchors.fill: parent
        active: host.horizon
        sourceComponent: NightLooks.HorizonModule { module: "timer"; active: host.active }
    }
}
