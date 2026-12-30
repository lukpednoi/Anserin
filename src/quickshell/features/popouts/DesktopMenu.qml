import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../services/controllers"
import "../../"
import "."

// The desktop's right-click Quick Action menu: Edit widget, the AI panel (last agent used: Claude Code or
// Antigravity), Restart desktop, Lock screen. Renders either the Default (classic vertical card) or Bubble
// (radial glass bubbles) style according to `panel.desktopMenuStyle` (default: "default").
PanelWindow {
    id: desktopMenuWindow
    readonly property int frameInset: ScreenEdges.inset(screen)
    margins { top: frameInset; bottom: frameInset; left: frameInset; right: frameInset }

    screen: DesktopMenuController.screen

    WlrLayershell.namespace: "desktopmenu"
    WlrLayershell.layer: TerminalAppearance.infiniteActive ? WlrLayer.Top : WlrLayer.Bottom
    focusable: desktopMenuWindow.isVisible
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }

    readonly property string menuStyle: Config.getSetting("panel.desktopMenuStyle", "default") === "bubble" ? "bubble" : "default"
    readonly property bool stayVisible: styleLoader.item ? styleLoader.item.stayVisible : false

    property bool isVisible: DesktopMenuController.isVisible
    property real targetX: DesktopMenuController.targetX - frameInset
    property real targetY: DesktopMenuController.targetY - frameInset

    visible: isVisible || stayVisible

    mask: Region {
        item: (desktopMenuWindow.isVisible || desktopMenuWindow.stayVisible) && styleLoader.item
            ? styleLoader.item.maskItem
            : null
    }

    onIsVisibleChanged: {
        if (isVisible) {
            rootContainer.forceActiveFocus();
        } else if (styleLoader.item) {
            styleLoader.item.playCloseAnimation();
        }
    }

    Connections {
        target: DesktopMenuController
        function onMenuTriggered() { desktopMenuWindow.playOpenAnimation(); }
    }

    function playOpenAnimation() {
        rootContainer.forceActiveFocus();
        if (styleLoader.item) styleLoader.item.playOpenAnimation();
        Sounds.playSfx("reusables/clickbutton/click.wav", 0.55);
    }

    property bool _completed: false
    Component.onCompleted: {
        _completed = true;
        if (desktopMenuWindow.isVisible) Qt.callLater(desktopMenuWindow.playOpenAnimation);
    }

    readonly property var items: [
        { act: "redactor", icon: "󰕰", label: desktopMenuWindow.redactorLabel },
        { act: "claude",   icon: "",  label: ClaudePanel.menuLabel },
        { act: "reload",   icon: "󰑐", label: "Restart desktop" },
        { act: "lock",     icon: "󰌾", label: "Lock screen" }
    ]

    readonly property string monitorName: (desktopMenuWindow.screen && desktopMenuWindow.screen.name)
        ? desktopMenuWindow.screen.name
        : ((DesktopMenuController.screen && DesktopMenuController.screen.name) ? DesktopMenuController.screen.name : "")

    readonly property string redactorLabel: {
        if (typeof I18n !== "undefined" && typeof I18n.t === "function") {
            const val = I18n.t("guide.display.widgets.open", "Edit widget");
            if (val && val !== "guide.display.widgets.open") return val;
        }
        return "Edit widget";
    }

    function scriptDir() { return (typeof Caching !== "undefined" && Caching.anserinDir) ? Caching.anserinDir : ""; }

    function openRedactor() {
        DesktopMenuController.hide();
        const dir = scriptDir();
        Quickshell.execDetached(["bash", dir ? (dir + "/scripts/redactor.sh") : "redactor.sh", monitorName, ""]);
    }

    function openClaude() {
        const target = desktopMenuWindow.screen;
        DesktopMenuController.hide();
        ClaudePanel.open(target);
    }

    function reloadShell() {
        DesktopMenuController.hide();
        Quickshell.execDetached(["bash", scriptDir() + "/scripts/reload.sh"]);
    }

    function lockScreen() {
        DesktopMenuController.hide();
        Quickshell.execDetached(["bash", scriptDir() + "/scripts/lock.sh"]);
    }

    function run(act) {
        if (act === "redactor") openRedactor();
        else if (act === "claude") openClaude();
        else if (act === "reload") reloadShell();
        else if (act === "lock") lockScreen();
    }

    Item {
        id: rootContainer
        anchors.fill: parent
        focus: desktopMenuWindow.isVisible
        Keys.onEscapePressed: DesktopMenuController.hide()

        onActiveFocusChanged: {
            if (!activeFocus && desktopMenuWindow.isVisible && styleLoader.item && styleLoader.item.canAutoHideOnFocusLoss)
                DesktopMenuController.hide();
        }

        Loader {
            id: styleLoader
            anchors.fill: parent
            asynchronous: false
            source: desktopMenuWindow.menuStyle === "bubble"
                ? Qt.resolvedUrl("DesktopMenuBubble.qml")
                : Qt.resolvedUrl("DesktopMenuDefault.qml")
            onLoaded: {
                if (desktopMenuWindow._completed && desktopMenuWindow.isVisible && item)
                    item.playOpenAnimation();
            }

            Binding { target: styleLoader.item; property: "isVisible"; value: desktopMenuWindow.isVisible; when: styleLoader.item !== null }
            Binding { target: styleLoader.item; property: "targetX";   value: desktopMenuWindow.targetX;   when: styleLoader.item !== null }
            Binding { target: styleLoader.item; property: "targetY";   value: desktopMenuWindow.targetY;   when: styleLoader.item !== null }
            Binding { target: styleLoader.item; property: "items";     value: desktopMenuWindow.items;     when: styleLoader.item !== null }

            Connections {
                target: styleLoader.item
                ignoreUnknownSignals: true
                function onActionTriggered(act) { desktopMenuWindow.run(act); }
                function onCloseRequested() { DesktopMenuController.hide(); }
            }
        }
    }
}
