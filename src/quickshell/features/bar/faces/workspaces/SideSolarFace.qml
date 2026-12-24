import QtQuick
import "../../../../"

// Solar planet-orb workspace style for vertical bars / WorkspaceCapsule (selectable as "solar" in Control -> Desktop -> Panel).
// Shares the exact same widget/model/wheel-scroll/auto-fold lifecycle as the other workspace faces.
Item {
    id: solarFaceRoot
    property var widget: null

    readonly property var planets: [
        { primary: "#2a1614", secondary: "#6e291c", atmo: "#ff6b35", accent: "#ff7846", hasRing: false, ringA: "#ff9b60" },
        { primary: "#1e5b9c", secondary: "#357a64", atmo: "#6cc6ff", accent: "#5ce0b8", hasRing: false, ringA: "#8ad4ff" },
        { primary: "#c99a5b", secondary: "#6e4726", atmo: "#f2c179", accent: "#f4c06a", hasRing: true,  ringA: "#f5d7a3" },
        { primary: "#103c59", secondary: "#1e8896", atmo: "#3be2d4", accent: "#3de0d0", hasRing: false, ringA: "#63e5dc" },
        { primary: "#4d2b73", secondary: "#9457b8", atmo: "#c985ff", accent: "#c884ff", hasRing: true,  ringA: "#dfb5ff" },
        { primary: "#6a95b3", secondary: "#cfe9f7", atmo: "#88e6ff", accent: "#7ce0ff", hasRing: false, ringA: "#b5f0ff" },
        { primary: "#1c3373", secondary: "#446bd1", atmo: "#6f96ff", accent: "#6d8eff", hasRing: true,  ringA: "#9bb7ff" },
        { primary: "#9c3c28", secondary: "#d6774d", atmo: "#ff8c66", accent: "#f06e50", hasRing: false, ringA: "#f59d78" }
    ]

    readonly property int rowH: widget ? widget.s(widget.isCompact ? 20 : 22) : 22
    readonly property int rowGap: widget ? widget.s(widget.isCompact ? 5 : 6) : 6
    readonly property int activeIdx: widget ? widget.activeIndex : -1

    function planetFor(wsIdx) {
        return planets[((wsIdx % planets.length) + planets.length) % planets.length];
    }

    readonly property color activeAccent: activeIdx >= 0 ? planetFor(activeIdx).accent : "#5ce0b8"
    readonly property int shownPos: {
        if (!widget || activeIdx < 0) return -1;
        const list = widget.shownIndices || [];
        return list.indexOf(activeIdx);
    }

    implicitWidth: widget ? widget.s(32) : 32
    implicitHeight: wsCol.implicitHeight

    // Delicate vertical orbital spine connecting all visible planet orbs
    Rectangle {
        visible: wsCol.implicitHeight > 20
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(solarFaceRoot.rowH * 0.5)
        width: 1
        height: Math.max(0, wsCol.implicitHeight - solarFaceRoot.rowH)
        z: 0
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.95, 0.97, 1.0, 0.22) }
            GradientStop { position: 0.85; color: Qt.rgba(0.95, 0.97, 1.0, 0.14) }
            GradientStop { position: 1.0; color: Qt.rgba(0.95, 0.97, 1.0, 0.04) }
        }
    }

    // Smoothly sliding glowing halo pill behind the active workspace planet
    Rectangle {
        id: activeHalo
        z: 1
        visible: solarFaceRoot.shownPos >= 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(0, solarFaceRoot.shownPos) * (solarFaceRoot.rowH + solarFaceRoot.rowGap)
        width: solarFaceRoot.implicitWidth
        height: solarFaceRoot.rowH
        radius: Math.round(height * 0.5)
        color: Qt.rgba(0.10, 0.13, 0.22, 0.72)
        border.width: 1
        border.color: Qt.alpha(solarFaceRoot.activeAccent, 0.65)
        Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutQuint } }
        Behavior on border.color { ColorAnimation { duration: 220 } }
    }

    Column {
        id: wsCol
        z: 2
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: solarFaceRoot.rowGap

        Repeater {
            model: widget ? widget.shownIndices : []

            delegate: Item {
                id: orbRow
                required property int modelData
                readonly property int index: modelData
                readonly property var planet: solarFaceRoot.planetFor(index)
                readonly property bool isActive: widget ? (index === widget.activeIndex) : false
                readonly property bool isOccupied: widget ? widget.isOccupied(index) : false
                readonly property bool shown: widget && typeof widget.isShown === "function" ? widget.isShown(index) : true
                readonly property bool hovered: orbMa.containsMouse

                visible: shown
                width: solarFaceRoot.implicitWidth
                height: shown ? solarFaceRoot.rowH : 0

                // Atmospheric glow behind the orb
                Rectangle {
                    anchors.centerIn: parent
                    width: orbRow.isActive ? 22 : (orbRow.hovered ? 18 : 14)
                    height: width; radius: width * 0.5
                    color: Qt.alpha(orbRow.planet.atmo, orbRow.isActive ? 0.34 : (orbRow.hovered ? 0.22 : (orbRow.isOccupied ? 0.14 : 0.06)))
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                }

                // Planetary ring for ringed exoplanets
                Rectangle {
                    visible: orbRow.planet.hasRing
                    anchors.centerIn: parent
                    width: orbRow.isActive ? 22 : 17
                    height: 5; radius: 2.5
                    rotation: -18
                    color: Qt.rgba(0, 0, 0, 0)
                    border.width: 1.2
                    border.color: Qt.alpha(orbRow.planet.ringA, orbRow.isActive ? 0.90 : (orbRow.isOccupied ? 0.62 : 0.36))
                }

                // 3D-shaded planet sphere
                Rectangle {
                    anchors.centerIn: parent
                    width: orbRow.isActive ? 13 : (orbRow.hovered ? 11 : (orbRow.isOccupied ? 10 : 8))
                    height: width; radius: width * 0.5
                    scale: orbMa.pressed ? 0.86 : 1.0
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: Qt.lighter(orbRow.planet.accent, 1.24) }
                        GradientStop { position: 0.6; color: orbRow.planet.secondary }
                        GradientStop { position: 1.0; color: orbRow.planet.primary }
                    }
                    border.width: orbRow.isActive ? 1.4 : 0.9
                    border.color: orbRow.isActive
                        ? Qt.rgba(1.0, 1.0, 1.0, 0.92)
                        : Qt.alpha(orbRow.planet.atmo, orbRow.isOccupied ? 0.72 : 0.34)
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }

                // Micro occupancy pip on the right rim when workspace holds windows
                Rectangle {
                    visible: orbRow.isOccupied && !orbRow.isActive
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3; height: 3; radius: 1.5
                    color: orbRow.planet.accent
                }

                MouseArea {
                    id: orbMa
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (widget) widget.focusWorkspace(orbRow.index)
                }
            }
        }
    }
}
