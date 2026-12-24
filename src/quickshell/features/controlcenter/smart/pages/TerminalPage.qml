import QtQuick
import QtQuick.Layouts
import ".."
import "../../../../"

// 7. TERMINAL — Desktop & Appearance, Scrollable Tiling, Infinite Desktop (SmartShortcutTile), Infinite Controls, Fastfetch
Column {
    id: page
    property var app: null
    spacing: 11

    Component.onCompleted: {
        if (typeof TerminalAppearance.checkInfDesktopGuard === "function") TerminalAppearance.checkInfDesktopGuard(false, false);
    }

    readonly property var ta: TerminalAppearance.settings
    readonly property var inf: TerminalAppearance.infiniteSettings
    readonly property bool infMaint: TerminalAppearance.infMaintenance
    readonly property bool infOn: TerminalAppearance.infiniteEnabled
    readonly property var ff: TerminalAppearance.fastfetchSettings
    function optIdx(list, value, fallback) { const i = list.indexOf(value); return i >= 0 ? i : fallback; }

    readonly property var termBgs: ["default", "blur", "clear"]
    readonly property int termBgIdx: optIdx(termBgs, ta.background, 0)
    property real termBlurFrac: Math.max(0, Math.min(1, ((ta.blurSize || TerminalAppearance.defaults.blurSize) - 1) / 19))
    onTermBlurFracChanged: termSave.restart()
    readonly property var termPrompts: ["default", "hex"]
    readonly property int termPromptIdx: optIdx(termPrompts, ta.prompt, 0)
    readonly property var termBorders: ["white", "default", "theme", "none"]
    readonly property int termBorderIdx: optIdx(termBorders, ta.border, 1)
    readonly property var termWss: ["vertical", "horizontal"]
    readonly property int termWsIdx: optIdx(termWss, ta.workspace, 0)

    readonly property var scrollLayouts: ["hyprland", "niri", "hybrid"]
    readonly property int scrollLayoutIdx: optIdx(scrollLayouts, TerminalAppearance.scrollableSettings.windowLayout || "hyprland", 0)
    readonly property bool scrollApps: !!TerminalAppearance.scrollableSettings.appsScrollable

    readonly property var keyModes: ["anserin", "custom"]
    readonly property int panModeIdx: optIdx(keyModes, inf.panMode, 0)
    readonly property int navModeIdx: optIdx(keyModes, inf.navigateMode, 0)
    readonly property int moveModeIdx: optIdx(keyModes, inf.moveMode, 0)
    readonly property int resizeModeIdx: optIdx(keyModes, inf.resizeMode, 0)

    readonly property bool autoFastfetch: !!ff.auto
    readonly property bool ffHideLogo: !!ff.hideLogo
    readonly property var ffModes: ["default", "ascii", "pic"]
    readonly property int ffModeIdx: optIdx(ffModes, ff.mode, 0)
    readonly property bool ffRandom: !!ff.random
    readonly property var ffRandomSrcs: ["ascii", "pic", "both"]
    readonly property int ffRandomSrcIdx: optIdx(ffRandomSrcs, ff.randomMode, 2)

    Timer {
        id: termSave; interval: 400
        onTriggered: {
            const blur = Math.round(1 + page.termBlurFrac * 19);
            if (blur !== (page.ta.blurSize || TerminalAppearance.defaults.blurSize)) TerminalAppearance.setOption("blurSize", blur);
        }
    }

    Connections {
        target: TerminalAppearance
        ignoreUnknownSignals: true
        function onShortcutErrorChanged() { if (TerminalAppearance.shortcutError && page.app) page.app.showToast(TerminalAppearance.shortcutError); }
        function onKeysErrorChanged() {
            const e = TerminalAppearance.keysError || {};
            for (const k in e) if (e[k] && page.app) { page.app.showToast(e[k]); break; }
        }
    }

    SCard {
        app: page.app
        title: "Desktop & Appearance"; icon: "󰆍"
        TerminalPreview {
            width: parent.width
            app: page.app
            active: page.visible
            backgroundMode: page.termBgs[page.termBgIdx]
            blurFrac: page.termBlurFrac
            promptMode: page.termPrompts[page.termPromptIdx]
            borderMode: page.termBorders[page.termBorderIdx]
            workspaceAxis: page.termWss[page.termWsIdx]
        }
        SChoice { app: page.app; width: parent.width; icon: "󰆍"; title: "Background"; options: ["Default", "Blur", "Clear"]; currentIndex: page.termBgIdx; onPicked: (i) => { TerminalAppearance.setOption("background", page.termBgs[i]); page.app.sfx.playSwitch(); } }
        SSlider { app: page.app; visible: page.termBgIdx === 1; icon: "󰂚"; title: "Blur size"; value: page.termBlurFrac; valueText: String(Math.round(1 + page.termBlurFrac * 19)); onMoved: (v) => page.termBlurFrac = v }
        TileGrid {
            SChoice { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰘳"; title: "Prompt"; options: ["Default", "Path"]; currentIndex: page.termPromptIdx; onPicked: (i) => { TerminalAppearance.setOption("prompt", page.termPrompts[i]); page.app.sfx.playSwitch(); } }
            SChoice { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰹑"; title: "Workspace"; options: ["Vertical", "Horizontal"]; currentIndex: page.termWsIdx; onPicked: (i) => { TerminalAppearance.setOption("workspace", page.termWss[i]); page.app.sfx.playSwitch(); } }
        }
        SChoice { app: page.app; width: parent.width; icon: "󰖯"; title: "Border"; options: ["White", "Default", "Theme", "None"]; currentIndex: page.termBorderIdx; onPicked: (i) => { TerminalAppearance.setOption("border", page.termBorders[i]); page.app.sfx.playSwitch(); } }
    }

    SCard {
        app: page.app
        title: "Scrollable Tiling"; icon: "󰖯"
        SChoice { app: page.app; width: parent.width; icon: "󰆍"; title: "Window layout"; options: ["Hyprland", "niri", "Hybrid"]; currentIndex: page.scrollLayoutIdx; onPicked: (i) => { TerminalAppearance.setScrollableOption("windowLayout", page.scrollLayouts[i]); page.app.sfx.playSwitch(); } }
        SToggle { app: page.app; width: parent.width; icon: "󰀻"; title: "Scrollable apps"; geoShape: "arch"; checked: page.scrollApps; onToggled: (v) => { TerminalAppearance.setScrollableOption("appsScrollable", v); page.app.sfx.playToggle(v); } }
    }

    SCard {
        app: page.app
        title: "Infinite Desktop"; icon: "󰍹"
        statusText: page.infMaint ? "UNDER MAINTENANCE" : (page.infOn ? "HOLD & RELEASE" : "OFF")
        Rectangle {
            visible: page.infMaint
            width: parent.width
            implicitHeight: maintCol.implicitHeight + 20
            height: visible ? implicitHeight : 0
            radius: 14
            color: Qt.rgba(0.95, 0.68, 0.24, page.app && !page.app.darkMode ? 0.16 : 0.13)
            border.width: 1
            border.color: Qt.rgba(0.95, 0.68, 0.24, 0.45)
            Column {
                id: maintCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 10
                spacing: 4
                Row {
                    spacing: 6
                    Text {
                        text: "󰀦"
                        font.family: page.app ? page.app.iconFont : "Symbols Nerd Font Mono"
                        font.pixelSize: 13
                        color: page.app && !page.app.darkMode ? "#9a5b00" : "#f6c16b"
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "Under maintenance · กำลังปรับปรุง"
                        font.family: page.app ? page.app.uiFont : "Noto Sans"
                        font.pixelSize: 12
                        font.bold: true
                        color: page.app && !page.app.darkMode ? "#7a4400" : "#ffd891"
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                Text {
                    width: parent.width
                    text: TerminalAppearance.infMaintenanceDetail
                    wrapMode: Text.WordWrap
                    font.family: page.app ? page.app.uiFont : "Noto Sans"
                    font.pixelSize: 11
                    color: page.app ? page.app.cSub : "#9aa2b0"
                }
            }
        }
        SToggle {
            app: page.app
            width: parent.width; icon: "󰍹"; title: "Enable Infinite Desktop"; geoShape: "cookie9"
            checked: page.infOn
            available: !page.infMaint
            onToggled: (v) => {
                if (page.infMaint) return;
                TerminalAppearance.setInfiniteOption("enabled", v);
                page.app.sfx.playToggle(v);
            }
        }
        SShortcut {
            app: page.app
            width: parent.width; icon: "󰌌"; title: "Toggle shortcut"
            shortcut: page.inf.toggleShortcut || ""
            enabled: page.infOn
            opacity: page.infOn ? 1.0 : 0.42
            onRecorded: (c) => { if (!page.infOn) return; TerminalAppearance.saveToggleShortcut(c); page.app.sfx.playLock(); page.app.showToast("Saved: " + c); }
        }
    }

    SCard {
        app: page.app
        title: "Infinite Controls"; icon: "󰆾"
        statusText: page.infMaint ? "UNDER MAINTENANCE" : (page.infOn ? "" : "DISABLED")
        TileGrid {
            enabled: page.infOn
            opacity: page.infOn ? 1.0 : 0.42
            SChoice { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰆾"; title: "Pan"; options: ["Anserin", "Custom"]; currentIndex: page.panModeIdx; onPicked: (i) => { if (!page.infOn) return; TerminalAppearance.setInfiniteOption("panMode", page.keyModes[i]); page.app.sfx.playSwitch(); } }
            SChoice { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰁔"; title: "Go to window"; options: ["Anserin", "Custom"]; currentIndex: page.navModeIdx; onPicked: (i) => { if (!page.infOn) return; TerminalAppearance.setInfiniteOption("navigateMode", page.keyModes[i]); page.app.sfx.playSwitch(); } }
            SChoice { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰁁"; title: "Move window"; options: ["Anserin", "Custom"]; currentIndex: page.moveModeIdx; onPicked: (i) => { if (!page.infOn) return; TerminalAppearance.setInfiniteOption("moveMode", page.keyModes[i]); page.app.sfx.playSwitch(); } }
            SChoice { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰩨"; title: "Resize"; options: ["Anserin", "Custom"]; currentIndex: page.resizeModeIdx; onPicked: (i) => { if (!page.infOn) return; TerminalAppearance.setInfiniteOption("resizeMode", page.keyModes[i]); page.app.sfx.playSwitch(); } }
        }
        SShortcut { app: page.app; visible: page.panModeIdx === 1; enabled: page.infOn; opacity: page.infOn ? 1.0 : 0.42; width: parent.width; icon: "󰌌"; title: "Pan keys"; shortcut: page.inf.panKeys || ""; onRecorded: (c) => { if (!page.infOn) return; TerminalAppearance.saveInfiniteKeys("panKeys", c); page.app.sfx.playLock(); } }
        SShortcut { app: page.app; visible: page.navModeIdx === 1; enabled: page.infOn; opacity: page.infOn ? 1.0 : 0.42; width: parent.width; icon: "󰌌"; title: "Go to window keys"; shortcut: page.inf.navigateKeys || ""; onRecorded: (c) => { if (!page.infOn) return; TerminalAppearance.saveInfiniteKeys("navigateKeys", c); page.app.sfx.playLock(); } }
        SShortcut { app: page.app; visible: page.moveModeIdx === 1; enabled: page.infOn; opacity: page.infOn ? 1.0 : 0.42; width: parent.width; icon: "󰌌"; title: "Move window keys"; shortcut: page.inf.moveKeys || ""; onRecorded: (c) => { if (!page.infOn) return; TerminalAppearance.saveInfiniteKeys("moveKeys", c); page.app.sfx.playLock(); } }
        SShortcut { app: page.app; visible: page.resizeModeIdx === 1; enabled: page.infOn; opacity: page.infOn ? 1.0 : 0.42; width: parent.width; icon: "󰌌"; title: "Resize keys"; shortcut: page.inf.resizeKeys || ""; onRecorded: (c) => { if (!page.infOn) return; TerminalAppearance.saveInfiniteKeys("resizeKeys", c); page.app.sfx.playLock(); } }
    }

    SCard {
        app: page.app
        title: "Fastfetch"; icon: "󰒓"
        FastfetchPreview {
            width: parent.width
            app: page.app
            active: page.visible
            ffSettings: page.ff
        }
        TileGrid {
            SToggle { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰆍"; title: "Auto Fastfetch"; geoShape: "star5"; checked: page.autoFastfetch; onToggled: (v) => { TerminalAppearance.setFastfetchOption("auto", v); page.app.sfx.playToggle(v); } }
            SToggle { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰈉"; title: "Hide ASCII / Pic"; geoShape: "cookie6"; checked: page.ffHideLogo; onToggled: (v) => { TerminalAppearance.setFastfetchOption("hideLogo", v); page.app.sfx.playToggle(v); } }
        }
        TileGrid {
            SChoice { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰆍"; title: "Fastfetch logo"; options: ["Default", "ASCII", "Pic"]; currentIndex: page.ffModeIdx; enabled: !page.ffRandom; opacity: enabled ? 1.0 : 0.45; onPicked: (i) => { TerminalAppearance.setFastfetchOption("mode", page.ffModes[i]); page.app.sfx.playSwitch(); } }
            SToggle { app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1; icon: "󰒟"; title: "Random"; geoShape: "softburst"; checked: page.ffRandom; onToggled: (v) => { TerminalAppearance.setFastfetchOption("random", v); page.app.sfx.playToggle(v); } }
        }
        SChoice { app: page.app; visible: page.ffRandom; width: parent.width; icon: "󰒟"; title: "Random source"; options: ["ASCII", "Pic", "Both"]; currentIndex: page.ffRandomSrcIdx; onPicked: (i) => { TerminalAppearance.setFastfetchOption("randomMode", page.ffRandomSrcs[i]); page.app.sfx.playSwitch(); } }
        SAction {
            app: page.app
            visible: page.ffRandom || page.ffModeIdx > 0; width: parent.width; icon: "󰐕"; title: "Add ASCII / Pic"; actionText: "Open folder"
            onTriggered: {
                page.app.sfx.playClick();
                const pics = page.ffRandom ? page.ff.randomMode === "pic" : page.ff.mode === "pic";
                FileManager.openFolder(TerminalAppearance.fastfetchDir + (pics ? "/pngs" : "/ascii"), false);
            }
        }
    }
}
