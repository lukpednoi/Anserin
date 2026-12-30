import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../../../"
import "../../popouts"

// Live miniature preview of the desktop right-click Quick Action menu styles (Default classic vertical card
// vs Bubble radial menu) for Control Center -> Desktop (PanelPage.qml via ModuleStyleCards). Uses real
// DesktopMenuRow, RadialHub and RadialBubble components over the user's current desktop wallpaper.
Item {
    id: root
    property var widget: null   // { styleId: "default" | "bubble", active: bool }

    implicitWidth: 448
    implicitHeight: 252
    width: implicitWidth
    height: implicitHeight

    readonly property string sid: (widget && widget.styleId === "bubble") ? "bubble" : "default"
    readonly property bool isActive: visible && (!widget || widget.active !== false)
    readonly property string primaryMonitor: (Quickshell.cursorScreen && Quickshell.cursorScreen.name)
        ? Quickshell.cursorScreen.name
        : (Quickshell.screens.length ? Quickshell.screens[0].name : "")

    readonly property string currentBackdropPath: {
        const p = Wallpaper.getWallpaperPath(primaryMonitor);
        if (!p || /\.(mp4|mkv|mov|webm)$/i.test(p) || p.indexOf("000_") !== -1) {
            return Caching.getCacheDir("wallpaper") + "/current_wallpaper.png";
        }
        return p;
    }

    function toFileUrl(p) {
        if (!p) return "";
        const s = String(p);
        if (s.startsWith("file://")) return s;
        return "file://" + s.split("/").map(seg => encodeURIComponent(seg)).join("/");
    }

    readonly property string redactorLabel: {
        if (typeof I18n !== "undefined" && typeof I18n.t === "function") {
            const val = I18n.t("guide.display.widgets.open", "Edit widget");
            if (val && val !== "guide.display.widgets.open") return val;
        }
        return "Edit widget";
    }

    readonly property var items: [
        { act: "redactor", icon: "󰕰", label: root.redactorLabel },
        { act: "claude",   icon: "",  label: ClaudePanel.menuLabel },
        { act: "reload",   icon: "󰑐", label: "Restart desktop" },
        { act: "lock",     icon: "󰌾", label: "Lock screen" }
    ]

    ClippingRectangle {
        id: frame
        anchors.fill: parent
        radius: 13
        color: "#090b12"
        enabled: false

        // Real current desktop wallpaper backdrop
        Image {
            anchors.fill: parent
            source: root.isActive && root.currentBackdropPath ? root.toFileUrl(root.currentBackdropPath) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            sourceSize.width: 480
            sourceSize.height: 270
        }

        // Subtle scrim so both Default and Bubble menus remain crisp over light or dark wallpapers
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.03, 0.04, 0.07, 0.28)
        }

        // ---- Default Style Preview (classic vertical card) ----
        Item {
            anchors.fill: parent
            visible: root.sid === "default"

            Rectangle {
                id: defaultCard
                anchors.centerIn: parent
                width: Scaler.s(196)
                height: defaultCol.implicitHeight + Scaler.s(12)
                radius: Math.max(Scaler.s(16), Math.min(Scaler.s(22), ThemeBackend.clampedBorderRadius + Scaler.s(4)))
                color: ThemeBackend.liquidGlass ? Qt.alpha(ThemeBackend.base, 0.72) : ThemeBackend.base
                border.width: 1
                border.color: Qt.alpha(ThemeBackend.surface2, 0.55)
                clip: true
                scale: Math.min(1.05, (frame.height - 28) / Math.max(1, height))

                ColumnLayout {
                    id: defaultCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: Scaler.s(6)
                    spacing: Scaler.s(2)

                    Repeater {
                        model: root.items
                        DesktopMenuRow {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            icon: modelData.icon
                            iconPath: modelData.act === "claude" ? ClaudePanel.menuIconPath : ""
                            label: modelData.label
                            primary: index === 0
                            interactive: false
                            enter: 1.0
                        }
                    }
                }
            }
        }

        // ---- Bubble Style Preview (radial hub + 4 glass bubbles) ----
        Item {
            anchors.fill: parent
            visible: root.sid === "bubble"

            Item {
                id: bubbleRing
                readonly property real hubSize: Scaler.s(76)
                readonly property real bubbleSize: Scaler.s(50)
                readonly property real ringRadius: Scaler.s(84)
                readonly property real extent: (ringRadius + bubbleSize * 0.55) * 2
                anchors.centerIn: parent
                width: extent
                height: extent
                scale: Math.min(0.95, (frame.height - 24) / Math.max(1, extent))

                Repeater {
                    model: root.items
                    RadialBubble {
                        required property var modelData
                        required property int index
                        readonly property real angleRad: (-90 + index * 360 / root.items.length) * Math.PI / 180
                        width: bubbleRing.bubbleSize
                        height: width
                        x: bubbleRing.width / 2 + Math.cos(angleRad) * bubbleRing.ringRadius - width / 2
                        y: bubbleRing.height / 2 + Math.sin(angleRad) * bubbleRing.ringRadius - height / 2
                        icon: modelData.icon
                        iconPath: modelData.act === "claude" ? ClaudePanel.menuIconPath : ""
                        glass: false
                        interactive: false
                    }
                }

                RadialHub {
                    anchors.centerIn: parent
                    width: bubbleRing.hubSize
                    height: width
                    open: 1.0
                    label: ""
                    picked: false
                    pending: false
                }
            }
        }
    }
}
