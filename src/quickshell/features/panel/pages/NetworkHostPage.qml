import QtQuick
import "../../../"
import ".."
import "../../night" as NightLooks

// Lazy-loaded host for BlankPanel's Network page (Classic / Radar / Gargantua / Horizon).
Item {
    id: host
    property var panel: null
    property bool active: false
    property bool frameless: false

    function s(v) { return panel ? panel.s(v) : Scaler.s(v); }
    readonly property string style: PanelLayout.style("network")

    Loader {
        anchors.fill: parent
        active: host.style === "classic"
        asynchronous: true
        source: active ? Qt.resolvedUrl("../../network/NetworkPopup.qml") : ""
        readonly property real classicFactor: (host.width > 0 && host.height > 0)
            ? Math.max(0.45, Math.min(0.78, host.width / Math.max(1, host.s(720)), host.height / Math.max(1, host.s(600))))
            : 0.78
        onLoaded: {
            if (!item) return;
            item.anchors.centerIn = item.parent;
            item.width = Qt.binding(() => host.s(720) * classicFactor);
            item.height = Qt.binding(() => host.s(600) * classicFactor);
            item.sizeFactor = Qt.binding(() => classicFactor);
            item.frameless = Qt.binding(() => host.frameless);
            item.visible = true;
        }
    }

    Timer { id: networkRelease; interval: 400 }
    onActiveChanged: if (!active) networkRelease.restart()

    Loader {
        active: host.style !== "classic" && host.style !== "horizon" && (host.active || networkRelease.running || PanelLayout.networkPowerBusy)
        width: 565
        height: 525
        scale: (host.width > 0 && host.height > 0) ? Math.min(host.width / 565, host.height / 525) : 1.0
        x: (host.width - width * scale) / 2
        y: (host.height - height * scale) / 2
        transformOrigin: Item.TopLeft
        asynchronous: true
        source: active ? Qt.resolvedUrl("../../network/orbit/NetworkStyleShell.qml") : ""
        onLoaded: {
            if (!item) return;
            item.style = Qt.binding(() => host.style);
            item.frameless = Qt.binding(() => host.frameless);
            item.shown = Qt.binding(() => host.active);
        }
    }

    // Horizon: the night look's Network page
    Loader {
        anchors.fill: parent
        active: host.style === "horizon"
        sourceComponent: NightLooks.HorizonModule { module: "network"; hub: host.panel; active: host.active }
    }
}
