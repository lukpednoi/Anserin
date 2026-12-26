import QtQuick
import QtQuick.Window
import Quickshell.Hyprland
import "../../"
import "../../ui"
import "."

// Floating settings overlay opened by the gear icon (󰒓) on any *.Anserin special wallpaper.
// Hosted lazily inside Main.qml ONLY while AnserinWallpapers.settingsOpen is true (0 extra PanelWindow/GL context).
// Option 1A: If customizing an .Anserin wallpaper that is NOT currently active on desktop, renders it live
// fullscreen behind the drawer so every preset/slider tweak is visible in real time (released 100% on close).
Item {
    id: win
    anchors.fill: parent

    readonly property var hostScreen: win.Window.window ? win.Window.window.screen : null
    readonly property real pixelScale: {
        const m = hostScreen ? Hyprland.monitorFor(hostScreen) : null;
        return m && m.scale > 0 ? m.scale : 1.0;
    }

    readonly property var itemMeta: AnserinWallpapers.resolveItem(AnserinWallpapers.settingsTargetPath || AnserinWallpapers.settingsTargetId)
    readonly property string targetId: itemMeta ? itemMeta.id : "ascii-eye"
    readonly property string targetEngine: itemMeta && itemMeta.engine ? String(itemMeta.engine) : "ascii-eye"
    readonly property bool isScorpion: targetEngine === "ascii-scorpion"
    readonly property bool isSpider: targetEngine === "ascii-spider"
    readonly property bool isBlackHole: targetEngine === "ascii-blackhole"
    readonly property bool isKoiPond: targetEngine === "ascii-koipond"
    readonly property bool isWaterfall: targetEngine === "ascii-waterfall"
    readonly property string targetPath: itemMeta ? itemMeta.filePath : ""
    readonly property var cfg: AnserinWallpapers.settingsFor(targetId)
    readonly property var activePresetOrder: isScorpion ? AnserinWallpapers.scorpionPresetOrder
        : (isSpider ? AnserinWallpapers.spiderPresetOrder
        : (isBlackHole ? AnserinWallpapers.blackHolePresetOrder
        : (isKoiPond ? AnserinWallpapers.koiPondPresetOrder
        : (isWaterfall ? AnserinWallpapers.waterfallPresetOrder : AnserinWallpapers.presetOrder))))
    readonly property var activePresets: isScorpion ? AnserinWallpapers.scorpionPresets
        : (isSpider ? AnserinWallpapers.spiderPresets
        : (isBlackHole ? AnserinWallpapers.blackHolePresets
        : (isKoiPond ? AnserinWallpapers.koiPondPresets
        : (isWaterfall ? AnserinWallpapers.waterfallPresets : AnserinWallpapers.eyePresets))))
    readonly property bool isCurrentWallpaper: {
        const paths = Wallpaper.screenWallpaperPaths || {};
        for (const k in paths) {
            if (paths[k] && paths[k] === targetPath) return true;
        }
        return false;
    }
    readonly property bool isLight: (0.2126 * ThemeBackend.base.r + 0.7152 * ThemeBackend.base.g + 0.0722 * ThemeBackend.base.b) > 0.5
    readonly property color accentCol: {
        const p = activePresets[cfg.preset];
        return p ? p.swatch : ThemeBackend.mauve;
    }

    function s(v) { return Scaler.s(v); }
    function closeMe() { AnserinWallpapers.closeSettings(); }

    // Live fullscreen ASCII preview behind the settings card when customizing a non-active .Anserin wallpaper (1A)
    Rectangle {
        anchors.fill: parent
        z: -2
        color: "#06080f"
        visible: !win.isCurrentWallpaper && win.targetPath !== ""
        opacity: visible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        AnserinLivePreview {
            anchors.fill: parent
            active: !win.isCurrentWallpaper && win.targetPath !== ""
            targetPath: win.targetPath
            pixelScale: win.pixelScale
            hostScreen: win.hostScreen
        }
    }

    // Dismiss on Escape or clicking outside the card
    Item {
        id: rootFocus
        anchors.fill: parent
        focus: true
        Component.onCompleted: forceActiveFocus()
        Keys.onEscapePressed: win.closeMe()

        MouseArea {
            anchors.fill: parent
            onClicked: win.closeMe()
        }

        // Right-anchored floating drawer card
        Rectangle {
            id: card
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: win.s(22)
            width: Math.min(win.s(332), parent.width - win.s(44))
            height: Math.min(contentCol.implicitHeight + win.s(36), parent.height - win.s(64))
            radius: Math.max(win.s(16), ThemeBackend.clampedBorderRadius)
            color: cardGlass.active ? "transparent" : Qt.rgba(ThemeBackend.base.r, ThemeBackend.base.g, ThemeBackend.base.b, 0.94)
            border.width: 1
            border.color: Qt.alpha(win.accentCol, 0.35)
            clip: true

            WallpaperBlur {
                id: cardGlass
                anchors.fill: parent
                radius: parent.radius
                z: -1
            }

            // Swallow clicks inside the card so they don't close the overlay
            MouseArea { anchors.fill: parent; z: -1 }

            Flickable {
                id: scroll
                anchors.fill: parent
                anchors.margins: win.s(18)
                contentWidth: width
                contentHeight: contentCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: contentCol
                    width: scroll.width
                    spacing: win.s(14)

                    // ---------- Header ----------
                    Item {
                        width: parent.width
                        height: win.s(38)

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: win.s(10)

                            Rectangle {
                                width: win.s(32); height: width; radius: win.s(10)
                                color: Qt.alpha(win.accentCol, 0.16)
                                border.width: 1
                                border.color: Qt.alpha(win.accentCol, 0.45)
                                Text {
                                    anchors.centerIn: parent
                                    text: "󰫢"
                                    font.family: ThemeBackend.iconFont
                                    font.pixelSize: Math.round(win.s(16))
                                    color: win.accentCol
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: win.s(1)
                                Text {
                                    text: win.itemMeta ? win.itemMeta.name : "ASCII Eye"
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: Math.round(win.s(14))
                                    font.weight: Font.DemiBold
                                    color: ThemeBackend.text
                                }
                                Text {
                                    text: win.itemMeta ? win.itemMeta.fileName : "ASCII-Eye.Anserin"
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: Math.round(win.s(10))
                                    color: ThemeBackend.subtext0
                                }
                            }
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: win.s(28); height: width; radius: width / 2
                            color: closeMa.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0
                            Text {
                                anchors.centerIn: parent
                                text: "󰅖"
                                font.family: ThemeBackend.iconFont
                                font.pixelSize: Math.round(win.s(14))
                                color: closeMa.containsMouse ? ThemeBackend.text : ThemeBackend.subtext0
                            }
                            MouseArea {
                                id: closeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Sounds.playSfx("reusables/clickbutton/click.wav");
                                    win.closeMe();
                                }
                            }
                        }
                    }

                    // ---------- Active / Apply bar ----------
                    Rectangle {
                        width: parent.width
                        height: win.s(36)
                        radius: win.s(10)
                        color: win.isCurrentWallpaper ? Qt.alpha(win.accentCol, 0.14) : (applyMa.containsMouse ? ThemeBackend.mauve : ThemeBackend.surface0)
                        border.width: 1
                        border.color: win.isCurrentWallpaper ? Qt.alpha(win.accentCol, 0.45) : ThemeBackend.surface1
                        Behavior on color { ColorAnimation { duration: 150 } }

                        Row {
                            anchors.centerIn: parent
                            spacing: win.s(7)
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: win.s(7); height: width; radius: width / 2
                                color: win.isCurrentWallpaper ? win.accentCol : ThemeBackend.subtext0
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: win.isCurrentWallpaper ? "Active on desktop" : "Apply as wallpaper"
                                font.family: ThemeBackend.fontFamily
                                font.pixelSize: Math.round(win.s(12))
                                font.weight: Font.Medium
                                color: !win.isCurrentWallpaper && applyMa.containsMouse ? ThemeBackend.crust : ThemeBackend.text
                            }
                        }

                        MouseArea {
                            id: applyMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !win.isCurrentWallpaper && win.targetPath !== ""
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                Sounds.playSfx("reusables/clickbutton/click.wav");
                                ThemeReveal.markHere();
                                Wallpaper.setWallpaper("all", win.targetPath, "");
                            }
                        }
                    }

                    // ---------- Waterfall Time & Season Modes ----------
                    Column {
                        visible: win.isWaterfall
                        width: parent.width
                        spacing: win.s(8)

                        Text {
                            text: "TIME & SEASON"
                            font.family: ThemeBackend.fontFamily
                            font.pixelSize: Math.round(win.s(10))
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                            color: ThemeBackend.subtext0
                        }

                        Row {
                            width: parent.width
                            spacing: win.s(6)
                            Repeater {
                                model: [
                                    { id: "day",   label: "Day",   swatch: "#ffd36e" },
                                    { id: "night", label: "Night", swatch: "#7ea0ff" },
                                    { id: "auto",  label: "Auto",  swatch: "#b89cf8" }
                                ]
                                Rectangle {
                                    id: tBtn
                                    required property var modelData
                                    readonly property bool on: String(win.cfg.timeMode || "day") === modelData.id
                                    width: (parent.width - win.s(12)) / 3
                                    height: win.s(30)
                                    radius: win.s(9)
                                    color: tBtn.on ? Qt.alpha(win.accentCol, 0.18) : (tBtnMa.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0)
                                    border.width: 1
                                    border.color: tBtn.on ? win.accentCol : ThemeBackend.surface1
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: win.s(5)
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: win.s(7); height: width; radius: width / 2
                                            color: tBtn.modelData.swatch
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: tBtn.modelData.label
                                            font.family: ThemeBackend.fontFamily
                                            font.pixelSize: Math.round(win.s(11))
                                            font.weight: tBtn.on ? Font.DemiBold : Font.Normal
                                            color: ThemeBackend.text
                                        }
                                    }

                                    MouseArea {
                                        id: tBtnMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Sounds.playSfx("reusables/clickbutton/click.wav");
                                            AnserinWallpapers.setParam(win.targetId, "timeMode", tBtn.modelData.id);
                                            if (tBtn.modelData.id === "day") AnserinWallpapers.setParam(win.targetId, "nightBlend", 0.0);
                                            else if (tBtn.modelData.id === "night") AnserinWallpapers.setParam(win.targetId, "nightBlend", 1.0);
                                        }
                                    }
                                }
                            }
                        }

                        Row {
                            width: parent.width
                            spacing: win.s(6)
                            Repeater {
                                model: [
                                    { id: "spring", label: "Spring", swatch: "#f69cc5" },
                                    { id: "winter", label: "Winter", swatch: "#cfe3ff" },
                                    { id: "auto",   label: "Auto",   swatch: "#a8d2f8" }
                                ]
                                Rectangle {
                                    id: sBtn
                                    required property var modelData
                                    readonly property bool on: String(win.cfg.seasonMode || "spring") === modelData.id
                                    width: (parent.width - win.s(12)) / 3
                                    height: win.s(30)
                                    radius: win.s(9)
                                    color: sBtn.on ? Qt.alpha(win.accentCol, 0.18) : (sBtnMa.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0)
                                    border.width: 1
                                    border.color: sBtn.on ? win.accentCol : ThemeBackend.surface1
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: win.s(5)
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: win.s(7); height: width; radius: width / 2
                                            color: sBtn.modelData.swatch
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: sBtn.modelData.label
                                            font.family: ThemeBackend.fontFamily
                                            font.pixelSize: Math.round(win.s(11))
                                            font.weight: sBtn.on ? Font.DemiBold : Font.Normal
                                            color: ThemeBackend.text
                                        }
                                    }

                                    MouseArea {
                                        id: sBtnMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Sounds.playSfx("reusables/clickbutton/click.wav");
                                            AnserinWallpapers.setParam(win.targetId, "seasonMode", sBtn.modelData.id);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---------- Color Presets ----------
                    Column {
                        width: parent.width
                        spacing: win.s(7)

                        Text {
                            text: win.isWaterfall ? "TREE FOLIAGE COLOR" : "COLOR PRESET"
                            font.family: ThemeBackend.fontFamily
                            font.pixelSize: Math.round(win.s(10))
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                            color: ThemeBackend.subtext0
                        }

                        Grid {
                            width: parent.width
                            columns: 2
                            rowSpacing: win.s(6)
                            columnSpacing: win.s(6)

                            Repeater {
                                model: win.activePresetOrder
                                Rectangle {
                                    id: chip
                                    required property string modelData
                                    readonly property var meta: win.activePresets[modelData]
                                    readonly property bool on: ((!win.isScorpion && !win.isSpider) || !win.cfg.colorCycle) && win.cfg.preset === modelData
                                    width: (parent.width - win.s(6)) / 2
                                    height: win.s(32)
                                    radius: win.s(9)
                                    color: chip.on ? Qt.alpha(chip.meta.swatch, 0.18) : (chipMa.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0)
                                    border.width: 1
                                    border.color: chip.on ? chip.meta.swatch : ThemeBackend.surface1
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    Row {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.leftMargin: win.s(10)
                                        spacing: win.s(8)
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: win.s(9); height: width; radius: width / 2
                                            color: chip.meta.swatch
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: chip.meta.name
                                            font.family: ThemeBackend.fontFamily
                                            font.pixelSize: Math.round(win.s(12))
                                            font.weight: chip.on ? Font.DemiBold : Font.Normal
                                            color: ThemeBackend.text
                                        }
                                    }

                                    MouseArea {
                                        id: chipMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Sounds.playSfx("reusables/clickbutton/click.wav");
                                            if ((win.isScorpion || win.isSpider) && win.cfg.colorCycle) {
                                                AnserinWallpapers.setParam(win.targetId, "colorCycle", false);
                                            }
                                            AnserinWallpapers.setParam(win.targetId, "preset", chip.modelData);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---------- Geometry & ASCII Sliders ----------
                    Column {
                        width: parent.width
                        spacing: win.s(10)

                        Text {
                            text: win.isScorpion ? "SCORPION & ASCII"
                                : (win.isSpider ? "SPIDER & STATIC WEB"
                                : (win.isBlackHole ? "BLACK HOLE & SPACE"
                                : (win.isKoiPond ? "POND & MOTION"
                                : (win.isWaterfall ? "WATERFALL & ASCII" : "GEOMETRY & ASCII"))))
                            font.family: ThemeBackend.fontFamily
                            font.pixelSize: Math.round(win.s(10))
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                            color: ThemeBackend.subtext0
                        }

                        Repeater {
                            model: win.isScorpion ? [
                                { key: "scale",      label: "Scorpion Scale",  min: 0.65, max: 1.65, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "cellSize",   label: "ASCII Cell Size", min: 6,    max: 12,   step: 1,    suffix: " px", digits: 0 },
                                { key: "crawlSpeed", label: "Crawl Speed",     min: 0.40, max: 1.80, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "codeBright", label: "Code Brightness", min: 0.15, max: 1.30, step: 0.05, suffix: "",    digits: 2 },
                                { key: "glow",       label: "Neon Glow",       min: 0.00, max: 1.20, step: 0.05, suffix: "",    digits: 2 }
                            ] : (win.isSpider ? [
                                { key: "spiderCount", label: "Spider Count",    min: 1,    max: 3,    step: 1,    suffix: "",    digits: 0 },
                                { key: "scale",       label: "Spider Scale",    min: 0.65, max: 1.55, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "webSpokes",   label: "Web Spokes",      min: 12,   max: 20,   step: 2,    suffix: "",    digits: 0 },
                                { key: "webOpacity",  label: "Web Opacity",     min: 0.15, max: 0.90, step: 0.03, suffix: "",    digits: 2 },
                                { key: "cellSize",    label: "ASCII Cell Size", min: 6,    max: 12,   step: 1,    suffix: " px", digits: 0 },
                                { key: "crawlSpeed",  label: "Crawl Speed",     min: 0.40, max: 1.80, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "codeBright",  label: "Code Brightness", min: 0.15, max: 1.30, step: 0.05, suffix: "",    digits: 2 },
                                { key: "glow",        label: "Spider Aura",     min: 0.00, max: 1.00, step: 0.05, suffix: "",    digits: 2 }
                            ] : (win.isBlackHole ? [
                                { key: "scale",     label: "Black Hole Scale", min: 0.60, max: 1.65, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "cellSize",  label: "ASCII Cell Size",  min: 6,    max: 16,   step: 1,    suffix: " px", digits: 0 },
                                { key: "dentDepth", label: "Mouse Dent Depth", min: 0.25, max: 1.80, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "spinSpeed", label: "Disk Spin Speed",  min: 0.20, max: 2.40, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "gridVis",   label: "Spacetime Grid",   min: 0.00, max: 1.00, step: 0.02, suffix: "",    digits: 2 },
                                { key: "glow",      label: "Ambient Glow",     min: 0.00, max: 1.00, step: 0.05, suffix: "",    digits: 2 }
                            ] : (win.isKoiPond ? [
                                { key: "fishCount",      label: "Koi Count",       min: 3,    max: 10,   step: 1,    suffix: "",    digits: 0 },
                                { key: "cellSize",       label: "ASCII Cell Size", min: 5,    max: 11,   step: 1,    suffix: " px", digits: 0 },
                                { key: "swimSpeed",      label: "Swim Speed",      min: 0.40, max: 2.00, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "rippleStrength", label: "Ripple Strength", min: 0.30, max: 1.80, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "clarity",        label: "Water Clarity",   min: 0.40, max: 1.45, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "glow",           label: "Luminance",       min: 0.65, max: 1.45, step: 0.05, suffix: "x",   digits: 2 }
                            ] : (win.isWaterfall ? [
                                { key: "nightBlend", label: "Day / Night Blend", min: 0.00, max: 1.00, step: 0.02, suffix: "",    digits: 2 },
                                { key: "cellSize",   label: "ASCII Cell Size",   min: 3,    max: 10,   step: 1,    suffix: " px", digits: 0 },
                                { key: "flowSpeed",  label: "Flow Speed",        min: 0.25, max: 2.00, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "mist",       label: "Mist Density",      min: 0.30, max: 1.60, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "contrast",   label: "ASCII Contrast",    min: 0.40, max: 1.60, step: 0.05, suffix: "x",   digits: 2 }
                            ] : [
                                { key: "scale",     label: "Eye Scale",        min: 0.55, max: 1.95, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "cellSize",  label: "ASCII Cell Size",  min: 8,    max: 20,   step: 1,    suffix: " px", digits: 0 },
                                { key: "pupilBase", label: "Pupil Size",       min: 0.14, max: 0.36, step: 0.01, suffix: "",    digits: 2 },
                                { key: "gazeSens",  label: "Gaze Sensitivity", min: 0.40, max: 1.60, step: 0.05, suffix: "x",   digits: 2 },
                                { key: "glow",      label: "Ambient Glow",     min: 0.00, max: 1.00, step: 0.05, suffix: "",    digits: 2 }
                            ]))))

                            Column {
                                id: slRow
                                required property var modelData
                                readonly property real val: Number(win.cfg[modelData.key])
                                readonly property real frac: Math.max(0, Math.min(1, (val - modelData.min) / Math.max(0.0001, modelData.max - modelData.min)))
                                width: parent.width
                                spacing: win.s(4)

                                function setFromX(px) {
                                    const t = Math.max(0, Math.min(1, px / Math.max(1, track.width)));
                                    const raw = modelData.min + t * (modelData.max - modelData.min);
                                    const snapped = Math.round(raw / modelData.step) * modelData.step;
                                    const clamped = Math.max(modelData.min, Math.min(modelData.max, Number(snapped.toFixed(4))));
                                    AnserinWallpapers.setParam(win.targetId, modelData.key, clamped);
                                    if (win.isWaterfall && modelData.key === "nightBlend") {
                                        const tm = clamped < 0.04 ? "day" : (clamped > 0.96 ? "night" : "custom");
                                        AnserinWallpapers.setParam(win.targetId, "timeMode", tm);
                                    }
                                }

                                Item {
                                    width: parent.width; height: win.s(16)
                                    Text {
                                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                                        text: slRow.modelData.label
                                        font.family: ThemeBackend.fontFamily
                                        font.pixelSize: Math.round(win.s(12))
                                        color: ThemeBackend.text
                                    }
                                    Text {
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        text: (slRow.modelData.digits === 0 ? Math.round(slRow.val) : slRow.val.toFixed(slRow.modelData.digits)) + slRow.modelData.suffix
                                        font.family: ThemeBackend.fontFamily
                                        font.pixelSize: Math.round(win.s(11))
                                        font.features: ({ "tnum": 1 })
                                        color: win.accentCol
                                    }
                                }

                                Item {
                                    id: track
                                    width: parent.width; height: win.s(18)

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width; height: win.s(4); radius: win.s(2)
                                        color: ThemeBackend.surface1
                                        Rectangle {
                                            width: parent.width * slRow.frac; height: parent.height; radius: parent.radius
                                            color: win.accentCol
                                        }
                                    }
                                    Rectangle {
                                        x: Math.max(0, Math.min(track.width - width, track.width * slRow.frac - width / 2))
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: win.s(13); height: width; radius: width / 2
                                        color: win.accentCol
                                        border.width: 2; border.color: ThemeBackend.base
                                        scale: slMa.pressed ? 1.18 : (slMa.containsMouse ? 1.08 : 1.0)
                                        Behavior on scale { NumberAnimation { duration: 120 } }
                                    }
                                    MouseArea {
                                        id: slMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: (m) => slRow.setFromX(m.x)
                                        onPositionChanged: (m) => { if (pressed) slRow.setFromX(m.x); }
                                    }
                                    WheelHandler {
                                        target: null
                                        onWheel: (e) => {
                                            if (!(e.modifiers & Qt.ShiftModifier)) { e.accepted = false; return; }
                                            const dir = (e.angleDelta.y > 0) ? 1 : -1;
                                            const next = Math.max(slRow.modelData.min, Math.min(slRow.modelData.max, Number((slRow.val + dir * slRow.modelData.step).toFixed(4))));
                                            AnserinWallpapers.setParam(win.targetId, slRow.modelData.key, next);
                                            e.accepted = true;
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---------- Life & Motion Toggles ----------
                    Column {
                        width: parent.width
                        spacing: win.s(6)

                        Text {
                            text: (win.isScorpion || win.isSpider) ? "COLOR & BACKDROP"
                                : (win.isBlackHole ? "GRAVITY & COSMOS"
                                : (win.isKoiPond ? "ATMOSPHERE"
                                : (win.isWaterfall ? "DUCKS & ATMOSPHERE" : "LIFE & MOTION")))
                            font.family: ThemeBackend.fontFamily
                            font.pixelSize: Math.round(win.s(10))
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                            color: ThemeBackend.subtext0
                        }

                        Repeater {
                            model: win.isScorpion ? [
                                { key: "colorCycle",    label: "Auto Color Cycle", defOn: false },
                                { key: "codeBg",        label: "Code Backdrop",    defOn: true  },
                                { key: "codeScroll",    label: "Slow Scroll Code", defOn: true  },
                                { key: "codeSpotlight", label: "Footpress & Glow", defOn: true  }
                            ] : (win.isSpider ? [
                                { key: "colorCycle",    label: "Auto Color Cycle",    defOn: false },
                                { key: "codeBg",        label: "Code Backdrop",       defOn: true  },
                                { key: "codeScroll",    label: "Slow Scroll Code",    defOn: true  },
                                { key: "codeSpotlight", label: "Footstep Code Press", defOn: true  }
                            ] : (win.isBlackHole ? [
                                { key: "mouseDent", label: "Mouse Gravity Well",    defOn: true },
                                { key: "lensing",   label: "Gravitational Lensing", defOn: true },
                                { key: "stars",     label: "Stars & Cosmic Dust",   defOn: true }
                            ] : (win.isKoiPond ? [
                                { key: "rain",      label: "Ambient Raindrops", defOn: false },
                                { key: "dragonfly", label: "Dragonfly",         defOn: false },
                                { key: "lilies",    label: "Lily Pads & Lotus", defOn: true  },
                                { key: "petals",    label: "Drifting Petals",   defOn: true  }
                            ] : (win.isWaterfall ? [
                                { key: "showDucks", label: "Show Ducks (Bench & Pool)", defOn: true },
                                { key: "duckSound", label: "Duck Quack Sound",          defOn: true },
                                { key: "weather",   label: "Petals & Snowflakes",       defOn: true },
                                { key: "nightFx",   label: "Fireflies & Shooting Stars", defOn: true }
                            ] : [
                                { key: "autoBlink",  label: "Auto Blink",       defOn: true },
                                { key: "saccades",   label: "Micro-Saccades",   defOn: true },
                                { key: "pupilReact", label: "Pupil Reactivity", defOn: true }
                            ]))))
                            Rectangle {
                                id: tgItem
                                required property var modelData
                                readonly property bool on: win.cfg[modelData.key] !== undefined ? !!win.cfg[modelData.key] : !!modelData.defOn
                                width: parent.width; height: win.s(34); radius: win.s(9)
                                color: tgMa.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0
                                border.width: 1; border.color: ThemeBackend.surface1

                                Text {
                                    anchors.left: parent.left; anchors.leftMargin: win.s(11)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tgItem.modelData.label
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: Math.round(win.s(12))
                                    color: ThemeBackend.text
                                }

                                Rectangle {
                                    anchors.right: parent.right; anchors.rightMargin: win.s(10)
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: win.s(32); height: win.s(18); radius: height / 2
                                    color: tgItem.on ? win.accentCol : ThemeBackend.surface2
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Rectangle {
                                        x: tgItem.on ? parent.width - width - win.s(2) : win.s(2)
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: win.s(14); height: width; radius: width / 2
                                        color: tgItem.on ? "#050810" : ThemeBackend.text
                                        Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                    }
                                }

                                MouseArea {
                                    id: tgMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Sounds.playSfx(tgItem.on ? "reusables/toggle/sfx.wav" : "reusables/switch/sfx.wav");
                                        AnserinWallpapers.setParam(win.targetId, tgItem.modelData.key, !tgItem.on);
                                    }
                                }
                            }
                        }
                    }

                    // ---------- Footer Actions ----------
                    Row {
                        width: parent.width
                        spacing: win.s(8)

                        Rectangle {
                            visible: !win.isBlackHole && !win.isKoiPond && !win.isWaterfall
                            width: (parent.width - win.s(8)) / 2; height: win.s(34); radius: win.s(9)
                            color: blinkMa.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0
                            border.width: 1; border.color: blinkMa.containsMouse ? win.accentCol : ThemeBackend.surface1
                            Text {
                                anchors.centerIn: parent
                                text: win.isScorpion ? "Dissolve All" : (win.isSpider ? "Clear Cocoons" : "Blink Now")
                                font.family: ThemeBackend.fontFamily
                                font.pixelSize: Math.round(win.s(12))
                                color: ThemeBackend.text
                            }
                            MouseArea {
                                id: blinkMa
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Sounds.playSfx("reusables/clickbutton/click.wav");
                                    if (win.isScorpion) AnserinWallpapers.triggerClearCracks();
                                    else if (win.isSpider) AnserinWallpapers.triggerClearCocoons();
                                    else AnserinWallpapers.triggerBlink();
                                }
                            }
                        }

                        Rectangle {
                            width: (win.isBlackHole || win.isKoiPond || win.isWaterfall) ? parent.width : (parent.width - win.s(8)) / 2; height: win.s(34); radius: win.s(9)
                            color: resetMa.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0
                            border.width: 1; border.color: resetMa.containsMouse ? win.accentCol : ThemeBackend.surface1
                            Text {
                                anchors.centerIn: parent
                                text: "Reset"
                                font.family: ThemeBackend.fontFamily
                                font.pixelSize: Math.round(win.s(12))
                                color: ThemeBackend.text
                            }
                            MouseArea {
                                id: resetMa
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Sounds.playSfx("reusables/clickbutton/click.wav");
                                    AnserinWallpapers.reset(win.targetId);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
