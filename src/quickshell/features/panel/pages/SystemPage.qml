import QtQuick
import "../../../"
import "../../night" as NightLooks
import "."

// The left edge panel's System page in the chosen style (panel.styles.system: "graphs", "rings", "bubble", "smart", "minimal", "horizon").
// Data flows only while the page is shown; Bubble reads its own feed, and detailed telemetry runs ONLY for "smart"/"minimal".
Item {
    id: page
    property bool active: false
    property bool frameless: false
    readonly property string style: PanelLayout.style("system")

    SystemFeed {
        id: sysFeed
        active: page.active && page.style !== "bubble" && page.style !== "horizon"
        detailed: page.style === "smart" || page.style === "minimal"
    }
    // the Quick Actions System monitor's sound, each time the page is shown
    onActiveChanged: if (active && style !== "horizon") Sounds.playSfx("quickactions/usage.wav", 0.25)

    Loader {
        anchors.fill: parent
        sourceComponent: page.style === "rings" ? rings
                       : page.style === "bubble" ? bubble
                       : page.style === "smart" ? smart
                       : page.style === "minimal" ? minimal
                       : page.style === "horizon" ? horizon
                       : graphs
    }
    Component { id: horizon; NightLooks.HorizonModule { module: "system"; active: page.active } }
    Component { id: graphs; SystemGraphs { feed: sysFeed; visible: page.active } }
    Component { id: rings; SystemRings { feed: sysFeed; visible: page.active } }
    Component { id: bubble; BubbleMonitor { active: page.active; frameless: page.frameless } }
    Component { id: smart; SystemSmart { feed: sysFeed; frameless: page.frameless; visible: page.active } }
    Component { id: minimal; SystemMinimal { feed: sysFeed; frameless: page.frameless; visible: page.active } }
}
