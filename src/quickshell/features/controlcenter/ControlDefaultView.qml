import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../../"
import "../../ui"
import "../bar"
import "."
import "smart" as Smart

// The Control Center's own look ("Default" in Edit panel). What it shows and does is ControlCenter's (ctrl, actions).
Item {
    id: view
    property var ctrl
    property var closeSeq
    property var actions
    readonly property Item glassBackdrop: panelBody.glassBackdrop
    readonly property bool shortcutListening: Boolean(controlLoader.item && controlLoader.item.shortcutListening)
    readonly property real radius: ScreenEdges.modern ? ScreenEdges.rounding : Math.min(ThemeBackend.borderRadius, view.ctrl.s(28))
    // room above and below the body for the concave joins into the screen frame
    readonly property real joinRoom: ScreenEdges.modern ? radius : 0
    readonly property real dots: { const w = QsWindow.window, m = w && w.screen ? Hyprland.monitorFor(w.screen) : null; return m && m.scale > 0 ? m.scale : 1; }
    visible: view.ctrl.introStar > 0.001
    layer.enabled: view.ctrl.introStar > 0.001 && view.ctrl.introStar < 0.999
    layer.smooth: true
    layer.textureSize: Qt.size(Math.max(1, Math.round(width * view.dots)), Math.max(1, Math.round(height * view.dots)))
    layer.effect: ShaderEffect {
        property variant source
        property vector2d size: Qt.vector2d(width, height)
        property color accent: ThemeBackend.mauve
        property real open: view.ctrl.introStar
        fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/night/iris.frag.qsb"
    }

    // Passive pointer tracker so the starfield beams follow the cursor over tiles, dials, and scrolling lists
    // without blocking clicks, drags, or wheel events.
    HoverHandler {
        id: starHover
        acceptedButtons: Qt.NoButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    }

    // Same surface the Edge bar uses: flat on the screen edge, rounded on the inside,
    // with concave joins where it meets the frame.
    EdgeBackground {
        id: panelBody
        anchors.fill: parent
        anchors.topMargin: view.joinRoom
        anchors.bottomMargin: view.joinRoom
        edge: "right"
        color: ScreenEdges.modern ? ThemeBackend.base : Qt.rgba(ThemeBackend.base.r, ThemeBackend.base.g, ThemeBackend.base.b, 0.97)
        cornerRadius: view.radius
    }

    // GPU Starfield + nearest-star shooting beams (Precision Orbit Default backdrop)
    StarFieldBackdrop {
        id: starField
        anchors.fill: parent
        anchors.topMargin: view.joinRoom
        anchors.bottomMargin: view.joinRoom
        active: view.ctrl.visible && view.ctrl.introStar > 0.01
        staticPreview: !view.ctrl.visible
        edge: "right"
        cornerRadius: view.radius
        darkMode: view.ctrl.darkMode
        liquidGlass: ThemeBackend.liquidGlass
        accent: view.ctrl.cAccent
        accent2: view.ctrl.cAccent2
        pointerX: starHover.point.position.x - x
        pointerY: starHover.point.position.y - y
        pointerActive: starHover.hovered && view.ctrl.introStar > 0.65
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: view.ctrl.s(8)
        anchors.topMargin: view.ctrl.s(8) + view.joinRoom
        anchors.bottomMargin: view.ctrl.s(8) + view.joinRoom
        spacing: view.ctrl.s(5)

        // ---------- Overview / Control header (spring-sliding gradient pill), and the pencil: Edit panel ----------
        RowLayout {
            Layout.fillWidth: true
            spacing: view.ctrl.s(5)
            Rectangle {
                id: pageBox
                Layout.fillWidth: true
                Layout.preferredHeight: view.ctrl.s(42)
                Layout.maximumHeight: view.ctrl.s(42)
                radius: Math.min(ThemeBackend.borderRadius, view.ctrl.s(10))
                color: ThemeBackend.liquidGlass ? "transparent" : (view.ctrl.darkMode ? Qt.rgba(10 / 255, 14 / 255, 24 / 255, 0.26) : Qt.rgba(1, 1, 1, 0.36))
                border.width: 1
                border.color: Qt.alpha(view.ctrl.cAccent, view.ctrl.darkMode ? 0.24 : 0.28)
                opacity: view.ctrl.introTop
                transform: Translate { x: view.ctrl.rowSlideDistance * (1.0 - view.ctrl.introTop) }

                readonly property real pad: view.ctrl.s(4)
                readonly property real halfW: Math.max(10, (width - pad * 2) * 0.5)
                readonly property int tabIdx: view.ctrl.page === "control" ? 1 : 0
                Smart.SpringVal { id: tabPillX; target: pageBox.pad + pageBox.tabIdx * pageBox.halfW; stiffness: 420; damping: 0.56; eps: 0.3 }
                onWidthChanged: if (width > 20 && !tabPillX.moving) tabPillX.snap(pad + tabIdx * halfW)

                // Precision Orbit translucent accent wash + bottom glowing laser bar
                Rectangle {
                    x: tabPillX.value
                    y: pageBox.pad
                    width: pageBox.halfW
                    height: pageBox.height - pageBox.pad * 2
                    radius: Math.max(view.ctrl.s(6), pageBox.radius - pageBox.pad)
                    color: Qt.alpha(view.ctrl.cAccent, 0.14)
                    border.width: 1
                    border.color: Qt.alpha(view.ctrl.cAccent, 0.34)
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: view.ctrl.s(8)
                        anchors.rightMargin: view.ctrl.s(8)
                        anchors.bottom: parent.bottom
                        height: 2
                        radius: 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: view.ctrl.cAccent }
                            GradientStop { position: 1.0; color: view.ctrl.cAccent2 }
                        }
                    }
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: pageBox.pad
                    Repeater {
                        model: [
                            { id: "overview", ic: "󰕮", name: I18n.t("syspanel.pages.overview") },
                            { id: "control",  ic: "󰘮", name: I18n.t("syspanel.pages.control") }
                        ]
                        Item {
                            required property var modelData
                            required property int index
                            readonly property bool cur: index === pageBox.tabIdx
                            width: pageBox.halfW
                            height: parent.height
                            Row {
                                anchors.centerIn: parent
                                spacing: view.ctrl.s(7)
                                Text {
                                    text: modelData.ic
                                    font.family: ThemeBackend.iconFont
                                    font.pixelSize: view.ctrl.s(14)
                                    color: cur ? view.ctrl.cAccent : ThemeBackend.subtext0
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: modelData.name
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: view.ctrl.s(12)
                                    font.bold: cur
                                    color: cur ? ThemeBackend.text : ThemeBackend.subtext0
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (view.ctrl.page !== modelData.id) {
                                        view.ctrl.page = modelData.id;
                                        Sounds.playSfx("reusables/iconbutton/click.wav");
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Rectangle {
                Layout.preferredWidth: view.ctrl.s(42)
                Layout.preferredHeight: view.ctrl.s(42)
                radius: pageBox.radius
                color: ThemeBackend.liquidGlass ? "transparent" : editMa.containsMouse ? Qt.alpha(view.ctrl.cAccent, 0.16) : (view.ctrl.darkMode ? Qt.rgba(10 / 255, 14 / 255, 24 / 255, 0.26) : Qt.rgba(1, 1, 1, 0.36))
                border.width: 1
                border.color: editMa.containsMouse ? Qt.alpha(view.ctrl.cAccent, 0.62) : pageBox.border.color
                opacity: view.ctrl.introTop
                transform: Translate { x: view.ctrl.rowSlideDistance * (1.0 - view.ctrl.introTop) }
                Behavior on color { ColorAnimation { duration: 150 } }
                Text {
                    anchors.centerIn: parent
                    text: "󰏫"
                    font.family: ThemeBackend.iconFont
                    font.pixelSize: view.ctrl.s(15)
                    color: editMa.containsMouse ? view.ctrl.cAccent : ThemeBackend.subtext0
                }
                MouseArea {
                    id: editMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { Sounds.playSfx("reusables/clickbutton/click.wav"); view.ctrl.editLooks(); }
                }
            }
        }

        Item {
            id: pageArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            // ================= Overview =================
            ControlOverviewTab {
                id: overviewPage
                ctrl: view.ctrl
                actions: view.actions
            }

            // ================= Control =================
            Item {
                id: controlPage
                anchors.fill: parent
                visible: view.ctrl.page === "control"
                opacity: view.ctrl.pageFade

                // Settings live only while the Control tab is open
                Loader {
                    id: controlLoader
                    anchors.fill: parent
                    asynchronous: true
                    active: view.ctrl.visible && view.ctrl.page === "control"
                    sourceComponent: smartControl
                    function showRequested() {
                        if (!item || view.ctrl.requestedSettings === "") return;
                        item.gotoKey(view.ctrl.requestedSettings);
                        view.ctrl.requestedSettings = "";
                    }
                    onLoaded: showRequested()
                    Connections { target: view.ctrl; function onRequestedSettingsChanged() { controlLoader.showRequested(); } }
                }
                // the Smart Home Control (smart/SmartControl.qml: Antigravity's approved design on the real settings)
                Component {
                    id: smartControl
                    Smart.SmartControl {
                        active: view.ctrl.visible && view.ctrl.page === "control"
                        onCloseRequested: view.closeSeq.start()
                    }
                }
            }
        }
    }
}
