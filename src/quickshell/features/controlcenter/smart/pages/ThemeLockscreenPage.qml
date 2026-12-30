import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "../../../../"
import "../../../guide/theme"
import "../../../../ui"
import "../../../lock"
import "../../../lock/duckspace"

// 4D. THEME -> LOCK SCREEN
// Horizontal Style carousel (Dashboard / Simple / Duck space) with wheel/drag/click interaction matching SDDM & Edit module,
// followed by contextual options for the selected style and the SDDM login screen selector.
Column {
    id: page
    property var app: null
    spacing: 11

    readonly property string primaryMonitor: (Quickshell.cursorScreen && Quickshell.cursorScreen.name) ? Quickshell.cursorScreen.name : (Quickshell.screens.length ? Quickshell.screens[0].name : "")
    readonly property string customBackground: Config.getSetting("lockscreen.backgroundMode", "follow") === "custom" ? Config.getSetting("lockscreen.customBackground", "") : ""
    readonly property string desktopBackground: {
        const path = Wallpaper.getWallpaperPath(primaryMonitor);
        return (!path || /\.(mp4|mkv|mov|webm)$/i.test(path) || path.indexOf("000_") !== -1)
            ? (Caching.getCacheDir("wallpaper") + "/current_wallpaper.png")
            : path;
    }
    readonly property string backgroundPath: customBackground || desktopBackground
    readonly property var lockStyles: ["dashboard", "simple", "duckspace"]
    readonly property int lockStyleIdx: Math.max(0, lockStyles.indexOf(Config.getSetting("lockscreen.style", "dashboard")))
    readonly property bool isSimple: lockStyleIdx === 1
    readonly property bool isDuckSpace: lockStyleIdx === 2
    readonly property bool duckSoundOn: Config.getSetting("lockscreen.duckspaceSound", true)
    readonly property bool duckMusicOn: Config.getSetting("lockscreen.duckspaceMusic", true)
    property bool duckWarnOpen: false
    readonly property var lockAnims: ["default", "padlock", "portal", "portal-large"]
    readonly property int lockAnimIdx: Math.max(0, lockAnims.indexOf(Config.getSetting("lockscreen.animation", "padlock")))

    DuckSpaceMedia {
        id: duckMedia
        onInstalled: if (page.app) page.app.sfx.playQuick()
    }

    function selectBackground(filePath) {
        if (filePath !== "" && (!filePath.startsWith("/") || !/\.(png|jpg|jpeg|webp|svg|gif|bmp|avif|mp4|mkv|mov|webm)$/i.test(filePath))) return;
        Config.updateJsonBulk({ "lockscreen.backgroundMode": filePath ? "custom" : "follow", "lockscreen.customBackground": filePath });
    }
    function openWidgetEditor(mon) {
        Quickshell.execDetached(["quickshell", "-p", Caching.mainQml, "ipc", "call", "lock-redactor", "open", mon || page.primaryMonitor]);
        if (page.app) page.app.closeRequested();
    }
    function pickStyle(key) {
        const cur = Config.getSetting("lockscreen.style", "dashboard");
        if (key === "duckspace" && cur !== "duckspace") {
            if (page.app) page.app.sfx.playClick();
            duckMedia.check();
            page.duckWarnOpen = true;
            return;
        }
        if (key !== cur) Config.setSetting("lockscreen.style", key);
        if (page.app) page.app.sfx.playSwitch();
    }

    Component.onDestruction: { if (Wallpaper.lockPickInline) Wallpaper.closeLockPicker(); }

    Connections {
        target: Wallpaper
        ignoreUnknownSignals: true
        function onLockPicked(path, cardRect, picture) { page.selectBackground(path); }
    }

    SCard {
        app: page.app
        title: "Style"; icon: "󰌾"; statusText: ["DASHBOARD", "SIMPLE", "DUCK SPACE"][page.lockStyleIdx]
        LockStyleCarousel {
            width: parent.width
            app: page.app
            selectedStyle: page.lockStyles[page.lockStyleIdx]
            backgroundPath: page.backgroundPath
            primaryMonitor: page.primaryMonitor
            duckMedia: duckMedia
            active: page.visible
            edgeColor: page.app ? page.app.cCard : ThemeBackend.mantle
            onStylePicked: (key) => page.pickStyle(key)
        }
        TileGrid {
            visible: !page.isDuckSpace
            SAction {
                app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1
                icon: "󰸉"; title: "Background"; actionText: "Select"
                onTriggered: { if (page.app) page.app.sfx.playClick(); Wallpaper.openForLockHere(); }
            }
            SAction {
                app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1
                icon: "󰑓"; title: "Default background"; actionText: "Reset"
                onTriggered: { if (page.app) page.app.sfx.playClick(); page.selectBackground(""); }
            }
        }
        DuckSpaceMediaBar {
            visible: page.isDuckSpace && (duckMedia.busy || (duckMedia.checked && !duckMedia.ready))
            width: parent.width
            media: duckMedia
            cornerRadius: Math.min(ThemeBackend.borderRadius, 12)
            onDownloadRequested: { if (page.app) page.app.sfx.playClick(); duckMedia.install(); }
            onCancelRequested: { if (page.app) page.app.sfx.playClick(); duckMedia.cancel(); }
        }
    }

    SCard {
        app: page.app
        title: "Lock screen"; icon: "󰒓"
        TileGrid {
            visible: page.isDuckSpace
            SToggle {
                app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1
                icon: "󰕾"; title: "Sound"; geoShape: "softburst"
                checked: page.duckSoundOn
                onToggled: (v) => { Config.setSetting("lockscreen.duckspaceSound", v); page.app.sfx.playToggle(v); }
            }
            SToggle {
                app: page.app; Layout.fillWidth: true; Layout.preferredWidth: 1
                icon: "󰎈"; title: "Lofi music"; geoShape: "flower5"
                checked: page.duckMusicOn
                onToggled: (v) => { Config.setSetting("lockscreen.duckspaceMusic", v); page.app.sfx.playToggle(v); }
            }
        }
        SAction {
            app: page.app
            visible: page.isDuckSpace
            width: parent.width; icon: duckMedia.ready ? "󰆴" : "󰇚"
            title: duckMedia.busy
                ? ("Downloading media (" + Math.round(duckMedia.progress * 100) + "%)")
                : (duckMedia.ready
                    ? ("Duck space media (" + (duckMedia.installedSizeText || duckMedia.packSizeLabel) + ")")
                    : ("Duck space media (" + duckMedia.packSizeLabel + ")"))
            actionText: duckMedia.busy ? "Cancel" : (duckMedia.ready ? "Remove" : "Download")
            onTriggered: {
                page.app.sfx.playClick();
                if (duckMedia.busy) duckMedia.cancel();
                else if (duckMedia.ready) duckMedia.remove();
                else duckMedia.install();
            }
        }
        SChoice {
            app: page.app
            visible: !page.isDuckSpace
            width: parent.width; icon: "󰌾"; title: "Animation"
            options: page.isSimple ? ["Default"] : ["Default", "Padlock", "Portal", "Portal Large"]
            currentIndex: page.isSimple ? 0 : page.lockAnimIdx
            onPicked: (i) => {
                if (page.isSimple) return;
                const v = page.lockAnims[i];
                if (v && v !== Config.getSetting("lockscreen.animation", "padlock")) Config.setSetting("lockscreen.animation", v);
                page.app.sfx.playSwitch();
            }
        }
        Repeater {
            model: Quickshell.screens
            SAction {
                app: page.app
                required property var modelData
                visible: !page.isDuckSpace
                width: parent.width; icon: "󰋩"
                title: "Custom lockscreen" + (Quickshell.screens.length > 1 ? (" (" + modelData.name + ")") : "")
                actionText: "Edit"
                onTriggered: { page.app.sfx.playQuick(); page.openWidgetEditor(modelData.name); }
            }
        }
    }

    SCard {
        app: page.app
        title: "Login screen (SDDM)"; icon: "󰍂"; statusText: SddmTheming.appliedStyle === "sigil" ? "SIGIL" : (SddmTheming.appliedStyle === "win11" ? "POWERSHELL" : (SddmTheming.appliedStyle === "new" ? "NEW" : "ORIGINAL"))
        SddmStyles { width: parent.width; app: page.app; rootObj: page.app.shim; showHeader: false }
    }

    // Duck space warning popup (its own overlay window; zero size here)
    Loader {
        active: page.duckWarnOpen
        onActiveChanged: if (page.app) { if (active) page.app.modalOpened(); else page.app.modalClosed(); }
        Component.onDestruction: if (active && page.app) page.app.modalClosed()
        sourceComponent: DuckSpaceWarning {
            needsDownload: !duckMedia.ready
            packSizeLabel: duckMedia.packSizeLabel
            onAccepted: {
                Config.setSetting("lockscreen.style", "duckspace");
                if (!duckMedia.ready && !duckMedia.busy) duckMedia.install();
            }
            onDialogClosed: page.duckWarnOpen = false
        }
    }
}
