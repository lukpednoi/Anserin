import QtQuick
import "../../"

// Pure-GPU 4-slot Neon pure-ASCII shattered-glass crack layer (ZERO Canvas, ZERO fillText, 0 ms CPU on click!).
// Fixed size (baseScale only), steady Neon glow (NO white breathing/strobe), Option-1A radial-iris appear & dissolve.
Item {
    id: root
    anchors.fill: parent

    property var cracks: []
    property int crackEpoch: 0
    property int frameTick: 0
    property variant crackAtlas: null
    property real cellW: 4
    property real cellH: 7
    property real baseScale: 1.0
    property real glowAmt: 0.90
    property vector4d neonRgb: Qt.vector4d(0.32, 0.45, 1.0, 0.0)
    property vector4d darkRgb: Qt.vector4d(0.12, 0.22, 0.58, 1.0)

    Repeater {
        model: 4

        ShaderEffect {
            id: crackSlot
            required property int index

            readonly property var crack: {
                const _ep = root.crackEpoch;
                const _t = root.frameTick;
                return (root.cracks && index < root.cracks.length) ? root.cracks[index] : null;
            }
            readonly property bool hasCrack: crack !== null
            visible: hasCrack

            x: crack ? crack.bx : 0
            y: crack ? crack.by : 0
            width: crack ? crack.bw : 16
            height: crack ? crack.bh : 16

            readonly property bool dissolving: crack ? crack.state === "dissolving" : false
            readonly property real keepR: {
                const _t = root.frameTick;
                const cr = crack;
                if (!cr) return 0.0;
                if (cr.state === "dissolving") {
                    return cr.maxRadius * Math.pow(Math.max(0, 1.0 - cr.dissolveT * 1.10), 1.32);
                }
                return cr.maxRadius * Math.max(0.06, Math.min(1.0, cr.age / 0.11));
            }
            readonly property real overallAlpha: {
                const _t = root.frameTick;
                const cr = crack;
                if (!cr) return 0.0;
                if (cr.state === "dissolving") {
                    return Math.max(0, Math.min(1.0, 1.0 - Math.max(0, (cr.dissolveT - 0.72) / 0.28)));
                }
                return 1.0;
            }

            property variant uCrackAtlas: root.crackAtlas
            property vector4d uBox: Qt.vector4d(x, y, Math.max(1, width), Math.max(1, height))
            property vector4d uCenter: Qt.vector4d(
                crack ? crack.x : 0,
                crack ? crack.y : 0,
                crack ? crack.maxRadius : 1,
                keepR
            )
            property vector4d uGrid: Qt.vector4d(
                root.cellW,
                root.cellH,
                root.baseScale,
                crack ? crack.seed : 0.1
            )
            property vector4d uState: Qt.vector4d(
                overallAlpha,
                root.glowAmt,
                dissolving ? 1.0 : 0.0,
                crack ? crack.dissolveT : 0.0
            )
            property vector4d uNeonRgb: root.neonRgb
            property vector4d uDarkRgb: root.darkRgb

            fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_crack_gpu.frag.qsb"
            onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiScorpionCrackLayer: crackShader failed:", log)
        }
    }
}
