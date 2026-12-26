import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../../"
import "../../../ui/expressive"
import "."

// Smart Music style ("m5", Smart Glasses HUD): drawn at the Music page's design size (625 x 565) and scaled by
// MusicPopup (`host`). Left: big elapsed clock, title, output + source rows, Classic-style lyrics or the
// liquid-mercury Equalizer, and a morphing bottom bar. Right: a spinning vinyl with a glowing arc to seek
// (time shows only while dragging). Behind: slow blurred orbs. Edit module → Music: Smart sets the Tone.
Item {
    id: stage

    required property Item host
    property real renderScale: 1
    property real pageScale: 1
    readonly property bool frameless: Boolean(host && host.frameless)

    width: 625
    height: 565

    SmartMusicState {
        id: musicState
        host: stage.host
        active: stage.visible && Boolean(stage.host && stage.host.active)
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: stage.frameless ? 0 : Math.min(ThemeBackend.clampedBorderRadius, 22)
        color: stage.frameless ? "transparent" : (st ? st.cPageBg : ThemeBackend.base)
        border.width: stage.frameless ? 0 : 1
        border.color: st ? st.cOutline : ThemeBackend.surface2
        clip: !stage.frameless

        readonly property var st: musicState

        readonly property bool orbsEnabled: !stage.frameless && Boolean(st && st.showBgOrbs)
        readonly property real orbitPhase: st ? st.orbitTime : 0.7

        Rectangle {
            id: cardMask
            anchors.fill: parent
            radius: card.radius
            visible: false
            layer.enabled: !stage.frameless
        }

        // Rounded-corner clipped visual interior (Orbs + optical sheen + right clipped vinyl stage)
        Item {
            id: clippedInterior
            anchors.fill: parent
            layer.enabled: !stage.frameless
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: cardMask
            }

            // 1. WS4-STYLE WHISPER-SOFT AMBIENT ORBS (endless Lissajous drift + subtle Cava bass breath)
            Item {
                id: orbsLayer
                anchors.fill: parent
                opacity: card.orbsEnabled ? 1.0 : 0.0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 300 } }

                Item {
                    id: orbsSrc
                    anchors.fill: parent
                    visible: false
                    layer.enabled: orbsLayer.visible

                    readonly property real bassLift: (card.st && card.st.playing) ? (1.0 + card.st.bassEnergy * 0.085) : 1.0
                    readonly property real playFade: (card.st && card.st.playing) ? 1.0 : 0.72

                    // Primary orb (matches ws4 Weather/System 340px drift geometry)
                    Rectangle {
                        width: 340; height: 340; radius: 170
                        scale: orbsSrc.bassLift
                        x: parent.width * 0.44 - 170 + Math.cos(card.orbitPhase) * 145
                        y: parent.height * 0.36 - 170 + Math.sin(card.orbitPhase * 0.79) * 85
                        color: card.st ? card.st.orbColor1 : ThemeBackend.mauve
                        Behavior on color { ColorAnimation { duration: 600 } }
                        opacity: (card.st && card.st.isLight ? 0.17 : 0.15) * orbsSrc.playFade
                        Behavior on opacity { NumberAnimation { duration: 500 } }
                    }

                    // Secondary harmonic orb counter-drifting smoothly (360px)
                    Rectangle {
                        width: 360; height: 360; radius: 180
                        scale: orbsSrc.bassLift
                        x: parent.width * 0.56 - 180 + Math.sin(card.orbitPhase * 0.61 + 2.1) * -150
                        y: parent.height * 0.68 - 180 + Math.cos(card.orbitPhase * 0.83 + 1.0) * 90
                        color: card.st ? card.st.orbColor2 : ThemeBackend.blue
                        Behavior on color { ColorAnimation { duration: 600 } }
                        opacity: (card.st && card.st.isLight ? 0.14 : 0.12) * orbsSrc.playFade
                        Behavior on opacity { NumberAnimation { duration: 500 } }
                    }

                    // Subtle third atmospheric accent orb drifting softly behind lower HUD
                    Rectangle {
                        width: 280; height: 280; radius: 140
                        x: parent.width * 0.32 - 140 + Math.cos(card.orbitPhase * 0.53 + 3.4) * 120
                        y: parent.height * 0.74 - 140 + Math.sin(card.orbitPhase * 0.71 + 2.2) * 65
                        color: card.st ? card.st.orbColor3 : ThemeBackend.lavender
                        Behavior on color { ColorAnimation { duration: 600 } }
                        opacity: (card.st && card.st.isLight ? 0.11 : 0.09) * orbsSrc.playFade
                        Behavior on opacity { NumberAnimation { duration: 500 } }
                    }

                    // Seamless vinyl-disc bass-reactive halo (shares full-card blur pass -> zero seam!)
                    Rectangle {
                        width: 340; height: 340; radius: 170
                        x: parent.width - 196
                        y: (parent.height - 340) * 0.5
                        scale: 1.0 + (card.st && card.st.playing ? card.st.bassEnergy * 0.10 : 0.0)
                        color: card.st ? card.st.orbColor1 : ThemeBackend.mauve
                        Behavior on color { ColorAnimation { duration: 600 } }
                        opacity: card.st
                            ? ((card.st.isLight ? 0.16 : 0.22) + (card.st.playing ? card.st.bassEnergy * 0.14 : 0.0))
                            : 0.18
                    }
                }

                MultiEffect {
                    anchors.fill: parent
                    source: orbsSrc
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 64
                    autoPaddingEnabled: false
                    opacity: card.st && card.st.isGlass ? 0.66 : 1.0
                }
            }

            // 2. Subtle optical glass sheen across the card surface
            Rectangle {
                anchors.fill: parent
                visible: !stage.frameless
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: card.st && card.st.isLight ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.045) }
                    GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
                    GradientStop { position: 1.0; color: card.st ? Qt.rgba(card.st.orbColor1.r, card.st.orbColor1.g, card.st.orbColor1.b, card.st.isLight ? 0.05 : 0.04) : Qt.rgba(1, 1, 1, 0.0) }
                }
            }

            // 3. RIGHT ARCHITECTURAL VINYL DISC + INTERACTIVE GLOWING SEEK ARC
            SmartMusicVinylStage {
                id: vinylStage
                st: card.st
                x: parent.width - 196 - 28
                y: (parent.height - height) * 0.5
            }
        }

        // 4. LEFT SMART GLASSES AR HUD STACK
        ColumnLayout {
            id: hudCol
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.margins: 28
            width: 376
            spacing: 15

            // ── 4A. HERO ELAPSED CLOCK (NO HAIRLINE SCRUBBER!) + TRACK IDENTITY ──
            Column {
                Layout.fillWidth: true
                Layout.fillHeight: false
                spacing: 6

                Row {
                    spacing: 8

                    Text {
                        text: card.st ? card.st.formatTime(card.st.trackPos) : "00:00"
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: 44
                        font.weight: Font.ExtraLight
                        font.letterSpacing: -1.2
                        color: card.st ? card.st.ink : ThemeBackend.text
                        lineHeight: 0.95
                    }

                    Text {
                        text: "/ " + (card.st ? card.st.formatTime(card.st.duration) : "00:00")
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Light
                        color: card.st ? card.st.inkMuted : ThemeBackend.subtext1
                    }

                    // Subtle 5-bar live acoustic micro-meter beside timestamp
                    Row {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 8
                        spacing: 3
                        opacity: card.st && card.st.playing ? 0.92 : 0.30
                        Behavior on opacity { NumberAnimation { duration: 240 } }

                        Repeater {
                            model: 5
                            Item {
                                required property int index
                                width: 2; height: 14
                                readonly property real lvl: (card.st && card.st.bars5 && card.st.bars5.length > index)
                                    ? Number(card.st.bars5[index] || 0.08) : 0.08
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: 2
                                    height: Math.max(2, Math.round(2 + lvl * 12))
                                    radius: 1
                                    color: card.st ? card.st.accent : ThemeBackend.mauve
                                }
                            }
                        }
                    }
                }

                // Track Title with smooth horizontal marquee when overflowing
                Item {
                    id: titleClip
                    width: parent.width
                    height: 28
                    clip: true
                    readonly property bool overflows: titlePrimary.implicitWidth > width

                    Item {
                        id: marqueeWrap
                        height: parent.height
                        Row {
                            spacing: 42
                            Text {
                                id: titlePrimary
                                text: card.st ? card.st.trackTitle : ""
                                font.family: ThemeBackend.fontFamily
                                font.pixelSize: 20
                                font.weight: Font.Light
                                color: card.st ? card.st.ink : ThemeBackend.text
                            }
                            Text {
                                visible: titleClip.overflows
                                text: titlePrimary.text
                                font.family: ThemeBackend.fontFamily
                                font.pixelSize: 20
                                font.weight: Font.Light
                                color: card.st ? card.st.ink : ThemeBackend.text
                            }
                        }
                        SequentialAnimation on x {
                            loops: Animation.Infinite
                            running: card.visible && titleClip.overflows && Boolean(card.st && card.st.active)
                            PauseAnimation { duration: 2400 }
                            NumberAnimation {
                                from: 0
                                to: -(titlePrimary.implicitWidth + 42)
                                duration: Math.max(2400, (titlePrimary.implicitWidth + 42) * 24)
                            }
                            PropertyAction { target: marqueeWrap; property: "x"; value: 0 }
                        }
                        Binding { target: marqueeWrap; property: "x"; value: 0; when: !titleClip.overflows }
                    }
                }

                Text {
                    visible: Boolean(card.st && card.st.trackSub !== "")
                    width: parent.width
                    elide: Text.ElideRight
                    text: card.st ? card.st.trackSub : ""
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Light
                    color: card.st ? card.st.inkSoft : ThemeBackend.subtext0
                }
            }

            // ── 4B. TELEMETRY ROWS: Speaker · Vol% & via <Source> ──
            Column {
                Layout.fillWidth: true
                Layout.fillHeight: false
                spacing: 7

                // Speaker + Volume (click cycles output, wheel steps volume)
                Item {
                    width: Math.min(340, spkRow.implicitWidth + 8); height: 22
                    Row {
                        id: spkRow; anchors.verticalCenter: parent.verticalCenter; spacing: 9
                        Text {
                            text: card.st ? card.st.deviceIcon : "󰓃"
                            font.family: ThemeBackend.iconFont; font.pixelSize: 15
                            color: card.st ? card.st.accent : ThemeBackend.mauve
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            width: Math.min(implicitWidth, 300); elide: Text.ElideRight
                            text: card.st ? (card.st.deviceName + ", " + (card.st.outputMuted ? "Muted" : (Math.round(card.st.volumePct) + "%"))) : ""
                            font.family: ThemeBackend.fontFamily; font.pixelSize: 13; font.weight: Font.Light
                            color: spkMa.containsMouse ? (card.st ? card.st.ink : ThemeBackend.text) : (card.st ? card.st.inkSoft : ThemeBackend.subtext0)
                        }
                    }
                    MouseArea {
                        id: spkMa; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: if (card.st) card.st.cycleOutput()
                        onWheel: (w) => { if (card.st) card.st.stepVolume(w.angleDelta.y > 0 ? 5 : -5); w.accepted = true; }
                    }
                }

                // via <Source> (live breathing status dot + click cycles the player)
                Item {
                    id: viaItem
                    readonly property bool canCycle: Boolean(card.st && card.st.canCycleSource)
                    width: Math.min(340, viaRow.implicitWidth + 8); height: 22
                    Row {
                        id: viaRow; anchors.verticalCenter: parent.verticalCenter; spacing: 9
                        Text {
                            text: "󰎈"
                            font.family: ThemeBackend.iconFont; font.pixelSize: 15
                            color: card.st ? card.st.accent : ThemeBackend.mauve
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            width: Math.min(implicitWidth, 286); elide: Text.ElideRight
                            text: I18n.t("music.via_source", { "source": card.st ? card.st.sourceLabel : "Media" })
                            font.family: ThemeBackend.fontFamily; font.pixelSize: 13; font.weight: Font.Light
                            color: (viaMa.containsMouse && viaItem.canCycle)
                                ? (card.st ? card.st.ink : ThemeBackend.text)
                                : (card.st ? card.st.inkSoft : ThemeBackend.subtext0)
                        }
                        Rectangle {
                            visible: Boolean(card.st && card.st.playing)
                            width: 6; height: 6; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            color: card.st ? card.st.accent : ThemeBackend.mauve
                            opacity: card.st ? (0.45 + card.st.bassEnergy * 0.55) : 0.6
                        }
                    }
                    MouseArea {
                        id: viaMa; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true
                        cursorShape: viaItem.canCycle ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: if (viaItem.canCycle && card.st) card.st.cycleSource()
                    }
                }
            }

            // Delicate fading hairline divider
            Rectangle {
                Layout.fillWidth: false; Layout.preferredWidth: 244; Layout.preferredHeight: 1; Layout.fillHeight: false
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: card.st ? card.st.hairline : ThemeBackend.surface2 }
                    GradientStop { position: 1.0; color: card.st ? Qt.rgba(card.st.hairline.r, card.st.hairline.g, card.st.hairline.b, 0.0) : Qt.rgba(1, 1, 1, 0.0) }
                }
            }

            // ── 4C. ADAPTIVE MIDDLE STAGE: Kinetic Lyrics <-> 10-Band Liquid Mercury GPU EQ ──
            Item {
                id: midStage
                Layout.fillWidth: true
                Layout.fillHeight: true

                SmartMusicLyricsStage {
                    anchors.fill: parent
                    st: card.st
                    opacity: (card.st && !card.st.eqOpen) ? 1.0 : 0.0
                    visible: opacity > 0.01
                    y: (card.st && !card.st.eqOpen) ? 0 : -12
                    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on y { SpringAnimation { spring: ExMotion.qtSpring("spatialDefault"); damping: ExMotion.qtDamping("spatialDefault") } }
                }

                SmartMusicEqStage {
                    anchors.fill: parent
                    st: card.st
                    opacity: (card.st && card.st.eqOpen) ? 1.0 : 0.0
                    visible: opacity > 0.01
                    y: (card.st && card.st.eqOpen) ? 0 : 14
                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Behavior on y { SpringAnimation { spring: ExMotion.qtSpring("spatialDefault"); damping: ExMotion.qtDamping("spatialDefault") } }
                }
            }

            // ── 4D. EXPRESSIVE MORPHING BOTTOM BAR ──
            SmartMusicBottomBar {
                st: card.st
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                Layout.fillHeight: false
                onPickLyricsFile: card.st.pickLyricsFile()
            }
        }
    }
}
