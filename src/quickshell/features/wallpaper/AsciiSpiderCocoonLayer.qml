import QtQuick
import "../../"

// Pure-GPU 4-slot tight-bbox code-capture & 5-second pure-white ASCII silk cocoon layer.
// Zero Canvas, zero fillText, 0% GPU when no cocoons exist! Imperatively synced for locked 60 FPS.
Item {
    id: root
    anchors.fill: parent

    property variant silkAtlas: null
    property variant codeTex: null
    property real cellW: 4
    property real cellH: 7
    property real baseScale: 1.0
    property real clock: 0.0

    function syncSlots(bundles, spiders) {
        const bLen = bundles ? bundles.length : 0;
        const sLen = spiders ? spiders.length : 0;
        const sw = Math.max(1, root.width);
        const sh = Math.max(1, root.height);
        const bSc = root.baseScale;

        for (let i = 0; i < 4; i++) {
            const slot = cocoonRepeater.itemAt(i);
            if (!slot) continue;
            if (i >= bLen) {
                if (slot.visible) slot.visible = false;
                continue;
            }
            const b = bundles[i];
            const wrapSp = (b.state === "wrapping" && b.wrappingSpiderIdx >= 0 && b.wrappingSpiderIdx < sLen)
                ? spiders[b.wrappingSpiderIdx]
                : null;
            const padPx = wrapSp ? Math.ceil(128 * bSc) : Math.ceil(72 * bSc);
            const bx0 = Math.max(0, Math.floor(b.x - padPx));
            const by0 = Math.max(0, Math.floor(b.y - padPx));
            const bx1 = Math.min(sw, Math.ceil(b.x + padPx));
            const by1 = Math.min(sh, Math.ceil(b.y + padPx));
            const bw = Math.max(16, bx1 - bx0);
            const bh = Math.max(16, by1 - by0);

            let stNum = 3.0;
            if (b.state === "snagged") stNum = 0.0;
            else if (b.state === "wrapping") stNum = 1.0;
            else if (b.state === "cocoon") stNum = 2.0;

            let lifeFade = 1.0;
            if (b.state === "dissolving") lifeFade = Math.max(0.0, Math.min(1.0, 1.0 - b.dissolveT));
            else if (b.state === "cocoon") lifeFade = Math.max(0.0, Math.min(1.0, (b.ttl - b.age) / 0.75));
            const dissolveScale = b.state === "dissolving" ? Math.max(0.25, 1.0 - b.dissolveT * 0.55) : 1.0;

            slot.visible = true;
            slot.x = bx0;
            slot.y = by0;
            slot.width = bw;
            slot.height = bh;
            slot.uBox = Qt.vector4d(bx0, by0, bw, bh);
            slot.uInfo = Qt.vector4d(b.x, b.y, stNum, b.state === "wrapping" ? b.wrapProgress : 1.0);
            slot.uExtra = Qt.vector4d(bSc, b.seed, root.clock, b.captureScrollTime);
            slot.uGrid = Qt.vector4d(root.cellW, root.cellH, sw, sh);
            slot.uWrapFlag = Qt.vector4d(wrapSp ? 1.0 : 0.0, wrapSp ? wrapSp.wrapClock : 0.0, lifeFade, dissolveScale);
            if (wrapSp) {
                const L = wrapSp.legs;
                slot.uLegTips01 = Qt.vector4d(L[0].rfx, L[0].rfy, L[1].rfx, L[1].rfy);
                slot.uLegTips23 = Qt.vector4d(L[2].rfx, L[2].rfy, L[3].rfx, L[3].rfy);
            }
        }
    }

    Repeater {
        id: cocoonRepeater
        model: 4

        ShaderEffect {
            id: cocoonSlot
            visible: false
            x: 0; y: 0; width: 16; height: 16

            property variant uSilkAtlas: root.silkAtlas
            property variant uCodeTex: root.codeTex
            property vector4d uBox: Qt.vector4d(0, 0, 16, 16)
            property vector4d uInfo: Qt.vector4d(0, 0, 0, 0)
            property vector4d uExtra: Qt.vector4d(1, 0, 0, 0)
            property vector4d uGrid: Qt.vector4d(4, 7, 1600, 900)
            property vector4d uWrapFlag: Qt.vector4d(0, 0, 0, 1)
            property vector4d uLegTips01: Qt.vector4d(0, 0, 0, 0)
            property vector4d uLegTips23: Qt.vector4d(0, 0, 0, 0)

            fragmentShader: "file://" + Caching.anserinDir + "/assets/shaders/ui/ascii_spider_cocoon.frag.qsb"
            onStatusChanged: if (status === ShaderEffect.Error) console.warn("AsciiSpiderCocoonLayer: cocoonShader failed:", log)
        }
    }
}
