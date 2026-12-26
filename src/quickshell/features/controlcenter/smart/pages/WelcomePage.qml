import QtQuick
import QtQuick.Layouts
import ".."
import "./welcome"
import "../../../../"

// 1. WELCOME — lightweight hero + real SystemInfo hardware & OS cards (zero heavy logic/pickers!)
Column {
    id: page
    property var app: null
    spacing: 10

    Component.onCompleted: { if (typeof SystemInfo.fetch === "function") SystemInfo.fetch(); }

    readonly property string osName: SystemInfo.osName || ""
    readonly property string kernel: SystemInfo.kernelVersion || ""
    readonly property string desktop: SystemInfo.desktopEnv || ""
    readonly property string shellName: SystemInfo.shell || ""
    readonly property string uptime: SystemInfo.uptime || ""
    readonly property string hostName: SystemInfo.hostname || ""
    readonly property string cpuModel: SystemInfo.cpuModel || ""
    readonly property string gpuModel: SystemInfo.gpuModel || ""
    readonly property string memTotal: SystemInfo.totalRamGb ? SystemInfo.totalRamGb + " GB" : ""
    readonly property string diskText: (SystemInfo.diskUsedGb || 0) + " / " + (SystemInfo.diskTotalGb || 0) + " GB"
    readonly property int diskPct: SystemInfo.diskTotalGb ? Math.round(100 * SystemInfo.diskUsedGb / SystemInfo.diskTotalGb) : 0
    readonly property string installedVer: Updates.localVersion || ""

    component InfoTile: Rectangle {
        id: it
        property string icon: "󰌽"
        property string label: ""
        property string val: ""
        property bool accentVal: false
        height: page.app.night ? 46 : 54; radius: Math.max(11, page.app.cornerRadius - 3)
        color: page.app.night ? "transparent" : page.app.cTile
        border.width: page.app.night ? 0 : 1; border.color: page.app.darkMode ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.06)
        Item {
            visible: page.app.night; anchors.fill: parent
            Text { id: itName; anchors.verticalCenter: parent.verticalCenter; text: it.label; font.family: page.app.uiFont; font.pixelSize: 15; color: page.app.cSub }
            Text { anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right; width: parent.width - itName.width - 20; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: it.val; font.family: page.app.uiFont; font.pixelSize: 15; font.weight: Font.Medium; color: page.app.cText }
        }
        Column {
            visible: !page.app.night
            anchors.fill: parent; anchors.margins: 10; spacing: 3
            Row {
                spacing: 5
                Text { text: it.icon; font.family: page.app.iconFont; font.pixelSize: 11; color: page.app.cAccent; anchors.verticalCenter: parent.verticalCenter }
                Text { text: it.label.toUpperCase(); font.family: page.app.uiFont; font.pixelSize: 9; font.letterSpacing: 0.9; color: page.app.cSub; anchors.verticalCenter: parent.verticalCenter }
            }
            Text {
                width: parent.width; elide: Text.ElideRight; text: it.val
                font.family: page.app.uiFont; font.pixelSize: 12; font.weight: it.accentVal ? Font.Medium : Font.Normal
                color: it.accentVal ? page.app.cAccent : page.app.cText
            }
        }
    }

    // Hero space cover banner (pure code, zero GitHub pill, zero "by M✦Mi", frameless logo, Astronaut + Alien UFO)
    WelcomeSpaceHero {
        width: parent.width
        height: 156
        app: page.app
        active: page.visible && Boolean(page.app && page.app.active)
        cardRadius: page.app.night ? 16 : Math.max(14, page.app.cornerRadius)
        showVersion: true
        versionText: page.installedVer !== "" ? ("v" + page.installedVer) : ""
    }

    SCard {
        app: page.app
        title: "System"; icon: "󰌽"; statusText: page.app.night ? "" : page.osName.toUpperCase()
        GridLayout { width: parent.width; columns: page.app.night ? 1 : 2; columnSpacing: 8; rowSpacing: 4
            InfoTile { Layout.fillWidth: true; Layout.preferredWidth: 52; icon: "󰣇"; label: "OS Name"; val: page.osName; accentVal: true }
            InfoTile { Layout.fillWidth: true; Layout.preferredWidth: 48; icon: "󰌽"; label: "Kernel Version"; val: page.kernel } }
        GridLayout { width: parent.width; columns: page.app.night ? 1 : 3; columnSpacing: 8; rowSpacing: 4
            InfoTile { Layout.fillWidth: true; icon: "󰧨"; label: "Desktop"; val: page.desktop }
            InfoTile { Layout.fillWidth: true; icon: "󰆍"; label: "Shell"; val: page.shellName }
            InfoTile { Layout.fillWidth: true; icon: "󰔛"; label: "Uptime"; val: page.uptime; accentVal: true } }
    }

    SCard {
        app: page.app
        title: "Hardware"; icon: "󰍛"; statusText: page.app.night ? "" : page.hostName
        GridLayout { width: parent.width; columns: page.app.night ? 1 : 2; columnSpacing: 8; rowSpacing: 4
            InfoTile { Layout.fillWidth: true; Layout.preferredWidth: 56; icon: "󰌢"; label: "Device Name"; val: page.hostName }
            InfoTile { Layout.fillWidth: true; Layout.preferredWidth: 44; icon: "󰍛"; label: "Memory"; val: page.memTotal; accentVal: true } }
        InfoTile { width: parent.width; icon: "󰻠"; label: "Processor"; val: page.cpuModel }
        InfoTile { width: parent.width; icon: "󰢮"; label: "Graphics"; val: page.gpuModel }
        Rectangle {
            width: parent.width; height: 56; radius: 13; color: page.app.night ? "transparent" : page.app.cTile
            border.width: page.app.night ? 0 : 1; border.color: page.app.darkMode ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.06)
            Column {
                anchors.fill: parent; anchors.margins: page.app.night ? 0 : 11; anchors.topMargin: 11; spacing: page.app.night ? 11 : 7
                Item { width: parent.width; height: page.app.night ? 20 : 15
                    Text { visible: page.app.night; text: "Disk"; font.family: page.app.uiFont; font.pixelSize: 15; color: page.app.cSub }
                    Row { visible: !page.app.night; anchors.left: parent.left; spacing: 6
                        Text { text: "󰋊"; font.family: page.app.iconFont; font.pixelSize: 12; color: page.app.cAccent }
                        Text { text: "DISK CAPACITY"; font.family: page.app.uiFont; font.pixelSize: 9; font.letterSpacing: 0.9; color: page.app.cSub; anchors.verticalCenter: parent.verticalCenter } }
                    Text { anchors.right: parent.right; text: page.diskText + "  (" + page.diskPct + "%)"; font.family: page.app.uiFont; font.pixelSize: page.app.night ? 15 : 11; font.weight: Font.Medium; color: page.app.night ? page.app.cText : page.app.cAccent } }
                Rectangle { width: parent.width; height: page.app.night ? 3 : 5; radius: 2.5; color: page.app.darkMode ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.09)
                    Rectangle { width: parent.width * (page.diskPct / 100.0); height: parent.height; radius: 2.5
                        gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0.0; color: page.app.cAccent } GradientStop { position: 1.0; color: page.app.cAccent2 } } } }
            }
        }
    }
}
