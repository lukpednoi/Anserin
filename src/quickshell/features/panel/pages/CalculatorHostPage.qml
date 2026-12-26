import QtQuick
import "../../../"

// Lazy-loaded host for BlankPanel's Calculator page.
Item {
    id: host
    property var panel: null
    property bool active: false

    function s(v) { return panel ? panel.s(v) : Scaler.s(v); }

    Loader {
        readonly property real wantFactor: !item ? 1.3 : item.converter ? 1.1 : item.advanced ? 0.95 : 1.3
        readonly property real rawW: item && item.advanced && !item.converter ? host.s(580) : host.s(380)
        readonly property real rawH: item && item.advanced && !item.converter ? host.s(420) : host.s(350)
        readonly property real factor: (host.width > 0 && host.height > 0)
            ? Math.max(0.5, Math.min(wantFactor, host.width / Math.max(1, rawW), host.height / Math.max(1, rawH)))
            : wantFactor
        property var scaleFunc: v => host.s(v) * factor
        property string activeEdge: "left"
        property bool isCurrentTarget: host.active
        anchors.centerIn: parent
        width: item ? item.baseW : host.s(380) * factor
        height: item && item.converter ? parent.height - host.s(28) : (item ? item.baseL : host.s(350) * factor)
        asynchronous: true
        source: Qt.resolvedUrl("../../quickactions/actions/Calculator.qml")
    }
}
