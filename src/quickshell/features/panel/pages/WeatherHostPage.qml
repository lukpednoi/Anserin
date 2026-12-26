import QtQuick
import "../../../"
import ".."
import "../smartweather" as SmartWeather
import "../../night" as NightLooks

// Lazy-loaded host for BlankPanel's Weather page (Classic / Dashboard / Smart / Minimal / Horizon).
Item {
    id: host
    property var panel: null
    property bool active: false
    property bool frameless: false

    readonly property string style: PanelLayout.style("weather")
    readonly property bool usual: style === "classic" || style === "dashboard"

    Loader {
        anchors.fill: parent
        active: host.usual
        visible: active
        asynchronous: true
        source: active ? Qt.resolvedUrl("../WeatherPage.qml") : ""
        onLoaded: {
            if (!item) return;
            item.active = Qt.binding(() => host.active && host.usual);
            item.dashboard = Qt.binding(() => host.style === "dashboard");
        }
    }

    // Smart: drawn at its design size (565 x 525) and scaled to the page
    Loader {
        active: host.style === "smart"
        width: 565
        height: 525
        scale: (host.width > 0 && host.height > 0) ? Math.min(host.width / 565, host.height / 525) : 1.0
        x: (host.width - width * scale) / 2
        y: (host.height - height * scale) / 2
        transformOrigin: Item.TopLeft
        sourceComponent: SmartWeather.SmartWeatherPage {
            running: host.active
            liveTime: true
            cornerRadius: host.frameless ? 0 : Math.min(ThemeBackend.borderRadius, 20) / Math.max(0.01, (host.width > 0 && host.height > 0) ? Math.min(host.width / 565, host.height / 525) : 1.0)
            frameless: host.frameless
            showArc: Config.getSetting("panel.smartWeather.arc", true) !== false
        }
    }

    // Minimal: 2-page Expressive Weather + Calendar hub (Continuous 24h Mountain Sky + Clean Low-Orbit Earth)
    Loader {
        anchors.fill: parent
        active: host.style === "minimal"
        visible: active
        sourceComponent: SmartWeather.MinimalWeatherPage {
            running: host.active
            frameless: host.frameless
            cornerRadius: Math.min(ThemeBackend.clampedBorderRadius, 22)
            onTypingChanged: if (host.panel) host.panel.pageTyping = typing
            Component.onDestruction: if (host.panel) host.panel.pageTyping = false
        }
    }

    // Horizon: the night look's Weather page
    Loader {
        anchors.fill: parent
        active: host.style === "horizon"
        visible: active
        sourceComponent: NightLooks.HorizonModule { module: "weather"; hub: host.panel; active: host.active }
    }
}
