pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

// Registry and persistent settings store for custom *.Anserin interactive wallpapers.
// Scans built-in src/assets/wallpapers/anserin/*.Anserin plus user *.Anserin manifests
// in wallpaperDir (and wallpaperDir/Anserin).
Scope {
    id: root

    readonly property string builtInDir: Caching.anserinDir + "/assets/wallpapers/anserin"
    readonly property string userWallpaperDir: {
        const _r = Config.rawSettings;
        return Config.getSetting("wallpaperDir", "") || Config.getSetting("wallpaper_dir", "")
            || Quickshell.env("WALLPAPER_DIR") || (Quickshell.env("HOME") + "/Pictures/Wallpapers");
    }

    readonly property var eyeDefaults: ({
        preset: "original",
        scale: 1.0,
        cellSize: 11,
        pupilBase: 0.24,
        gazeSens: 1.0,
        glow: 0.65,
        autoBlink: true,
        saccades: true,
        pupilReact: true
    })

    readonly property var presetOrder: ["original", "crimson", "emerald", "amber", "violet"]
    readonly property var eyePresets: ({
        original: {
            name: "Original",
            swatch: "#5ef5e8",
            scleraHi:  Qt.vector4d(252/255, 247/255, 190/255, 1),
            scleraMid: Qt.vector4d(222/255, 232/255, 198/255, 1),
            scleraLo:  Qt.vector4d(78/255,  148/255, 224/255, 1),
            scleraRim: Qt.vector4d(28/255,  64/255,  176/255, 1),
            irisInner: Qt.vector4d(148/255, 255/255, 234/255, 1),
            irisMid:   Qt.vector4d(62/255,  234/255, 246/255, 1),
            irisOuter: Qt.vector4d(44/255,  106/255, 250/255, 1),
            limbal:    Qt.vector4d(22/255,  46/255,  148/255, 1),
            specTint:  Qt.vector4d(255/255, 252/255, 214/255, 1),
            glowRgb:   Qt.vector4d(32/255,  112/255, 245/255, 1)
        },
        crimson: {
            name: "Crimson",
            swatch: "#ff4b5c",
            scleraHi:  Qt.vector4d(250/255, 238/255, 218/255, 1),
            scleraMid: Qt.vector4d(222/255, 190/255, 184/255, 1),
            scleraLo:  Qt.vector4d(156/255, 48/255,  72/255,  1),
            scleraRim: Qt.vector4d(78/255,  18/255,  34/255,  1),
            irisInner: Qt.vector4d(255/255, 214/255, 136/255, 1),
            irisMid:   Qt.vector4d(255/255, 76/255,  86/255,  1),
            irisOuter: Qt.vector4d(188/255, 26/255,  52/255,  1),
            limbal:    Qt.vector4d(86/255,  10/255,  28/255,  1),
            specTint:  Qt.vector4d(255/255, 244/255, 228/255, 1),
            glowRgb:   Qt.vector4d(220/255, 32/255,  56/255,  1)
        },
        emerald: {
            name: "Emerald",
            swatch: "#38f59a",
            scleraHi:  Qt.vector4d(238/255, 252/255, 212/255, 1),
            scleraMid: Qt.vector4d(192/255, 236/255, 200/255, 1),
            scleraLo:  Qt.vector4d(48/255,  146/255, 114/255, 1),
            scleraRim: Qt.vector4d(16/255,  72/255,  58/255,  1),
            irisInner: Qt.vector4d(204/255, 255/255, 174/255, 1),
            irisMid:   Qt.vector4d(54/255,  248/255, 158/255, 1),
            irisOuter: Qt.vector4d(22/255,  156/255, 114/255, 1),
            limbal:    Qt.vector4d(12/255,  68/255,  52/255,  1),
            specTint:  Qt.vector4d(244/255, 255/255, 234/255, 1),
            glowRgb:   Qt.vector4d(26/255,  204/255, 128/255, 1)
        },
        amber: {
            name: "Amber",
            swatch: "#ffbe48",
            scleraHi:  Qt.vector4d(254/255, 244/255, 208/255, 1),
            scleraMid: Qt.vector4d(234/255, 210/255, 166/255, 1),
            scleraLo:  Qt.vector4d(164/255, 96/255,  46/255,  1),
            scleraRim: Qt.vector4d(84/255,  38/255,  16/255,  1),
            irisInner: Qt.vector4d(255/255, 246/255, 168/255, 1),
            irisMid:   Qt.vector4d(255/255, 178/255, 52/255,  1),
            irisOuter: Qt.vector4d(198/255, 84/255,  24/255,  1),
            limbal:    Qt.vector4d(92/255,  32/255,  10/255,  1),
            specTint:  Qt.vector4d(255/255, 250/255, 224/255, 1),
            glowRgb:   Qt.vector4d(235/255, 138/255, 28/255,  1)
        },
        violet: {
            name: "Violet",
            swatch: "#b884ff",
            scleraHi:  Qt.vector4d(246/255, 238/255, 254/255, 1),
            scleraMid: Qt.vector4d(208/255, 196/255, 240/255, 1),
            scleraLo:  Qt.vector4d(104/255, 72/255,  196/255, 1),
            scleraRim: Qt.vector4d(46/255,  24/255,  118/255, 1),
            irisInner: Qt.vector4d(228/255, 206/255, 255/255, 1),
            irisMid:   Qt.vector4d(178/255, 118/255, 255/255, 1),
            irisOuter: Qt.vector4d(98/255,  52/255,  228/255, 1),
            limbal:    Qt.vector4d(44/255,  20/255,  126/255, 1),
            specTint:  Qt.vector4d(250/255, 244/255, 255/255, 1),
            glowRgb:   Qt.vector4d(148/255, 76/255,  245/255, 1)
        }
    })

    readonly property var scorpionDefaults: ({
        preset: "blue",
        colorCycle: false,
        codeBg: true,
        codeScroll: true,
        codeSpotlight: true,
        scale: 1.0,
        cellSize: 7,
        crawlSpeed: 1.0,
        codeBright: 0.75,
        glow: 0.90
    })

    readonly property var scorpionPresetOrder: ["blue", "violet", "cyan", "green", "crimson", "gold"]
    readonly property var scorpionPresets: ({
        blue:    { name: "Blue",    hue: 234, sat: 96, swatch: "#5274ff" },
        violet:  { name: "Violet",  hue: 266, sat: 95, swatch: "#9f5cff" },
        cyan:    { name: "Cyan",    hue: 192, sat: 96, swatch: "#3be3ff" },
        green:   { name: "Toxic",   hue: 142, sat: 94, swatch: "#42ff8c" },
        crimson: { name: "Crimson", hue: 348, sat: 96, swatch: "#ff3b5c" },
        gold:    { name: "Solar",   hue: 56,  sat: 96, swatch: "#ffe642" }
    })

    readonly property var spiderDefaults: ({
        preset: "crimson",
        colorCycle: false,
        codeBg: true,
        codeScroll: true,
        codeSpotlight: true,
        spiderCount: 1,
        scale: 1.0,
        webSpokes: 16,
        webOpacity: 0.42,
        cellSize: 7,
        crawlSpeed: 1.0,
        codeBright: 0.72,
        glow: 0.55
    })

    readonly property var spiderPresetOrder: ["crimson", "blue", "violet", "cyan", "green", "gold"]
    readonly property var spiderPresets: ({
        crimson: { name: "Widow",  hue: 350, sat: 100, swatch: "#e6002b" },
        blue:    { name: "Cobalt", hue: 228, sat: 100, swatch: "#1d4bff" },
        violet:  { name: "Violet", hue: 274, sat: 96,  swatch: "#8424ff" },
        cyan:    { name: "Teal",   hue: 190, sat: 100, swatch: "#00b8e6" },
        green:   { name: "Venom",  hue: 138, sat: 96,  swatch: "#00d957" },
        gold:    { name: "Amber",  hue: 36,  sat: 100, swatch: "#ff9500" }
    })

    readonly property var blackHoleDefaults: ({
        preset: "white",
        scale: 1.0,
        cellSize: 9,
        dentDepth: 1.0,
        spinSpeed: 1.0,
        gridVis: 0.62,
        glow: 0.82,
        mouseDent: true,
        lensing: true,
        stars: true
    })

    readonly property var blackHolePresetOrder: ["white", "gargantua", "ice", "quasar", "crimson"]
    readonly property var blackHolePresets: ({
        white: {
            name: "White",
            swatch: "#f0f5ff",
            coreHi:  Qt.vector4d(1.00, 1.00, 1.00, 1),
            diskMid: Qt.vector4d(0.86, 0.92, 1.00, 1),
            diskOut: Qt.vector4d(0.44, 0.54, 0.72, 1),
            gridCol: Qt.vector4d(0.86, 0.92, 1.00, 1),
            starCol: Qt.vector4d(0.88, 0.93, 1.00, 1),
            glowCol: Qt.vector4d(0.72, 0.82, 0.99, 1)
        },
        gargantua: {
            name: "Gargantua",
            swatch: "#ffc46b",
            coreHi:  Qt.vector4d(1.00, 0.98, 0.92, 1),
            diskMid: Qt.vector4d(1.00, 0.74, 0.36, 1),
            diskOut: Qt.vector4d(0.74, 0.32, 0.10, 1),
            gridCol: Qt.vector4d(1.00, 0.84, 0.58, 1),
            starCol: Qt.vector4d(1.00, 0.93, 0.80, 1),
            glowCol: Qt.vector4d(0.96, 0.56, 0.22, 1)
        },
        ice: {
            name: "Ice Void",
            swatch: "#6ce8ff",
            coreHi:  Qt.vector4d(0.96, 1.00, 1.00, 1),
            diskMid: Qt.vector4d(0.44, 0.88, 1.00, 1),
            diskOut: Qt.vector4d(0.14, 0.40, 0.84, 1),
            gridCol: Qt.vector4d(0.56, 0.92, 1.00, 1),
            starCol: Qt.vector4d(0.78, 0.95, 1.00, 1),
            glowCol: Qt.vector4d(0.24, 0.66, 1.00, 1)
        },
        quasar: {
            name: "Quasar",
            swatch: "#c486ff",
            coreHi:  Qt.vector4d(1.00, 0.95, 1.00, 1),
            diskMid: Qt.vector4d(0.80, 0.54, 1.00, 1),
            diskOut: Qt.vector4d(0.40, 0.16, 0.76, 1),
            gridCol: Qt.vector4d(0.84, 0.68, 1.00, 1),
            starCol: Qt.vector4d(0.92, 0.84, 1.00, 1),
            glowCol: Qt.vector4d(0.58, 0.32, 0.98, 1)
        },
        crimson: {
            name: "Crimson",
            swatch: "#ff5f6e",
            coreHi:  Qt.vector4d(1.00, 0.96, 0.93, 1),
            diskMid: Qt.vector4d(1.00, 0.40, 0.44, 1),
            diskOut: Qt.vector4d(0.60, 0.12, 0.20, 1),
            gridCol: Qt.vector4d(1.00, 0.54, 0.60, 1),
            starCol: Qt.vector4d(1.00, 0.86, 0.86, 1),
            glowCol: Qt.vector4d(0.88, 0.22, 0.30, 1)
        }
    })

    readonly property var koiPondDefaults: ({
        preset: "jade",
        fishCount: 6,
        cellSize: 7,
        swimSpeed: 1.0,
        rippleStrength: 1.0,
        clarity: 1.0,
        glow: 1.08,
        rain: false,
        dragonfly: false,
        lilies: true,
        petals: true
    })

    readonly property var koiPondPresetOrder: ["jade", "midnight", "sakura", "autumn", "cyber"]
    readonly property var koiPondPresets: ({
        jade: {
            name: "Jade Pond", swatch: "#3ec995",
            deepCol:    Qt.vector4d(0.012, 0.048, 0.058, 1),
            shallowCol: Qt.vector4d(0.055, 0.175, 0.180, 1),
            pebbleCol:  Qt.vector4d(0.105, 0.250, 0.255, 1),
            stoneCol:   Qt.vector4d(0.240, 0.270, 0.260, 1),
            lilyDark:   Qt.vector4d(0.060, 0.285, 0.110, 1),
            lilyBright: Qt.vector4d(0.270, 0.660, 0.215, 1),
            lotusCol:   Qt.vector4d(0.985, 0.440, 0.665, 1),
            rippleCol:  Qt.vector4d(0.780, 0.960, 0.975, 1)
        },
        midnight: {
            name: "Midnight Ink", swatch: "#5e82d8",
            deepCol:    Qt.vector4d(0.010, 0.020, 0.048, 1),
            shallowCol: Qt.vector4d(0.050, 0.095, 0.185, 1),
            pebbleCol:  Qt.vector4d(0.100, 0.155, 0.255, 1),
            stoneCol:   Qt.vector4d(0.210, 0.235, 0.295, 1),
            lilyDark:   Qt.vector4d(0.045, 0.155, 0.175, 1),
            lilyBright: Qt.vector4d(0.165, 0.365, 0.375, 1),
            lotusCol:   Qt.vector4d(0.940, 0.770, 0.985, 1),
            rippleCol:  Qt.vector4d(0.800, 0.910, 1.000, 1)
        },
        sakura: {
            name: "Sakura Spring", swatch: "#f48cb4",
            deepCol:    Qt.vector4d(0.018, 0.068, 0.085, 1),
            shallowCol: Qt.vector4d(0.080, 0.245, 0.250, 1),
            pebbleCol:  Qt.vector4d(0.145, 0.295, 0.305, 1),
            stoneCol:   Qt.vector4d(0.280, 0.290, 0.295, 1),
            lilyDark:   Qt.vector4d(0.075, 0.320, 0.150, 1),
            lilyBright: Qt.vector4d(0.310, 0.690, 0.285, 1),
            lotusCol:   Qt.vector4d(1.000, 0.540, 0.750, 1),
            rippleCol:  Qt.vector4d(0.880, 0.975, 0.990, 1)
        },
        autumn: {
            name: "Autumn Maple", swatch: "#e07a3f",
            deepCol:    Qt.vector4d(0.022, 0.044, 0.042, 1),
            shallowCol: Qt.vector4d(0.115, 0.155, 0.115, 1),
            pebbleCol:  Qt.vector4d(0.205, 0.200, 0.145, 1),
            stoneCol:   Qt.vector4d(0.295, 0.255, 0.215, 1),
            lilyDark:   Qt.vector4d(0.145, 0.220, 0.085, 1),
            lilyBright: Qt.vector4d(0.405, 0.390, 0.145, 1),
            lotusCol:   Qt.vector4d(0.990, 0.560, 0.430, 1),
            rippleCol:  Qt.vector4d(0.960, 0.925, 0.820, 1)
        },
        cyber: {
            name: "Neon Koi", swatch: "#2ce6f5",
            deepCol:    Qt.vector4d(0.008, 0.026, 0.052, 1),
            shallowCol: Qt.vector4d(0.032, 0.130, 0.195, 1),
            pebbleCol:  Qt.vector4d(0.065, 0.215, 0.285, 1),
            stoneCol:   Qt.vector4d(0.155, 0.220, 0.275, 1),
            lilyDark:   Qt.vector4d(0.025, 0.200, 0.210, 1),
            lilyBright: Qt.vector4d(0.105, 0.540, 0.460, 1),
            lotusCol:   Qt.vector4d(1.000, 0.340, 0.780, 1),
            rippleCol:  Qt.vector4d(0.520, 0.985, 1.000, 1)
        }
    })

    readonly property var waterfallDefaults: ({
        preset: "sakura",
        timeMode: "day",
        nightBlend: 0.0,
        seasonMode: "spring",
        cellSize: 4,
        flowSpeed: 1.0,
        mist: 1.0,
        contrast: 1.05,
        showDucks: true,
        duckSound: true,
        weather: true,
        nightFx: true
    })

    readonly property var waterfallPresetOrder: ["sakura", "emerald", "ginkgo", "maple", "wisteria", "frost"]
    readonly property var waterfallPresets: ({
        sakura: {
            name: "Sakura", swatch: "#f69cc5",
            low:   Qt.vector4d(0.52, 0.21, 0.40, 1),
            mid:   Qt.vector4d(0.95, 0.56, 0.75, 1),
            hi:    Qt.vector4d(1.00, 0.94, 0.98, 1),
            petal: Qt.vector4d(1.00, 0.82, 0.91, 1)
        },
        emerald: {
            name: "Green", swatch: "#5ec444",
            low:   Qt.vector4d(0.10, 0.28, 0.16, 1),
            mid:   Qt.vector4d(0.29, 0.64, 0.24, 1),
            hi:    Qt.vector4d(0.78, 0.94, 0.44, 1),
            petal: Qt.vector4d(0.64, 0.92, 0.42, 1)
        },
        ginkgo: {
            name: "Yellow", swatch: "#f5c332",
            low:   Qt.vector4d(0.52, 0.26, 0.08, 1),
            mid:   Qt.vector4d(0.94, 0.68, 0.14, 1),
            hi:    Qt.vector4d(1.00, 0.96, 0.62, 1),
            petal: Qt.vector4d(1.00, 0.86, 0.30, 1)
        },
        maple: {
            name: "Maple", swatch: "#e64b35",
            low:   Qt.vector4d(0.36, 0.09, 0.15, 1),
            mid:   Qt.vector4d(0.84, 0.23, 0.18, 1),
            hi:    Qt.vector4d(1.00, 0.68, 0.36, 1),
            petal: Qt.vector4d(0.98, 0.42, 0.26, 1)
        },
        wisteria: {
            name: "Violet", swatch: "#b482f4",
            low:   Qt.vector4d(0.26, 0.15, 0.46, 1),
            mid:   Qt.vector4d(0.64, 0.44, 0.90, 1),
            hi:    Qt.vector4d(0.95, 0.90, 1.00, 1),
            petal: Qt.vector4d(0.85, 0.72, 1.00, 1)
        },
        frost: {
            name: "White", swatch: "#e2efff",
            low:   Qt.vector4d(0.42, 0.50, 0.68, 1),
            mid:   Qt.vector4d(0.80, 0.88, 0.97, 1),
            hi:    Qt.vector4d(1.00, 1.00, 1.00, 1),
            petal: Qt.vector4d(0.96, 0.98, 1.00, 1)
        }
    })

    // Built-in fallback entries so the UI renders immediately without waiting for scan I/O
    function defaultBuiltInItems() {
        const wfFp = builtInDir + "/ASCII-Waterfall.Anserin";
        const wfPp = builtInDir + "/ascii-waterfall-preview.png";
        const koiFp = builtInDir + "/ASCII-KoiPond.Anserin";
        const koiPp = builtInDir + "/ascii-koipond-preview.png";
        const bhFp = builtInDir + "/ASCII-BlackHole.Anserin";
        const bhPp = builtInDir + "/ascii-blackhole-preview.png";
        const eyeFp = builtInDir + "/ASCII-Eye.Anserin";
        const eyePp = builtInDir + "/ascii-eye-preview.png";
        const scorpFp = builtInDir + "/ASCII-Scorpion.Anserin";
        const scorpPp = builtInDir + "/ascii-scorpion-preview.png";
        const spidFp = builtInDir + "/ASCII-Spider.Anserin";
        const spidPp = builtInDir + "/ascii-spider-preview.png";
        return [{
            id: "ascii-spider",
            name: "ASCII Spider",
            engine: "ascii-spider",
            fileName: "ASCII-Spider.Anserin",
            filePath: spidFp,
            previewPath: spidPp,
            previewUrl: "file://" + spidPp,
            accent: "#e6002b",
            defaults: spiderDefaults,
            builtIn: true
        }, {
            id: "ascii-waterfall",
            name: "ASCII Waterfall",
            engine: "ascii-waterfall",
            fileName: "ASCII-Waterfall.Anserin",
            filePath: wfFp,
            previewPath: wfPp,
            previewUrl: "file://" + wfPp,
            accent: "#f49ac1",
            defaults: waterfallDefaults,
            builtIn: true
        }, {
            id: "ascii-koipond",
            name: "ASCII Koi Pond",
            engine: "ascii-koipond",
            fileName: "ASCII-KoiPond.Anserin",
            filePath: koiFp,
            previewPath: koiPp,
            previewUrl: "file://" + koiPp,
            accent: "#6ce5b8",
            defaults: koiPondDefaults,
            builtIn: true
        }, {
            id: "ascii-blackhole",
            name: "ASCII Black Hole",
            engine: "ascii-blackhole",
            fileName: "ASCII-BlackHole.Anserin",
            filePath: bhFp,
            previewPath: bhPp,
            previewUrl: "file://" + bhPp,
            accent: "#f0f5ff",
            defaults: blackHoleDefaults,
            builtIn: true
        }, {
            id: "ascii-eye",
            name: "ASCII Eye",
            engine: "ascii-eye",
            fileName: "ASCII-Eye.Anserin",
            filePath: eyeFp,
            previewPath: eyePp,
            previewUrl: "file://" + eyePp,
            accent: "#5ef5e8",
            defaults: eyeDefaults,
            builtIn: true
        }, {
            id: "ascii-scorpion",
            name: "ASCII Scorpion",
            engine: "ascii-scorpion",
            fileName: "ASCII-Scorpion.Anserin",
            filePath: scorpFp,
            previewPath: scorpPp,
            previewUrl: "file://" + scorpPp,
            accent: "#5274ff",
            defaults: scorpionDefaults,
            builtIn: true
        }];
    }

    property var items: defaultBuiltInItems()
    property int revision: 0

    // Gear settings overlay state
    property bool settingsOpen: false
    property string settingsTargetId: ""
    property string settingsTargetPath: ""
    property string settingsScreenName: ""

    // Incremented to trigger an immediate blink on active ASCII Eye wallpaper instances
    property int blinkNonce: 0
    function triggerBlink() { blinkNonce++; }

    // Emitted on left-click over empty desktop for interactive .Anserin wallpapers (e.g. Scorpion tail strike)
    signal desktopClicked(string screenName, real x, real y)
    function triggerDesktopClick(screenName, x, y) {
        desktopClicked(screenName || "", x, y);
    }

    // Emitted on left-press / left-release over empty desktop (e.g. ASCII Black Hole hold-to-charge burst)
    signal desktopPressed(string screenName, real x, real y)
    function triggerDesktopPress(screenName, x, y) {
        desktopPressed(screenName || "", x, y);
    }
    signal desktopReleased(string screenName, real x, real y, bool cancelled)
    function triggerDesktopRelease(screenName, x, y, cancelled) {
        desktopReleased(screenName || "", x, y, !!cancelled);
    }

    // Incremented to dissolve all active cracks on ASCII Scorpion wallpaper instances
    property int clearCracksNonce: 0
    function triggerClearCracks() { clearCracksNonce++; }

    // Incremented to dissolve all active cocoons on ASCII Spider wallpaper instances
    property int clearCocoonsNonce: 0
    function triggerClearCocoons() { clearCocoonsNonce++; }

    function isAnserinPath(path) {
        if (!path) return false;
        return String(path).replace(/^file:\/\//, "").trim().toLowerCase().endsWith(".anserin");
    }

    function findByPath(path) {
        if (!path) return null;
        const clean = String(path).replace(/^file:\/\//, "").trim();
        const base = clean.split("/").pop().toLowerCase();
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            if (it.filePath === clean || it.fileName.toLowerCase() === base || it.id.toLowerCase() === base.replace(/\.anserin$/, "")) {
                return it;
            }
        }
        return null;
    }

    function findById(id) {
        if (!id) return null;
        const k = String(id).toLowerCase();
        for (let i = 0; i < items.length; i++) {
            if (items[i].id.toLowerCase() === k) return items[i];
        }
        return null;
    }

    function resolveItem(pathOrId) {
        return findByPath(pathOrId) || findById(pathOrId) || (items.length > 0 ? items[0] : null);
    }

    function previewPathFor(path) {
        const it = findByPath(path);
        return it && it.previewPath ? String(it.previewPath) : (builtInDir + "/ascii-eye-preview.png");
    }

    function engineFor(path) {
        const it = findByPath(path);
        return it && it.engine ? String(it.engine) : "ascii-eye";
    }

    function idFor(path) {
        const it = findByPath(path);
        return it && it.id ? String(it.id) : "ascii-eye";
    }

    function _defaultsForItem(it) {
        const eng = it && it.engine ? String(it.engine) : "ascii-eye";
        const engineDefs = eng === "ascii-scorpion" ? scorpionDefaults
            : (eng === "ascii-spider" ? spiderDefaults
            : (eng === "ascii-blackhole" ? blackHoleDefaults
            : (eng === "ascii-koipond" ? koiPondDefaults
            : (eng === "ascii-waterfall" ? waterfallDefaults : eyeDefaults))));
        return Object.assign({}, engineDefs, it && it.defaults ? it.defaults : {});
    }

    function settingsFor(idOrPath) {
        const _r = Config.rawSettings;
        const _rev = root.revision;
        const it = resolveItem(idOrPath);
        const id = it ? it.id : "ascii-eye";
        const base = _defaultsForItem(it);
        const saved = Config.getSetting("wallpaper.anserin." + id, null);
        if (saved && typeof saved === "object") return Object.assign(base, saved);
        return base;
    }

    function setParam(idOrPath, key, value) {
        const it = resolveItem(idOrPath);
        const id = it ? it.id : "ascii-eye";
        Config.setSetting("wallpaper.anserin." + id + "." + key, value);
        root.revision++;
    }

    function reset(idOrPath) {
        const it = resolveItem(idOrPath);
        const id = it ? it.id : "ascii-eye";
        const defs = _defaultsForItem(it);
        Config.setSetting("wallpaper.anserin." + id, defs);
        root.revision++;
    }

    function openSettings(pathOrId, screenName) {
        const it = resolveItem(pathOrId);
        if (!it) return;
        settingsTargetId = it.id;
        settingsTargetPath = it.filePath;
        settingsScreenName = screenName || "";
        settingsOpen = true;
    }

    function closeSettings() {
        settingsOpen = false;
    }

    function refresh() {
        if (scanner.running) scanner.running = false;
        scanner.running = true;
    }

    onUserWallpaperDirChanged: refresh()
    Component.onCompleted: refresh()

    // Scans built-in + user *.Anserin JSON manifests
    Process {
        id: scanner
        running: false
        command: [
            "python3", "-c",
            "import json, os, sys\n" +
            "dirs = [(sys.argv[1], True), (sys.argv[2], False), (os.path.join(sys.argv[2], 'Anserin'), False), (os.path.join(sys.argv[2], 'anserin'), False)]\n" +
            "out = []\n" +
            "seen_paths = set()\n" +
            "seen_ids = set()\n" +
            "fallback_prev = os.path.join(sys.argv[1], 'ascii-eye-preview.png')\n" +
            "for d, builtin in dirs:\n" +
            "    if not d or not os.path.isdir(d): continue\n" +
            "    try:\n" +
            "        entries = sorted(os.scandir(d), key=lambda e: e.name.lower())\n" +
            "    except OSError:\n" +
            "        continue\n" +
            "    for e in entries:\n" +
            "        if not e.name.lower().endswith('.anserin'): continue\n" +
            "        fp = os.path.abspath(e.path)\n" +
            "        if fp in seen_paths: continue\n" +
            "        manifest = fp if e.is_file() else os.path.join(fp, 'manifest.json')\n" +
            "        if not os.path.isfile(manifest): continue\n" +
            "        try:\n" +
            "            data = json.load(open(manifest, 'r', encoding='utf-8'))\n" +
            "        except Exception:\n" +
            "            continue\n" +
            "        if not isinstance(data, dict): continue\n" +
            "        wid = str(data.get('id') or os.path.splitext(e.name)[0]).strip()\n" +
            "        if not wid or wid.lower() in seen_ids: continue\n" +
            "        prev = str(data.get('preview') or '').strip()\n" +
            "        base_dir = os.path.dirname(manifest)\n" +
            "        if prev and not os.path.isabs(prev):\n" +
            "            prev = os.path.abspath(os.path.join(base_dir, prev))\n" +
            "        if not prev or not os.path.isfile(prev):\n" +
            "            prev = fallback_prev if os.path.isfile(fallback_prev) else ''\n" +
            "        seen_paths.add(fp)\n" +
            "        seen_ids.add(wid.lower())\n" +
            "        out.append({\n" +
            "            'id': wid,\n" +
            "            'name': str(data.get('name') or wid),\n" +
            "            'engine': str(data.get('engine') or 'ascii-eye'),\n" +
            "            'fileName': e.name,\n" +
            "            'filePath': fp,\n" +
            "            'previewPath': prev,\n" +
            "            'previewUrl': ('file://' + prev) if prev else '',\n" +
            "            'accent': str(data.get('accent') or '#5ef5e8'),\n" +
            "            'defaults': data.get('defaults') if isinstance(data.get('defaults'), dict) else {},\n" +
            "            'builtIn': builtin\n" +
            "        })\n" +
            "print(json.dumps(out))\n",
            root.builtInDir,
            root.userWallpaperDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim();
                if (!raw) return;
                try {
                    const parsed = JSON.parse(raw);
                    if (Array.isArray(parsed) && parsed.length > 0) {
                        root.items = parsed;
                    }
                } catch (e) {}
            }
        }
    }
}
