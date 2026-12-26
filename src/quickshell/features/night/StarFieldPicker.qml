import QtQuick
import "../../"
import "."

// Compact Starfield + Cursor-Beam settings panel swapped into LookEditor's left card
// when the outer gear button (󰒓) is active and the Default look is selected.
// Mirrors NightColorPicker's visual polish and 308 px footprint.
Column {
    id: picker
    spacing: 12

    readonly property var cfg: StarFieldConfig

    // ---------- Header: ON/OFF toggle + Reset to Mo's ws7 defaults ----------
    Item {
        width: parent.width
        height: 36

        Rectangle {
            id: enablePill
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: 32
            width: enRow.implicitWidth + 24
            radius: 16
            color: picker.cfg.enabled ? Qt.alpha(Night.accent, 0.22) : Night.veil
            border.width: 1
            border.color: picker.cfg.enabled ? Qt.alpha(Night.accent, 0.60) : Night.hair
            Behavior on color { ColorAnimation { duration: 160 } }

            Row {
                id: enRow
                anchors.centerIn: parent
                spacing: 7
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 7; height: 7; radius: 4
                    color: picker.cfg.enabled ? Night.accent : Night.dim
                }
                NightText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: picker.cfg.enabled ? "Starfield ON" : "Starfield OFF"
                    font.pixelSize: 12
                    weight: Font.Medium
                    color: picker.cfg.enabled ? Night.text : Night.sub
                }
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    Sounds.playSfx(picker.cfg.enabled ? "reusables/toggle/sfx.wav" : "reusables/switch/sfx.wav");
                    picker.cfg.setParam("enabled", !picker.cfg.enabled);
                }
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 32
            width: rstRow.implicitWidth + 20
            radius: 16
            color: rstMa.containsMouse ? Night.veilHover : Night.veil
            border.width: 1
            border.color: rstMa.containsMouse ? Qt.alpha(Night.accent, 0.45) : Night.hair
            Behavior on color { ColorAnimation { duration: 150 } }

            Row {
                id: rstRow
                anchors.centerIn: parent
                spacing: 5
                NightIcon { anchors.verticalCenter: parent.verticalCenter; text: "󰑐"; font.pixelSize: 13; color: rstMa.containsMouse ? Night.text : Night.sub }
                NightText { anchors.verticalCenter: parent.verticalCenter; text: "Reset"; font.pixelSize: 12; color: rstMa.containsMouse ? Night.text : Night.sub }
            }
            MouseArea {
                id: rstMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    Sounds.playSfx("reusables/clickbutton/click.wav");
                    picker.cfg.resetToDefaults();
                }
            }
        }
    }

    // ---------- 2x2 Preset chips ----------
    Grid {
        width: parent.width
        columns: 2
        rowSpacing: 7
        columnSpacing: 7
        Repeater {
            model: picker.cfg.presetOrder
            Rectangle {
                id: chip
                required property string modelData
                readonly property var meta: picker.cfg.presets[modelData]
                readonly property bool on: picker.cfg.preset === modelData
                width: (picker.width - 7) / 2
                height: 34
                radius: 12
                color: chip.on ? Qt.alpha(Night.accent, 0.22) : (chipMa.containsMouse ? Night.veilHover : Night.veil)
                border.width: 1
                border.color: chip.on ? Qt.alpha(Night.accent, 0.62) : Night.hair
                Behavior on color { ColorAnimation { duration: 150 } }

                NightText {
                    anchors.centerIn: parent
                    text: chip.meta ? chip.meta.label : chip.modelData
                    font.pixelSize: 12
                    weight: chip.on ? Font.DemiBold : Font.Normal
                    color: chip.on || chipMa.containsMouse ? Night.text : Night.sub
                }
                MouseArea {
                    id: chipMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Sounds.playSfx("reusables/iconbutton/click.wav");
                        picker.cfg.applyPreset(chip.modelData);
                    }
                }
            }
        }
    }

    // ---------- Subtle divider ----------
    Rectangle { width: parent.width; height: 1; color: Night.hair }

    // ---------- 6 live tuning sliders (drag previews live, release commits) ----------
    Repeater {
        model: [
            { key: "starCount", label: "Star Density",   min: 24,  max: 120, step: 2,    fmt: "int" },
            { key: "maxBeams",  label: "Max Beams",      min: 1,   max: 6,   step: 1,    fmt: "int" },
            { key: "radius",    label: "Capture Radius", min: 110, max: 440, step: 10,   fmt: "px"  },
            { key: "shootMs",   label: "Shoot Speed",    min: 0,   max: 240, step: 10,   fmt: "ms"  },
            { key: "glow",      label: "Beam Glow",      min: 0.4, max: 1.8, step: 0.02, fmt: "x"   },
            { key: "drift",     label: "Star Drift",     min: 0.0, max: 1.5, step: 0.05, fmt: "x"   }
        ]
        Column {
            id: sRow
            required property var modelData
            readonly property real curVal: Number(picker.cfg[modelData.key])
            readonly property real frac: Math.max(0, Math.min(1, (curVal - modelData.min) / Math.max(0.001, modelData.max - modelData.min)))
            width: picker.width
            spacing: 4

            Item {
                width: parent.width
                height: 16
                NightText {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: sRow.modelData.label
                    font.pixelSize: 12
                    color: Night.sub
                }
                NightText {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 12
                    color: Night.pale
                    text: {
                        const v = sRow.curVal;
                        if (sRow.modelData.fmt === "int") return String(Math.round(v));
                        if (sRow.modelData.fmt === "px") return Math.round(v) + " px";
                        if (sRow.modelData.fmt === "ms") return v <= 0 ? "0 ms" : Math.round(v) + " ms";
                        return v.toFixed(2) + "×";
                    }
                }
            }

            Item {
                id: trackHit
                width: parent.width
                height: 18

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 6
                    radius: 3
                    color: Night.veilHover
                    Rectangle {
                        width: Math.max(6, parent.width * sRow.frac)
                        height: parent.height
                        radius: 3
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: Night.accent }
                            GradientStop { position: 1.0; color: Night.pale }
                        }
                    }
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, parent.width * sRow.frac - width / 2))
                    width: sMa.pressed ? 16 : 14
                    height: width
                    radius: width / 2
                    color: "#f4f7ff"
                    border.width: 2
                    border.color: Night.accent
                    Behavior on width { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    id: sMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    preventStealing: true
                    function valFromX(mx) {
                        const t = Math.max(0, Math.min(1, mx / Math.max(1, width)));
                        const raw = sRow.modelData.min + t * (sRow.modelData.max - sRow.modelData.min);
                        const st = sRow.modelData.step;
                        const snapped = Math.round(raw / st) * st;
                        const clamped = Math.max(sRow.modelData.min, Math.min(sRow.modelData.max, snapped));
                        return Number(clamped.toFixed(sRow.modelData.fmt === "x" ? 2 : 0));
                    }
                    onPressed: (e) => picker.cfg.setPreview(sRow.modelData.key, valFromX(e.x))
                    onPositionChanged: (e) => { if (pressed) picker.cfg.setPreview(sRow.modelData.key, valFromX(e.x)); }
                    onReleased: (e) => {
                        const v = valFromX(e.x);
                        picker.cfg.setParam(sRow.modelData.key, v);
                    }
                    onCanceled: picker.cfg.clearPreview()
                }
            }
        }
    }
}
