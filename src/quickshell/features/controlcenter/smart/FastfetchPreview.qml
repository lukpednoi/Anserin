import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../../night" as NightLooks
import "../../../"

// Realistic 2-box Fastfetch preview matching config/fastfetch/config.jsonc and real assets in
// ~/.config/anserin/fastfetch/{ascii,pngs}/. Includes interactive file switching when Random is off
// and a Shuffle button when Random is on. Zero subprocess calls; releases assets when inactive.
Column {
    id: root
    property var app: null
    property bool active: true
    property var ffSettings: ({})

    readonly property bool isNight: app ? app.night : false
    readonly property bool isDark: app ? app.darkMode : true
    readonly property color cTile: app ? app.cTile : ThemeBackend.surface0
    readonly property color cHover: app ? app.cTileHov : ThemeBackend.surface1
    readonly property color cAccent: app ? app.cAccent : ThemeBackend.mauve
    readonly property color cAccent2: app ? app.cAccent2 : ThemeBackend.peach
    readonly property color cOnAccent: app ? app.cOnAccent : "#0b0e14"
    readonly property color cText: app ? app.cText : ThemeBackend.text
    readonly property color cSub: app ? app.cSub : ThemeBackend.subtext0
    readonly property string uiFont: app ? app.uiFont : ThemeBackend.fontFamily
    readonly property string iconFont: app ? app.iconFont : ThemeBackend.iconFont
    readonly property string monoFont: "CaskaydiaCove Nerd Font Mono"

    readonly property string ffDir: TerminalAppearance.fastfetchDir
    readonly property bool autoOn: !!ffSettings.auto
    readonly property bool hideLogo: !!ffSettings.hideLogo
    readonly property bool isRandom: !!ffSettings.random
    readonly property string ffMode: ffSettings.mode || "ascii"          // "default" | "ascii" | "pic"
    readonly property string randomMode: ffSettings.randomMode || "ascii" // "ascii" | "pic" | "both"
    readonly property string savedAscii: ffSettings.ascii || ""
    readonly property string savedPic: ffSettings.pic || ""

    readonly property real dpr: {
        const w = QsWindow.window;
        const m = w && w.screen ? Hyprland.monitorFor(w.screen) : null;
        return (m && m.scale > 0) ? m.scale : 1;
    }

    // Live filesystem listings (automatically reflect newly added/removed files!)
    property var asciiFiles: []
    property var picFiles: []
    property string randomPickKind: "ascii"
    property string randomPickName: ""

    function collectNames(model) {
        const out = [];
        for (let i = 0; i < model.count; i++) {
            const n = String(model.get(i, "fileName") || "");
            if (n) out.push(n);
        }
        out.sort((a, b) => a.toLowerCase().localeCompare(b.toLowerCase()));
        return out;
    }

    function pickRandomPreview() {
        const pool = [];
        if (randomMode === "ascii" || randomMode === "both") {
            for (const f of asciiFiles) pool.push({ kind: "ascii", name: f });
        }
        if (randomMode === "pic" || randomMode === "both") {
            for (const f of picFiles) pool.push({ kind: "pic", name: f });
        }
        if (pool.length === 0) {
            randomPickKind = "default";
            randomPickName = "";
            return;
        }
        let next = pool[Math.floor(Math.random() * pool.length)];
        if (pool.length > 1 && next.kind === randomPickKind && next.name === randomPickName) {
            next = pool[(pool.findIndex(p => p.kind === next.kind && p.name === next.name) + 1) % pool.length];
        }
        randomPickKind = next.kind;
        randomPickName = next.name;
    }

    readonly property string activeKind: {
        if (isRandom) return randomPickName ? randomPickKind : (randomMode === "pic" ? "pic" : (asciiFiles.length ? "ascii" : (picFiles.length ? "pic" : "default")));
        if (ffMode === "ascii" && asciiFiles.length > 0) return "ascii";
        if (ffMode === "pic" && picFiles.length > 0) return "pic";
        return "default";
    }
    readonly property string activeFileName: {
        if (isRandom) return randomPickName;
        if (activeKind === "ascii") {
            if (asciiFiles.indexOf(savedAscii) >= 0) return savedAscii;
            return asciiFiles.length > 0 ? asciiFiles[0] : "";
        }
        if (activeKind === "pic") {
            if (picFiles.indexOf(savedPic) >= 0) return savedPic;
            return picFiles.length > 0 ? picFiles[0] : "";
        }
        return "";
    }
    readonly property var currentList: ffMode === "pic" ? picFiles : asciiFiles
    readonly property bool showFilePicker: !isRandom && (ffMode === "ascii" || ffMode === "pic") && currentList.length > 0
    readonly property bool showRandomBar: isRandom
    property bool dropdownOpen: false

    function selectFile(name) {
        if (!name || !showFilePicker) return;
        TerminalAppearance.setFastfetchOption(ffMode === "pic" ? "pic" : "ascii", name);
        if (app) app.sfx.playSwitch();
        dropdownOpen = false;
    }

    onFfModeChanged: dropdownOpen = false
    onShowFilePickerChanged: if (!showFilePicker) dropdownOpen = false
    onIsRandomChanged: { dropdownOpen = false; if (isRandom && active) pickRandomPreview(); }
    onRandomModeChanged: if (isRandom && active) pickRandomPreview()
    onActiveChanged: { if (!active) dropdownOpen = false; if (active && isRandom && !randomPickName) pickRandomPreview(); }

    FolderListModel {
        id: asciiFolder
        folder: root.active ? ("file://" + root.ffDir + "/ascii") : ""
        nameFilters: ["*.txt"]
        showDirs: false
        onStatusChanged: if (status === FolderListModel.Ready) {
            root.asciiFiles = root.collectNames(asciiFolder);
            if (root.isRandom && !root.randomPickName) root.pickRandomPreview();
        }
        onCountChanged: if (status === FolderListModel.Ready) {
            root.asciiFiles = root.collectNames(asciiFolder);
        }
    }

    FolderListModel {
        id: picFolder
        folder: root.active ? ("file://" + root.ffDir + "/pngs") : ""
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.gif", "*.bmp", "*.avif"]
        showDirs: false
        onStatusChanged: if (status === FolderListModel.Ready) {
            root.picFiles = root.collectNames(picFolder);
            if (root.isRandom && !root.randomPickName) root.pickRandomPreview();
        }
        onCountChanged: if (status === FolderListModel.Ready) {
            root.picFiles = root.collectNames(picFolder);
        }
    }

    property string asciiContent: ""
    readonly property string asciiPath: (root.active && root.activeKind === "ascii" && root.activeFileName !== "")
        ? (root.ffDir + "/ascii/" + root.activeFileName)
        : ""
    onAsciiPathChanged: if (asciiPath === "") asciiContent = ""

    FileView {
        path: root.asciiPath
        watchChanges: false
        printErrors: false
        onLoaded: root.asciiContent = text()
    }

    readonly property string picUrl: (root.active && root.activeKind === "pic" && root.activeFileName !== "")
        ? ("file://" + root.ffDir + "/pngs/" + root.activeFileName)
        : ""

    // Real display resolution string from primary monitor
    readonly property string displayStr: {
        const s = (Quickshell.cursorScreen && Quickshell.cursorScreen.width)
            ? Quickshell.cursorScreen
            : (Quickshell.screens.length ? Quickshell.screens[0] : null);
        return s ? (s.width + "x" + s.height) : "1920x1080";
    }
    readonly property string shortCpu: {
        const c = String(SystemInfo.cpuModel || "CPU").trim();
        return c.length > 26 ? c.slice(0, 26) : c;
    }
    readonly property string shortGpu: {
        const g = String(SystemInfo.gpuModel || "GPU").trim();
        return g.length > 26 ? g.slice(0, 26) : g;
    }
    readonly property string memStr: SystemInfo.totalRamGb ? (SystemInfo.totalRamGb + " GiB") : "--"

    spacing: 8

    // ---- 2-box Fastfetch terminal stage ----
    Rectangle {
        id: stage
        width: parent.width
        implicitHeight: Math.max(168, mainRow.implicitHeight + 22)
        height: implicitHeight
        radius: root.isNight ? 16 : 14
        clip: true
        color: "#0e1218"
        border.width: root.isNight ? 0 : 1
        border.color: root.isNight ? "transparent" : Qt.rgba(1, 1, 1, 0.10)
        opacity: root.autoOn ? 1.0 : 0.72
        Behavior on opacity { NumberAnimation { duration: 180 } }

        // Subtle AUTO OFF badge when auto-fastfetch is disabled
        Rectangle {
            visible: !root.autoOn
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 8
            height: 18
            width: autoOffTxt.implicitWidth + 12
            radius: 9
            z: 3
            color: Qt.rgba(1, 1, 1, 0.08)
            Text {
                id: autoOffTxt
                anchors.centerIn: parent
                text: "AUTO OFF"
                font.family: root.monoFont
                font.pixelSize: 8
                font.weight: Font.DemiBold
                color: "#9aa6bc"
            }
        }

        // Hidden-logo subtle indicator in logo area when hideLogo is ON (keeps space reserved like real fastfetch.py)
        RowLayout {
            id: mainRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 11
            spacing: 11

            // LEFT: Logo slot (always reserves space even when hideLogo == true!)
            Item {
                id: logoSlot
                Layout.preferredWidth: 118
                Layout.fillHeight: true
                Layout.minimumHeight: 144

                // ASCII art preview (braille / text)
                Item {
                    anchors.fill: parent
                    visible: !root.hideLogo && root.activeKind === "ascii" && root.asciiContent !== ""

                    Text {
                        id: asciiText
                        anchors.centerIn: parent
                        text: root.asciiContent
                        font.family: root.monoFont
                        font.pixelSize: 9
                        lineHeight: 0.92
                        color: "#e06c75"
                        scale: Math.min(
                            1.0,
                            (logoSlot.width - 4) / Math.max(1, implicitWidth),
                            (logoSlot.height - 4) / Math.max(1, implicitHeight)
                        )
                    }
                }

                // Picture logo preview (real image from ~/.config/anserin/fastfetch/pngs/)
                Image {
                    anchors.fill: parent
                    anchors.margins: 2
                    visible: !root.hideLogo && root.activeKind === "pic" && root.picUrl !== ""
                    source: root.picUrl
                    asynchronous: true
                    cache: true
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(Math.max(1, Math.round(logoSlot.width * root.dpr)), Math.max(1, Math.round(logoSlot.height * root.dpr)))
                }

                // Default builtin distro logo preview (Arch)
                Text {
                    anchors.centerIn: parent
                    visible: !root.hideLogo && root.activeKind === "default"
                    text: "󰣇"
                    font.family: root.iconFont
                    font.pixelSize: 54
                    color: root.cAccent
                }

                // Very faint frame when Hide ASCII / Pic is on (proves space stays reserved)
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 6
                    visible: root.hideLogo
                    radius: 8
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.08)

                    Text {
                        anchors.centerIn: parent
                        text: "HIDDEN"
                        font.family: root.monoFont
                        font.pixelSize: 8
                        color: Qt.rgba(1, 1, 1, 0.25)
                    }
                }
            }

            // RIGHT: Exact 2-box layout from config/fastfetch/config.jsonc
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                // Box 1: OS / Kernel / Display / Terminal / WM
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: box1Col.implicitHeight + 12
                    radius: 4
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(0.88, 0.90, 0.95, 0.34)

                    Column {
                        id: box1Col
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 1

                        Repeater {
                            model: [
                                { k: "OS      ", v: SystemInfo.osName || "Linux" },
                                { k: "Kernel  ", v: SystemInfo.kernelVersion || "" },
                                { k: "Display ", v: root.displayStr },
                                { k: "Terminal", v: "kitty" },
                                { k: "WM      ", v: SystemInfo.desktopEnv || "Hyprland" }
                            ]
                            Row {
                                required property var modelData
                                width: box1Col.width
                                spacing: 0
                                Text { text: modelData.k; font.family: root.monoFont; font.pixelSize: 8; color: "#e06c75" }
                                Text { text: " : "; font.family: root.monoFont; font.pixelSize: 8; color: "#d8dee9" }
                                Text {
                                    width: Math.max(0, parent.width - 54)
                                    elide: Text.ElideRight
                                    text: String(modelData.v)
                                    font.family: root.monoFont
                                    font.pixelSize: 8
                                    color: "#d8dee9"
                                }
                            }
                        }
                    }
                }

                // Box 2: CPU / GPU / Memory / Uptime
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: box2Col.implicitHeight + 12
                    radius: 4
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(0.88, 0.90, 0.95, 0.34)

                    Column {
                        id: box2Col
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 1

                        Repeater {
                            model: [
                                { k: "CPU     ", v: root.shortCpu },
                                { k: "GPU     ", v: root.shortGpu },
                                { k: "Memory  ", v: root.memStr },
                                { k: "Uptime  ", v: SystemInfo.uptime || "--" }
                            ]
                            Row {
                                required property var modelData
                                width: box2Col.width
                                spacing: 0
                                Text { text: modelData.k; font.family: root.monoFont; font.pixelSize: 8; color: "#e06c75" }
                                Text { text: " : "; font.family: root.monoFont; font.pixelSize: 8; color: "#d8dee9" }
                                Text {
                                    width: Math.max(0, parent.width - 54)
                                    elide: Text.ElideRight
                                    text: String(modelData.v)
                                    font.family: root.monoFont
                                    font.pixelSize: 8
                                    color: "#d8dee9"
                                }
                            }
                        }
                    }
                }

                // Bottom palette color circles (matching config.jsonc "colors" module)
                Row {
                    Layout.leftMargin: 4
                    spacing: 5
                    Repeater {
                        model: ["#3b4252", "#bf616a", "#a3be8c", "#ebcb8b", "#81a1c1", "#b48ead", "#88c0d0", "#e5e9f0"]
                        Rectangle {
                            required property var modelData
                            width: 7; height: 7; radius: 3.5
                            color: String(modelData)
                        }
                    }
                }
            }
        }
    }

    // ---- Inline expanding file dropdown (when Random is OFF and mode is ASCII or Pic) ----
    Column {
        visible: root.showFilePicker
        width: parent.width
        spacing: 5

        // Trigger pill
        Rectangle {
            id: ddTrigger
            width: parent.width
            height: root.isNight ? 38 : 36
            radius: root.isNight ? 14 : 12
            color: root.isNight
                ? Qt.rgba(1, 1, 1, ddHov.hovered || root.dropdownOpen ? 0.10 : 0.06)
                : (ddHov.hovered || root.dropdownOpen ? root.cHover : root.cTile)
            border.width: root.isNight ? 0 : 1
            border.color: root.dropdownOpen
                ? Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, 0.50)
                : (root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07))
            Behavior on color { ColorAnimation { duration: 140 } }
            Behavior on border.color { ColorAnimation { duration: 140 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 11
                anchors.rightMargin: 10
                spacing: 8

                Text {
                    text: root.ffMode === "pic" ? "󰋩" : "󰈔"
                    font.family: root.iconFont
                    font.pixelSize: 13
                    color: root.cAccent
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideMiddle
                    text: root.activeFileName || "Select file"
                    font.family: root.monoFont
                    font.pixelSize: root.isNight ? 11 : 10
                    font.weight: Font.Medium
                    color: root.cText
                }
                Rectangle {
                    height: 18
                    width: cntTxt.implicitWidth + 10
                    radius: 9
                    color: root.isNight ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, 0.14)
                    Text {
                        id: cntTxt
                        anchors.centerIn: parent
                        text: String(root.currentList.length)
                        font.family: root.monoFont
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        color: root.isNight ? Night.sub : root.cAccent
                    }
                }
                Text {
                    text: "󰅀"
                    font.family: root.iconFont
                    font.pixelSize: 14
                    color: root.cSub
                    rotation: root.dropdownOpen ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }
            }

            HoverHandler { id: ddHov }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.app) root.app.sfx.playClick();
                    root.dropdownOpen = !root.dropdownOpen;
                }
            }
        }

        // Expanding dropdown list (in-flow so it never clips or auto-hides the Control Center)
        Rectangle {
            id: ddPanel
            readonly property real targetH: Math.min(196, ddListCol.implicitHeight + 8)
            width: parent.width
            height: root.dropdownOpen ? targetH : 0
            opacity: root.dropdownOpen ? 1.0 : 0.0
            visible: height > 1
            clip: true
            radius: root.isNight ? 14 : 12
            color: root.isNight ? Qt.rgba(1, 1, 1, 0.05) : root.cTile
            border.width: root.isNight ? 0 : 1
            border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.08)
            Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            Flickable {
                anchors.fill: parent
                anchors.margins: 4
                contentWidth: width
                contentHeight: ddListCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: ddListCol.implicitHeight > 188

                Column {
                    id: ddListCol
                    width: parent.width
                    spacing: 2

                    Repeater {
                        model: (root.dropdownOpen || ddPanel.height > 1) ? root.currentList : []
                        Rectangle {
                            id: ddRow
                            required property var modelData
                            readonly property string fName: String(modelData)
                            readonly property bool selected: fName === root.activeFileName
                            width: ddListCol.width
                            height: 30
                            radius: 8
                            color: selected
                                ? Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, root.isNight ? 0.18 : 0.16)
                                : (rowHov.hovered
                                    ? (root.isNight ? Qt.rgba(1, 1, 1, 0.07) : root.cHover)
                                    : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideMiddle
                                    text: ddRow.fName
                                    font.family: root.monoFont
                                    font.pixelSize: 10
                                    font.weight: ddRow.selected ? Font.DemiBold : Font.Normal
                                    color: ddRow.selected ? root.cAccent : root.cText
                                }
                                Text {
                                    visible: ddRow.selected
                                    text: "󰄬"
                                    font.family: root.iconFont
                                    font.pixelSize: 13
                                    color: root.cAccent
                                }
                            }

                            HoverHandler { id: rowHov }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectFile(ddRow.fName)
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Random preview bar (when Random is ON) ----
    Item {
        visible: root.showRandomBar
        width: parent.width
        height: 32

        Text {
            anchors.left: parent.left
            anchors.leftMargin: root.isNight ? 0 : 4
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 108
            elide: Text.ElideRight
            text: "Previewing: " + (root.activeFileName || root.activeKind)
            font.family: root.monoFont
            font.pixelSize: 10
            color: root.cSub
        }

        Rectangle {
            visible: !root.isNight
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 28
            width: shufRow.implicitWidth + 18
            radius: 14
            color: shufHov.hovered ? root.cHover : root.cTile
            border.width: 1
            border.color: Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, 0.34)
            Row {
                id: shufRow
                anchors.centerIn: parent
                spacing: 5
                Text { anchors.verticalCenter: parent.verticalCenter; text: "󰒟"; font.family: root.iconFont; font.pixelSize: 12; color: root.cAccent }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Shuffle"; font.family: root.uiFont; font.pixelSize: 10; font.weight: Font.DemiBold; color: root.cText }
            }
            HoverHandler { id: shufHov }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.app) root.app.sfx.playClick();
                    root.pickRandomPreview();
                }
            }
        }

        NightLooks.NightButton {
            visible: root.isNight
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            icon: "󰒟"
            text: "Shuffle"
            textSize: 12
            onClicked: {
                if (root.app) root.app.sfx.playClick();
                root.pickRandomPreview();
            }
        }
    }
}
