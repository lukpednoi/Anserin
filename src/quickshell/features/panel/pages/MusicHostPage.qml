import QtQuick
import "../../../"
import ".."
import "../../media" as Media
import "../../night" as NightLooks

// Lazy-loaded host for BlankPanel's Music page so BlankPanel.qml does not eagerly compile media/* on first open.
Item {
    id: host
    property var panel: null
    property bool active: false
    property bool frameless: false

    function s(v) { return panel ? panel.s(v) : Scaler.s(v); }

    readonly property bool horizon: PanelLayout.style("music") === "horizon"

    Loader {
        anchors.centerIn: parent
        active: !host.horizon
        sourceComponent: Media.MusicPopup {
            readonly property real factor: (host.width > 0 && host.height > 0)
                ? Math.max(0.45, Math.min(0.9, host.width / Math.max(1, host.s(625)), host.height / Math.max(1, host.s(565))))
                : 0.9
            width: host.s(625) * factor
            height: host.s(565) * factor
            sizeFactor: factor
            playIntro: false
            frameless: host.frameless
            visible: host.active
        }
    }
    Loader {
        anchors.fill: parent
        active: host.horizon
        sourceComponent: NightLooks.HorizonModule { module: "music"; active: host.active }
    }
}
