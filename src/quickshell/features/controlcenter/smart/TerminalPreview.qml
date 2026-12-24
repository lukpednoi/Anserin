import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import "../../../"

// Realistic miniature desktop + Kitty terminal preview matching config/terminal/prompt.bash
// and src/scripts/terminal-appearance.py verbatim. Prompt-only (no Fastfetch clutter).
// All textures and blur layers release when `active` is false; zero idle timers or loops.
Rectangle {
    id: root
    property var app: null
    property bool active: true
    property string backgroundMode: "clear"   // "default" | "blur" | "clear"
    property real blurFrac: 0.37              // 0..1 mapped from blurSize 1..20
    property string promptMode: "hex"         // "default" | "hex" (displayed as "Path")
    property string borderMode: "white"       // "white" | "default" | "theme" | "none"
    property string workspaceAxis: "horizontal" // "vertical" | "horizontal"

    readonly property bool isHex: promptMode === "hex"
    readonly property bool isBlur: backgroundMode === "blur"
    readonly property bool isClear: backgroundMode === "clear"
    readonly property bool isDefaultBg: backgroundMode === "default"
    readonly property string monoFont: "CaskaydiaCove Nerd Font Mono"
    readonly property string userLabel: (app && app.profileName) ? app.profileName : (SystemInfo.username || "user")
    readonly property string hostLabel: SystemInfo.hostname || "linux"

    readonly property string primaryMonitor: (Quickshell.cursorScreen && Quickshell.cursorScreen.name)
        ? Quickshell.cursorScreen.name
        : (Quickshell.screens.length ? Quickshell.screens[0].name : "")
    readonly property string rawWall: Wallpaper.getWallpaperPath(primaryMonitor)
    readonly property string wallPath: (!rawWall || /\.(mp4|mkv|mov|webm)$/i.test(rawWall) || rawWall.indexOf("000_") !== -1)
        ? (Caching.getCacheDir("wallpaper") + "/current_wallpaper.png")
        : rawWall
    readonly property real dpr: {
        const w = QsWindow.window;
        const m = w && w.screen ? Hyprland.monitorFor(w.screen) : null;
        return (m && m.scale > 0) ? m.scale : 1;
    }

    // Exact contrast & 3-shade segment palette math mirrored from src/scripts/terminal-appearance.py
    function lumOf(r, g, b) {
        const ch = [r, g, b].map(v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4));
        return 0.2126 * ch[0] + 0.7152 * ch[1] + 0.0722 * ch[2];
    }
    function contrastOf(a, b) {
        const l1 = lumOf(a.r, a.g, a.b);
        const l2 = lumOf(b.r, b.g, b.b);
        return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
    }
    readonly property var promptColors: {
        const acc = ThemeBackend.mauve;
        const base = ThemeBackend.base;
        const fgBase = ThemeBackend.text;
        const factors = [0.22, 0.38, 0.55];
        const raw = factors.map(f => Qt.rgba(acc.r * f, acc.g * f, acc.b * f, 1));
        const liftTo = lumOf(base.r, base.g, base.b) < 0.18 ? 1.0 : 0.0;
        let shades = raw;
        for (let pct = 0; pct <= 100; pct += 5) {
            const t = pct / 100;
            const cand = raw.map(c => Qt.rgba(c.r + (liftTo - c.r) * t, c.g + (liftTo - c.g) * t, c.b + (liftTo - c.b) * t, 1));
            if (contrastOf(cand[0], base) >= 3.0) { shades = cand; break; }
            shades = cand;
        }
        const black = Qt.rgba(0, 0, 0, 1);
        const white = Qt.rgba(1, 1, 1, 1);
        const minCur = Math.min(contrastOf(fgBase, shades[0]), contrastOf(fgBase, shades[1]), contrastOf(fgBase, shades[2]));
        let segFg = fgBase;
        if (minCur < 4.5) {
            const minB = Math.min(contrastOf(black, shades[0]), contrastOf(black, shades[1]), contrastOf(black, shades[2]));
            const minW = Math.min(contrastOf(white, shades[0]), contrastOf(white, shades[1]), contrastOf(white, shades[2]));
            segFg = minB >= minW ? black : white;
        }
        return { bg0: shades[0], bg1: shades[1], bg2: shades[2], fg: segFg, line: fgBase };
    }

    readonly property color kittyBorderColor: {
        if (borderMode === "white") return "#ffffff";
        if (borderMode === "theme") return app ? app.cAccent : ThemeBackend.mauve;
        if (borderMode === "none") return "transparent";
        return Qt.rgba(1, 1, 1, 0.28);
    }
    readonly property real kittyBorderWidth: borderMode === "none" ? 0 : (borderMode === "default" ? 1.5 : 2)

    height: 120
    radius: (app && app.night) ? 16 : 14
    clip: true
    color: "#11151d"
    border.width: (app && app.night) ? 0 : 1
    border.color: (app && app.night) ? "transparent" : (app && app.darkMode ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10))

    // Subtle fallback gradient if no wallpaper image exists
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#151b2a" }
            GradientStop { position: 0.5; color: "#1e273c" }
            GradientStop { position: 1.0; color: "#171d2c" }
        }
    }

    // Real desktop wallpaper backdrop
    Image {
        id: wallBg
        anchors.fill: parent
        visible: status === Image.Ready
        source: (root.active && root.wallPath !== "") ? ("file://" + root.wallPath) : ""
        asynchronous: true
        cache: true
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(Math.max(1, Math.round(root.width * root.dpr)), Math.max(1, Math.round(root.height * root.dpr)))
    }

    // One-shot directional slide hint when Workspace axis changes (zero idle loops)
    property bool _ready: false
    property real slideX: 0
    property real slideY: 0
    Component.onCompleted: Qt.callLater(() => { root._ready = true; })
    onWorkspaceAxisChanged: {
        if (!root._ready || !root.active) return;
        if (workspaceAxis === "vertical") {
            slideX = 0;
            slideYAnim.restart();
        } else {
            slideY = 0;
            slideXAnim.restart();
        }
    }
    NumberAnimation { id: slideXAnim; target: root; property: "slideX"; from: 28; to: 0; duration: 240; easing.type: Easing.OutCubic }
    NumberAnimation { id: slideYAnim; target: root; property: "slideY"; from: 22; to: 0; duration: 240; easing.type: Easing.OutCubic }

    // Miniature Kitty window centered inside the desktop frame
    Item {
        id: kittyWin
        anchors.fill: parent
        anchors.margins: 12
        transform: Translate { x: root.slideX; y: root.slideY }

        // Clipped surface (rounded background / blur)
        Item {
            id: kittyClip
            anchors.fill: parent

            // Real blurred wallpaper behind Kitty window when Background == Blur
            Rectangle {
                id: blurMask
                anchors.fill: parent
                radius: 10
                visible: false
                layer.enabled: root.active && root.isBlur && wallBg.status === Image.Ready
            }

            Item {
                anchors.fill: parent
                visible: root.active && root.isBlur && wallBg.status === Image.Ready
                layer.enabled: visible
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: blurMask
                }

                Item {
                    anchors.fill: parent
                    layer.enabled: parent.visible
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 0.16 + Math.max(0, Math.min(1, root.blurFrac)) * 0.84
                        blurMax: 64
                        autoPaddingEnabled: false
                    }

                    Image {
                        x: -kittyWin.x
                        y: -kittyWin.y
                        width: root.width
                        height: root.height
                        source: (root.active && root.isBlur && root.wallPath !== "") ? ("file://" + root.wallPath) : ""
                        asynchronous: true
                        cache: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(Math.max(1, Math.round(root.width * root.dpr)), Math.max(1, Math.round(root.height * root.dpr)))
                    }
                }
            }

            // Kitty background tint (1.0 opaque / 0.35 blur / 0.0 clear — matches terminal-appearance.py)
            Rectangle {
                anchors.fill: parent
                radius: 10
                color: {
                    if (root.isDefaultBg) return ThemeBackend.base;
                    if (root.isBlur) return Qt.rgba(ThemeBackend.base.r, ThemeBackend.base.g, ThemeBackend.base.b, 0.35);
                    return "transparent";
                }
                border.width: root.kittyBorderWidth
                border.color: root.kittyBorderColor
                Behavior on color { ColorAnimation { duration: 180 } }
                Behavior on border.color { ColorAnimation { duration: 160 } }
            }
        }

        // ---- Prompt Only Content ----
        Item {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 12
            anchors.bottomMargin: 12

            // PATH ("hex") mode: exact 2-line connected prompt from config/terminal/prompt.bash
            Item {
                visible: root.isHex
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: line1Row.implicitWidth + 16
                height: 46

                // Crisp GPU rounded-rect bracket: ╭─ (center of line 1) down to ╰─ (center of line 2)
                Item {
                    x: 1
                    y: 0
                    width: 15
                    height: 46
                    clip: true

                    Rectangle {
                        x: 1
                        y: 11
                        width: 26
                        height: 25
                        radius: 6
                        color: "transparent"
                        border.width: 1.5
                        border.color: root.promptColors.line
                    }
                }

                // Line 1:  󰣇  user  󰉋 ~/Anserin 
                Row {
                    id: line1Row
                    x: 16
                    y: 0
                    spacing: 0
                    height: 24

                    // Left cap (bg0)
                    Shape {
                        width: 9; height: 24
                        anchors.verticalCenter: parent.verticalCenter
                        ShapePath {
                            strokeWidth: -1
                            fillColor: root.promptColors.bg0
                            startX: 9; startY: 0
                            PathLine { x: 0; y: 12 }
                            PathLine { x: 9; y: 24 }
                            PathLine { x: 9; y: 0 }
                        }
                    }

                    // Segment 0: Arch glyph (bg0)
                    Rectangle {
                        width: archIcon.implicitWidth + 14; height: 24
                        color: root.promptColors.bg0
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            id: archIcon
                            anchors.centerIn: parent
                            text: "󰣇"
                            font.family: ThemeBackend.iconFont
                            font.pixelSize: 13
                            color: root.promptColors.fg
                        }
                    }

                    // Join 0 -> 1
                    Shape {
                        width: 9; height: 24
                        anchors.verticalCenter: parent.verticalCenter
                        ShapePath {
                            strokeWidth: -1
                            fillColor: root.promptColors.bg1
                            startX: 0; startY: 0
                            PathLine { x: 9; y: 0 }
                            PathLine { x: 9; y: 24 }
                            PathLine { x: 0; y: 24 }
                            PathLine { x: 0; y: 0 }
                        }
                        ShapePath {
                            strokeWidth: -1
                            fillColor: root.promptColors.bg0
                            startX: 0; startY: 0
                            PathLine { x: 9; y: 12 }
                            PathLine { x: 0; y: 24 }
                            PathLine { x: 0; y: 0 }
                        }
                    }

                    // Segment 1: username (bg1)
                    Rectangle {
                        width: userSegTxt.implicitWidth + 16; height: 24
                        color: root.promptColors.bg1
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            id: userSegTxt
                            anchors.centerIn: parent
                            text: root.userLabel
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: root.promptColors.fg
                        }
                    }

                    // Join 1 -> 2
                    Shape {
                        width: 9; height: 24
                        anchors.verticalCenter: parent.verticalCenter
                        ShapePath {
                            strokeWidth: -1
                            fillColor: root.promptColors.bg2
                            startX: 0; startY: 0
                            PathLine { x: 9; y: 0 }
                            PathLine { x: 9; y: 24 }
                            PathLine { x: 0; y: 24 }
                            PathLine { x: 0; y: 0 }
                        }
                        ShapePath {
                            strokeWidth: -1
                            fillColor: root.promptColors.bg1
                            startX: 0; startY: 0
                            PathLine { x: 9; y: 12 }
                            PathLine { x: 0; y: 24 }
                            PathLine { x: 0; y: 0 }
                        }
                    }

                    // Segment 2: folder + path (bg2)
                    Rectangle {
                        width: pathSegRow.implicitWidth + 16; height: 24
                        color: root.promptColors.bg2
                        anchors.verticalCenter: parent.verticalCenter
                        Row {
                            id: pathSegRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                text: "󰉋"
                                font.family: ThemeBackend.iconFont
                                font.pixelSize: 12
                                color: root.promptColors.fg
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: "~/Anserin"
                                font.family: root.monoFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: root.promptColors.fg
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }

                    // End right cap (bg2)
                    Shape {
                        width: 9; height: 24
                        anchors.verticalCenter: parent.verticalCenter
                        ShapePath {
                            strokeWidth: -1
                            fillColor: root.promptColors.bg2
                            startX: 0; startY: 0
                            PathLine { x: 9; y: 12 }
                            PathLine { x: 0; y: 24 }
                            PathLine { x: 0; y: 0 }
                        }
                    }
                }

                // Line 2: ❯ | (Kitty beam cursor)
                Row {
                    x: 18
                    y: 24
                    height: 22
                    spacing: 6

                    Text {
                        text: "❯"
                        font.family: root.monoFont
                        font.pixelSize: 13
                        color: root.promptColors.line
                        style: root.isClear ? Text.Outline : Text.Normal
                        styleColor: Qt.rgba(0, 0, 0, 0.45)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Rectangle {
                        width: 2; height: 14; radius: 1
                        color: ThemeBackend.text
                        opacity: 0.92
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // DEFAULT mode: real Bash PS1='[\u@\h \W]\$ ' + Kitty beam cursor
            Row {
                visible: !root.isHex
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    text: "[" + root.userLabel + "@" + root.hostLabel + " Anserin]$"
                    font.family: root.monoFont
                    font.pixelSize: 12
                    color: ThemeBackend.text
                    style: root.isClear ? Text.Outline : Text.Normal
                    styleColor: Qt.rgba(0, 0, 0, 0.50)
                    anchors.verticalCenter: parent.verticalCenter
                }
                Rectangle {
                    width: 2; height: 14; radius: 1
                    color: ThemeBackend.text
                    opacity: 0.92
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
}
