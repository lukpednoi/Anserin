import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../../../../../"
import "WelcomeSpaceConfig.js" as Cfg

// Pure-code deep-space Welcome cover banner & README banner source.
// Always dark space across Dark, Light, Glass, and Night looks.
// All loop animations stop immediately when `active` becomes false; zero WheelHandler/MouseArea.
Rectangle {
    id: root
    property var app: null
    property bool active: false
    property bool showVersion: true
    property string versionText: ""
    property real cardRadius: 18

    // Override hooks for standalone 2x README PNG export without Control Center host
    property color accentColor: app ? app.cAccent : "#9cc4ff"
    property color accentColor2: app ? app.cAccent2 : "#c9b2ff"
    property string monoFont: (app && app.uiFont) ? app.uiFont : "JetBrains Mono"
    property real exportScaleOverride: 0

    readonly property real sx: width > 0 ? (width / Cfg.DESIGN_W) : 1.0
    readonly property real sy: height > 0 ? (height / Cfg.DESIGN_H) : 1.0
    readonly property real k: Math.min(sx, sy)
    readonly property real dpr: {
        if (exportScaleOverride > 0) return exportScaleOverride;
        const w = QsWindow.window;
        const m = w && w.screen ? Hyprland.monitorFor(w.screen) : null;
        return (m && m.scale > 0) ? m.scale : 1;
    }

    readonly property var starList: Cfg.generateStars()
    readonly property string anserinSrc: Caching.anserinDir || (Quickshell.env("ANSERIN_DIR") || "")
    readonly property string fredokaSource: anserinSrc !== "" ? ("file://" + anserinSrc + "/assets/fonts/Fredoka-Variable.ttf") : ""

    radius: cardRadius
    color: "#020307"
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.11)
    clip: true

    // Unified gentle animation phases (all stop cleanly when `active` is false!)
    property real twinklePhase: 0
    property real astroPhase: 0
    property real alienPhase: 0
    property real beamPhase: 0
    property real starAngle: 0
    property real starPulse: 0

    NumberAnimation { target: root; property: "twinklePhase"; from: 0; to: Math.PI * 2; duration: 6400; loops: Animation.Infinite; running: root.active }
    NumberAnimation { target: root; property: "astroPhase";   from: 0; to: Math.PI * 2; duration: Cfg.DUCKS.astronaut.durMs; loops: Animation.Infinite; running: root.active }
    NumberAnimation { target: root; property: "alienPhase";   from: 0; to: Math.PI * 2; duration: Cfg.DUCKS.alien.durMs;     loops: Animation.Infinite; running: root.active }
    NumberAnimation { target: root; property: "beamPhase";    from: 0; to: Math.PI * 2; duration: 2400; loops: Animation.Infinite; running: root.active }
    NumberAnimation { target: root; property: "starAngle";    from: 0; to: 360;         duration: 18000; loops: Animation.Infinite; running: root.active }
    SequentialAnimation {
        running: root.active
        loops: Animation.Infinite
        NumberAnimation { target: root; property: "starPulse"; to: 1; duration: 1100; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "starPulse"; to: 0; duration: 1300; easing.type: Easing.InOutSine }
    }

    // Load exact rounded Fredoka font
    FontLoader {
        id: fredoka
        source: root.fredokaSource
    }
    readonly property string titleFamily: fredoka.status === FontLoader.Ready ? fredoka.name : (app ? app.uiFont : "sans-serif")

    // 1. Deep space gradient + nebula glow + readability scrim
    Image {
        anchors.fill: parent
        source: Cfg.dataUri(Cfg.backdropSvg())
        fillMode: Image.PreserveAspectCrop
        smooth: true
        sourceSize: Qt.size(Math.max(1, Math.round(root.width * root.dpr)), Math.max(1, Math.round(root.height * root.dpr)))
    }

    // 2. Deterministic multi-tier starfield with soft radial halos
    Item {
        id: starLayer
        anchors.fill: parent
        readonly property string glowUri: Cfg.dataUri(Cfg.dotGlowSvg())
        readonly property string sparkUri: Cfg.dataUri(Cfg.sparkleSvg())

        Repeater {
            model: root.starList
            Item {
                id: st
                required property var modelData
                readonly property real tw: 0.68 + 0.32 * Math.sin(root.twinklePhase + modelData.phase)
                x: modelData.x * root.sx
                y: modelData.y * root.sy

                Image {
                    visible: st.modelData.tier === 2
                    anchors.centerIn: parent
                    width: st.modelData.r * 10.4 * root.k
                    height: width
                    source: starLayer.glowUri
                    opacity: 0.58 * st.tw
                    smooth: true
                    sourceSize: Qt.size(Math.max(8, Math.round(width * root.dpr)), Math.max(8, Math.round(height * root.dpr)))
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(1, st.modelData.r * 2 * root.k)
                    height: width
                    radius: width * 0.5
                    color: st.modelData.c
                    opacity: st.modelData.a * st.tw
                }
            }
        }

        Repeater {
            model: Cfg.SPARKLES
            Image {
                required property var modelData
                readonly property real tw: 0.48 + 0.52 * (0.5 + 0.5 * Math.sin(root.twinklePhase * 2.0 + modelData.phase))
                x: modelData.x * root.sx - width * 0.5
                y: modelData.y * root.sy - height * 0.5
                width: modelData.r * 2.4 * root.k
                height: width
                source: starLayer.sparkUri
                opacity: 0.72 * tw
                smooth: true
                sourceSize: Qt.size(Math.max(8, Math.round(width * root.dpr)), Math.max(8, Math.round(height * root.dpr)))
            }
        }
    }

    // 3. Duck 1: Astronaut Duck (bill completely inside bubble space helmet!)
    Item {
        id: astroWrap
        readonly property var cfg: Cfg.DUCKS.astronaut
        readonly property real baseW: 318 * cfg.scale * root.k
        readonly property real baseH: 302 * cfg.scale * root.k
        width: baseW
        height: baseH
        x: (cfg.x + Math.sin(root.astroPhase + 0.2) * cfg.driftX) * root.sx - width * 0.5
        y: (cfg.y + Math.cos(root.astroPhase + 0.26) * cfg.driftY) * root.sy - height * 0.5
        rotation: cfg.rot + Math.sin(root.astroPhase + 1.0) * cfg.driftRot

        Image {
            anchors.fill: parent
            source: Cfg.dataUri(Cfg.astronautDuckSvg())
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            sourceSize: Qt.size(Math.max(1, Math.round(width * root.dpr * 1.5)), Math.max(1, Math.round(height * root.dpr * 1.5)))
        }
    }

    // 4. Duck 2: Solid-Green Alien Duck with Antennae riding a Mini UFO (flipped horizontally)
    Item {
        id: alienWrap
        readonly property var cfg: Cfg.DUCKS.alien
        readonly property real baseW: 286 * cfg.scale * root.k
        readonly property real baseH: 300 * cfg.scale * root.k
        width: baseW
        height: baseH
        x: (cfg.x + Math.sin(root.alienPhase + 1.7) * cfg.driftX) * root.sx - width * 0.5
        y: (cfg.y + Math.cos(root.alienPhase + 2.2) * cfg.driftY) * root.sy - height * 0.5
        rotation: cfg.rot + Math.sin(root.alienPhase + 2.5) * cfg.driftRot

        // Mirror wrapper (separate from outer rotation per PITFALLS transform order rule)
        Item {
            anchors.fill: parent
            transform: Scale { origin.x: alienWrap.width * 0.5; origin.y: alienWrap.height * 0.5; xScale: -1; yScale: 1 }

            // Hover beam underneath saucer
            Image {
                x: 0
                y: 0
                width: alienWrap.width
                height: alienWrap.height * (380 / 300)
                source: Cfg.dataUri(Cfg.ufoBeamSvg())
                opacity: 0.72 + 0.28 * Math.sin(root.beamPhase)
                smooth: true
                sourceSize: Qt.size(Math.max(1, Math.round(width * root.dpr)), Math.max(1, Math.round(height * root.dpr)))
            }

            Image {
                anchors.fill: parent
                source: Cfg.dataUri(Cfg.alienDuckUfoSvg())
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                sourceSize: Qt.size(Math.max(1, Math.round(width * root.dpr * 1.5)), Math.max(1, Math.round(height * root.dpr * 1.5)))
            }

            // Animated UFO rim lights (pure GPU rectangles, zero re-rasterizing!)
            Repeater {
                model: Cfg.UFO_LIGHTS
                Rectangle {
                    required property var modelData
                    readonly property real lx: (modelData.x - 66) / 286
                    readonly property real ly: (modelData.y + 26) / 300
                    x: lx * alienWrap.width - width * 0.5
                    y: ly * alienWrap.height - height * 0.5
                    width: Math.max(1.8, modelData.r * 2 * Cfg.DUCKS.alien.scale * root.k)
                    height: width
                    radius: width * 0.5
                    color: modelData.c
                    opacity: 0.45 + 0.55 * (0.5 + 0.5 * Math.sin(root.beamPhase * 1.6 + modelData.phase))
                }
            }
        }
    }

    // 5. Left Zone: Pure Anserin Logo (frameless, hollow evenodd vector, zero MultiEffect/FBOs, no click bounce!)
    Image {
        id: logoZone
        x: Cfg.LOGO.x * root.sx
        y: (root.height - height) * 0.5
        width: Cfg.LOGO.size * root.k
        height: width
        source: Cfg.dataUri(Cfg.logoSvg(root.accentColor.toString(), root.accentColor2.toString()))
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        sourceSize: Qt.size(Math.max(1, Math.round(width * root.dpr * 1.5)), Math.max(1, Math.round(height * root.dpr * 1.5)))
    }

    // 6. Center Zone: "Anserın shell" in Fredoka with small elevated 4-point star above dotless ı
    Row {
        id: titleRow
        readonly property int bigPx: Math.max(12, Math.round(Cfg.TITLE.bigSize * root.k))
        readonly property int smallPx: Math.max(8, Math.round(Cfg.TITLE.smallSize * root.k))
        readonly property int gapPx: Math.max(2, Math.round(Cfg.TITLE.gapPx * root.k))
        x: Math.round(Cfg.TITLE.centerX * root.sx - width * 0.5)
        y: Math.round(Cfg.TITLE.baselineY * root.sy - bigMetrics.ascent)

        FontMetrics { id: bigMetrics; font.family: root.titleFamily; font.pixelSize: titleRow.bigPx }
        FontMetrics { id: smallMetrics; font.family: root.titleFamily; font.pixelSize: titleRow.smallPx }

        Text {
            text: "Anser"
            font.family: root.titleFamily
            font.pixelSize: titleRow.bigPx
            font.variableAxes: ({ "wght": 650 })
            color: Cfg.TITLE.bigColor
        }
        Item {
            id: idotSlot
            width: idotText.implicitWidth
            height: idotText.implicitHeight
            Text {
                id: idotText
                text: "ı"
                font.family: root.titleFamily
                font.pixelSize: titleRow.bigPx
                font.variableAxes: ({ "wght": 650 })
                color: Cfg.TITLE.bigColor
            }
            // Small cosmic 4-point star elevated nicely above the dotless ı
            Item {
                width: Math.max(10, Math.round(17 * root.k))
                height: width
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(bigMetrics.ascent - 35 * root.k - height * 0.5)
                Image {
                    anchors.fill: parent
                    source: Cfg.dataUri(Cfg.titleStarGlowSvg())
                    opacity: 0.64 + 0.30 * root.starPulse
                    smooth: true
                    sourceSize: Qt.size(Math.max(12, Math.round(width * root.dpr * 1.5)), Math.max(12, Math.round(height * root.dpr * 1.5)))
                }
                Image {
                    anchors.centerIn: parent
                    width: Math.max(8, Math.round(12 * root.k))
                    height: width
                    source: Cfg.dataUri(Cfg.titleStarSvg())
                    rotation: root.starAngle
                    scale: 0.90 + 0.14 * root.starPulse
                    smooth: true
                    sourceSize: Qt.size(Math.max(12, Math.round(width * root.dpr * 1.5)), Math.max(12, Math.round(height * root.dpr * 1.5)))
                }
            }
        }
        Text {
            text: "n"
            font.family: root.titleFamily
            font.pixelSize: titleRow.bigPx
            font.variableAxes: ({ "wght": 650 })
            color: Cfg.TITLE.bigColor
        }
        Item { width: titleRow.gapPx; height: 1 }
        Text {
            y: Math.round(bigMetrics.ascent - smallMetrics.ascent)
            text: "shell"
            font.family: root.titleFamily
            font.pixelSize: titleRow.smallPx
            font.variableAxes: ({ "wght": 460 })
            color: Cfg.TITLE.smallColor
        }
    }

    // 7. Bottom-Right Version Badge (hidden when showVersion === false for README banner)
    Rectangle {
        visible: root.showVersion && root.versionText !== ""
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: Math.round(12 * root.k)
        anchors.bottomMargin: Math.round(10 * root.k)
        height: Math.max(18, Math.round(20 * root.k))
        width: verLabel.implicitWidth + Math.round(18 * root.k)
        radius: height * 0.5
        color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.14)
        border.width: 1
        border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.34)

        Text {
            id: verLabel
            anchors.centerIn: parent
            text: root.versionText
            font.family: root.monoFont
            font.pixelSize: Math.max(9, Math.round(10 * root.k))
            font.weight: Font.DemiBold
            font.letterSpacing: 0.2
            color: root.accentColor
        }
    }
}
