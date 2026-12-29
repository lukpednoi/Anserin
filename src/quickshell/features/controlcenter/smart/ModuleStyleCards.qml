import QtQuick
import QtQuick.Layouts
import "../../../"
import "../../night" as NightLooks

// Single live preview stage for a panel module's styles with an attached segmented pill button bar underneath.
// Preserves the original public API (styles, current, previewHeight, active, night, faceFor, widgetFor, picked)
// while dropping concurrent Loader count from N to 1.
Item {
    id: mc
    property var app: null
    property var styles: []                // BarModuleRegistry.variantList(...)
    property string current: ""
    property real previewHeight: 96
    property var faceFor: function(id) { return ""; }
    property var widgetFor: function(id) { return null; }
    property bool active: true
    property bool night: false             // in a night look (features/night)
    property bool fullBleed: false         // edge-to-edge 16:9 stage (e.g. Wallpaper Switcher)
    signal picked(string id)

    readonly property color cSurface: app ? app.cTile : ThemeBackend.surface0
    readonly property color cHover: app ? app.cTileHov : ThemeBackend.surface1
    readonly property color cAccent: app ? app.cAccent : ThemeBackend.mauve
    readonly property color cAccent2: app ? app.cAccent2 : ThemeBackend.peach
    readonly property color cOnAccent: app ? app.cOnAccent : "#0b0e14"
    readonly property color cText: app ? app.cText : ThemeBackend.text
    readonly property color cSub: app ? app.cSub : ThemeBackend.subtext0
    readonly property bool isDark: app ? app.darkMode : true
    readonly property bool isGlass: app ? app.liquidGlass : false
    readonly property string uiFont: app ? app.uiFont : ThemeBackend.fontFamily
    readonly property real boxRadius: mc.night ? 16 : Math.max(12, Math.min(18, app ? app.cornerRadius - 2 : ThemeBackend.borderRadius))

    readonly property string currentName: {
        for (let i = 0; i < styles.length; i++) {
            if (styles[i] && styles[i].id === current) return String(styles[i].name || current);
        }
        return current ? String(current) : "";
    }

    readonly property string activeFaceUrl: {
        if (!active || !current) return "";
        const u = faceFor(current);
        return u ? String(u) : "";
    }

    implicitHeight: layout.implicitHeight
    height: implicitHeight

    // Refresh widget when current style changes even if face URL stays the same (e.g. Network Button/Text)
    onCurrentChanged: {
        if (previewLoader.item) {
            previewLoader.item.widget = mc.widgetFor(mc.current);
        }
        if (mc.active) stagePulse.restart();
    }

    Column {
        id: layout
        width: mc.width
        spacing: 8

        // ---- Single Live Preview Window ----
        Rectangle {
            id: stage
            width: parent.width
            height: mc.previewHeight
            radius: mc.boxRadius
            clip: true
            color: mc.night
                ? Qt.rgba(1, 1, 1, 0.035)
                : (mc.isGlass
                    ? Qt.rgba(mc.cSurface.r, mc.cSurface.g, mc.cSurface.b, mc.isDark ? 0.50 : 0.62)
                    : Qt.darker(ThemeBackend.mantle, mc.isDark ? 1.08 : 1.02))
            border.width: mc.night ? 0 : 1
            border.color: mc.night
                ? "transparent"
                : Qt.rgba(mc.cAccent.r, mc.cAccent.g, mc.cAccent.b, 0.24)

            // Subtle ambient top-down wash (pure GPU gradient)
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                visible: !mc.night
                opacity: mc.isDark ? 0.08 : 0.06
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: mc.cAccent }
                    GradientStop { position: 1.0; color: Qt.rgba(mc.cAccent.r, mc.cAccent.g, mc.cAccent.b, 0) }
                }
            }

            // Active style label badge in top-right corner
            Rectangle {
                visible: mc.currentName !== ""
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 9
                height: 20
                width: badgeTxt.implicitWidth + 14
                radius: 10
                z: 2
                color: mc.night
                    ? Qt.rgba(1, 1, 1, 0.07)
                    : (mc.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.06))
                border.width: mc.night ? 0 : 1
                border.color: mc.night
                    ? "transparent"
                    : (mc.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07))

                Text {
                    id: badgeTxt
                    anchors.centerIn: parent
                    text: mc.night ? mc.currentName : mc.currentName.toUpperCase()
                    font.family: mc.uiFont
                    font.pixelSize: mc.night ? 11 : 9
                    font.weight: Font.DemiBold
                    font.letterSpacing: mc.night ? 0 : 0.7
                    color: mc.night ? Night.sub : mc.cSub
                }
            }

            // Single centered live face Loader (non-interactive so scroll wheel passes through)
            Item {
                id: faceHost
                anchors.fill: parent
                anchors.margins: mc.fullBleed ? (mc.night ? 0 : 1) : 16
                enabled: false
                opacity: 1.0
                scale: 1.0

                ParallelAnimation {
                    id: stagePulse
                    NumberAnimation { target: faceHost; property: "opacity"; from: 0.35; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
                    NumberAnimation { target: faceHost; property: "scale"; from: mc.fullBleed ? 0.985 : 0.94; to: 1.0; duration: 220; easing.type: Easing.OutQuint }
                }

                Loader {
                    id: previewLoader
                    anchors.centerIn: parent
                    width: item ? item.implicitWidth : 0
                    height: item ? item.implicitHeight : 0
                    asynchronous: false
                    active: mc.active && mc.activeFaceUrl !== ""
                    source: mc.activeFaceUrl
                    scale: mc.fullBleed
                        ? Math.max(faceHost.width / Math.max(1, width), faceHost.height / Math.max(1, height))
                        : Math.min(1.18, Math.min(
                            faceHost.width / Math.max(1, width),
                            faceHost.height / Math.max(1, height)
                        ))
                    onLoaded: if (item) {
                        item.width = Qt.binding(() => item.implicitWidth);
                        item.height = Qt.binding(() => item.implicitHeight);
                        item.widget = mc.widgetFor(mc.current);
                    }
                }
            }
        }

        // ---- Option Buttons (Default / Glass / Light: Segmented Pill Bar / 3-col Grid for >4 styles) ----
        Rectangle {
            visible: !mc.night && mc.styles.length > 0
            readonly property bool multiRow: mc.styles.length > 4
            readonly property int rowCount: multiRow ? Math.ceil(mc.styles.length / 3) : 1
            width: parent.width
            height: rowCount * 36 + (rowCount - 1) * 4 + 8
            radius: 13
            color: mc.isDark ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(0, 0, 0, 0.045)
            border.width: 1
            border.color: mc.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.07)

            GridLayout {
                anchors.fill: parent
                anchors.margins: 4
                columns: parent.multiRow ? 3 : Math.max(1, mc.styles.length)
                columnSpacing: 4
                rowSpacing: 4

                Repeater {
                    model: mc.styles
                    Item {
                        id: segBtn
                        required property var modelData
                        readonly property bool isSelected: mc.current === modelData.id

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        Layout.preferredHeight: 32

                        SpringVal {
                            id: segSc
                            target: segMa.pressed ? 0.94 : (segHov.hovered && !segBtn.isSelected ? 1.02 : 1.0)
                            stiffness: 520
                            damping: 0.46
                            eps: 0.001
                        }
                        scale: segSc.value

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            clip: true
                            color: segBtn.isSelected
                                ? "transparent"
                                : (segHov.hovered
                                    ? mc.cHover
                                    : (mc.isDark ? Qt.rgba(1, 1, 1, 0.03) : Qt.rgba(0, 0, 0, 0.02)))
                            border.width: segBtn.isSelected ? 0 : 1
                            border.color: segHov.hovered
                                ? (mc.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10))
                                : "transparent"
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Rectangle {
                                anchors.fill: parent
                                radius: 9
                                visible: segBtn.isSelected
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: mc.cAccent }
                                    GradientStop { position: 1.0; color: mc.cAccent2 }
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 12
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: String(segBtn.modelData.name || segBtn.modelData.id)
                            font.family: mc.uiFont
                            font.pixelSize: 11
                            font.weight: segBtn.isSelected ? Font.DemiBold : Font.Medium
                            color: segBtn.isSelected ? mc.cOnAccent : (segHov.hovered ? mc.cText : mc.cSub)
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }

                        HoverHandler { id: segHov }
                        MouseArea {
                            id: segMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                segSc.kick(0.84);
                                Sounds.playSfx("reusables/iconbutton/click.wav");
                                if (!segBtn.isSelected) mc.picked(segBtn.modelData.id);
                            }
                        }
                    }
                }
            }
        }

        // ---- Option Buttons (Night Mode: NightButton row) ----
        Flow {
            visible: mc.night && mc.styles.length > 0
            width: parent.width
            spacing: 6

            Repeater {
                model: mc.styles
                NightLooks.NightButton {
                    required property var modelData
                    text: String(modelData.name || modelData.id)
                    on: mc.current === modelData.id
                    onClicked: {
                        if (mc.current !== modelData.id) mc.picked(modelData.id);
                    }
                }
            }
        }
    }
}
