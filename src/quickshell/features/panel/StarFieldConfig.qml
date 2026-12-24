pragma Singleton
import QtQuick
import Quickshell
import "../../"

// Persistent configuration & live drag preview for the Default panels' Starfield + Cursor-Beam backdrop.
//   settings.json: panel.starfield.{enabled, preset, starCount, maxBeams, radius, shootMs, glow, drift}
// Defaults match Mo's tuned ws7 preset (2C Comet Pulse: 100 stars, 6 beams, 290 px, 120 ms, 1.18x glow, 1.50x drift).
Singleton {
    id: root

    readonly property var defaults: ({
        enabled: true,
        preset: "comet",
        starCount: 100,
        maxBeams: 6,
        radius: 290,
        shootMs: 120,
        glow: 1.18,
        drift: 1.50
    })

    readonly property var presets: ({
        precision: { label: "1A · 1–3",    starCount: 68,  maxBeams: 3, radius: 270, shootMs: 90,  glow: 1.05, drift: 0.45, webLinks: false, cometSparks: false, hier: 1.35 },
        single:    { label: "1B · Single", starCount: 64,  maxBeams: 1, radius: 330, shootMs: 75,  glow: 1.22, drift: 0.35, webLinks: false, cometSparks: false, hier: 1.00 },
        web:       { label: "1C · Web",    starCount: 78,  maxBeams: 5, radius: 290, shootMs: 105, glow: 0.96, drift: 0.50, webLinks: true,  cometSparks: false, hier: 1.15 },
        comet:     { label: "2C · Comet",  starCount: 100, maxBeams: 6, radius: 290, shootMs: 120, glow: 1.18, drift: 1.50, webLinks: false, cometSparks: true,  hier: 1.25 }
    })

    readonly property var presetOrder: ["precision", "single", "web", "comet"]

    // Live drag preview overrides (avoid writing settings.json on every slider pixel)
    property var preview: ({})

    function raw(key, fallback) {
        if (preview && preview[key] !== undefined) return preview[key];
        const v = Config.getSetting("panel.starfield." + key, fallback);
        return (v === undefined || v === null) ? fallback : v;
    }

    function clampNum(v, lo, hi, fallback) {
        const n = Number(v);
        if (isNaN(n)) return fallback;
        return Math.max(lo, Math.min(hi, n));
    }

    readonly property bool enabled: Boolean(raw("enabled", defaults.enabled))
    readonly property string preset: {
        const p = String(raw("preset", defaults.preset));
        return presets[p] ? p : defaults.preset;
    }
    readonly property int starCount: Math.round(clampNum(raw("starCount", defaults.starCount), 24, 120, defaults.starCount))
    readonly property int maxBeams: Math.round(clampNum(raw("maxBeams", defaults.maxBeams), 1, 6, defaults.maxBeams))
    readonly property real radius: clampNum(raw("radius", defaults.radius), 110, 440, defaults.radius)
    readonly property int shootMs: Math.round(clampNum(raw("shootMs", defaults.shootMs), 0, 240, defaults.shootMs))
    readonly property real glow: clampNum(raw("glow", defaults.glow), 0.40, 1.80, defaults.glow)
    readonly property real drift: clampNum(raw("drift", defaults.drift), 0.00, 1.50, defaults.drift)

    readonly property var activePresetMeta: presets[preset] || presets[defaults.preset]
    readonly property bool webLinks: Boolean(activePresetMeta.webLinks)
    readonly property bool cometSparks: Boolean(activePresetMeta.cometSparks)
    readonly property real hierarchyPower: Number(activePresetMeta.hier || 1.25)

    function setPreview(key, val) {
        const next = Object.assign({}, preview);
        next[key] = val;
        preview = next;
    }

    function clearPreview() {
        if (Object.keys(preview).length > 0) preview = ({});
    }

    function setParam(key, val) {
        const next = Object.assign({}, preview);
        delete next[key];
        preview = next;
        Config.setSetting("panel.starfield." + key, val);
    }

    function applyPreset(name) {
        const p = presets[name];
        if (!p) return;
        clearPreview();
        Config.setSetting("panel.starfield.preset", name);
        Config.setSetting("panel.starfield.starCount", p.starCount);
        Config.setSetting("panel.starfield.maxBeams", p.maxBeams);
        Config.setSetting("panel.starfield.radius", p.radius);
        Config.setSetting("panel.starfield.shootMs", p.shootMs);
        Config.setSetting("panel.starfield.glow", p.glow);
        Config.setSetting("panel.starfield.drift", p.drift);
    }

    function resetToDefaults() {
        clearPreview();
        Config.setSetting("panel.starfield.enabled", defaults.enabled);
        Config.setSetting("panel.starfield.preset", defaults.preset);
        Config.setSetting("panel.starfield.starCount", defaults.starCount);
        Config.setSetting("panel.starfield.maxBeams", defaults.maxBeams);
        Config.setSetting("panel.starfield.radius", defaults.radius);
        Config.setSetting("panel.starfield.shootMs", defaults.shootMs);
        Config.setSetting("panel.starfield.glow", defaults.glow);
        Config.setSetting("panel.starfield.drift", defaults.drift);
    }
}
