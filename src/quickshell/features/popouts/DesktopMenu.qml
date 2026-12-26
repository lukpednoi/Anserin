import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "../../ui"
import "../../ui/expressive"
import "../../services/controllers"
import "../../"
import "."

// The desktop's own menu (right-click on empty desktop): Edit widget, the AI panel, Restart desktop, Lock screen.
// The AI panel's item is named and drawn as the agent it opens with (the last one used: Claude Code or Antigravity).
// A radial menu: a round hub in the accent colour at the pointer, glass bubbles springing out around it one
// after another. Hovering a bubble shows its name in the hub; a picked bubble flies into the hub, then runs.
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

    onIsVisibleChanged: {
        if (isVisible) {
            rootContainer.forceActiveFocus();
        } else {
            showAnim.stop();
            closeAnim.restart();
        }
    }

    mask: Region {
        item: (desktopMenuWindow.isVisible || desktopMenuWindow.shown > 0.001) ? maskTarget : null
    }

    function s(val) { return Scaler.s(val); }

    property bool isVisible: DesktopMenuController.isVisible
    property real targetX: DesktopMenuController.targetX - frameInset
    property real targetY: DesktopMenuController.targetY - frameInset

    Connections {
        target: DesktopMenuController
        function onMenuTriggered() { desktopMenuWindow.playOpenAnimation(); }
    }

    function playOpenAnimation() {
        rootContainer.forceActiveFocus();
        closeAnim.stop();
        foldAnim.stop();
        flightAnim.stop();
        runTimer.stop();
        pickedIndex = -1;
        landed = false;
        fold = 0;
        flight = 0;
        hoverIndex = -1;
        hub.resetSquash();
        hubGrowAnim.restart();
        shown = 0;
        showAnim.restart();
        openSerial++;          // each bubble starts its own spring, one after another
        Sounds.playSfx("reusables/clickbutton/click.wav", 0.55);
    }

    Component.onCompleted: {
        if (desktopMenuWindow.isVisible) Qt.callLater(desktopMenuWindow.playOpenAnimation);
    }

    // ring geometry: the hub in the middle, the bubbles on a circle around it
    readonly property real hubSize: s(76)
    readonly property real bubbleSize: s(50)
    readonly property real ringRadius: s(84)
    readonly property real reach: ringRadius * 1.28 + bubbleSize * 0.62   // room for the opening overshoot
    // the click point, moved in so the whole ring stays on screen
    readonly property real centerX: Math.max(reach + s(6), Math.min(desktopMenuWindow.width - reach - s(6), targetX))
    readonly property real centerY: Math.max(reach + s(6), Math.min(desktopMenuWindow.height - reach - s(6), targetY))

    readonly property var items: [
        { act: "redactor", icon: "󰕰", label: desktopMenuWindow.redactorLabel },
        { act: "claude",   icon: "",          label: ClaudePanel.menuLabel },
        { act: "reload",   icon: "󰑐", label: "Restart desktop" },
        { act: "lock",     icon: "󰌾", label: "Lock screen" }
    ]
    property int hoverIndex: -1
    property int pickedIndex: -1
    property bool landed: false     // the picked bubble has reached the hub
    property int openSerial: 0
    property real shown: 0          // the whole menu: 0 → 1 on open, back to 0 on close
    property real fold: 0           // the bubbles not picked folding in after a pick
    property real flight: 0         // the picked bubble shooting into the hub

    visible: isVisible || shown > 0.001

    NumberAnimation { id: showAnim; target: desktopMenuWindow; property: "shown"; to: 1; duration: 120; easing.type: Easing.OutQuad }
    NumberAnimation { id: closeAnim; target: desktopMenuWindow; property: "shown"; to: 0; duration: ExMotion.normal; easing.type: Easing.InQuad }
    property real hubGrow: 0        // the hub popping in: once past full size, then back
    NumberAnimation { id: hubGrowAnim; target: desktopMenuWindow; property: "hubGrow"; from: 0; to: 1; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 3 }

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

    // a bubble was clicked: it shoots into the hub (0.18 s) while the others fold in, the hub squashes and wobbles
    // like jelly, then (0.32 s later) its action runs and the menu closes
    function pick(i) {
        if (pickedIndex >= 0 || i < 0 || i >= items.length) return;
        pickedIndex = i;
        hoverIndex = -1;
        Sounds.playSfx("reusables/clickbutton/click.wav", 0.7);
        foldAnim.restart();
        flightAnim.restart();
    }

    NumberAnimation { id: foldAnim; target: desktopMenuWindow; property: "fold"; from: 0; to: 1; duration: ExMotion.normal; easing.type: Easing.InQuad }
    NumberAnimation {
        id: flightAnim
        target: desktopMenuWindow
        property: "flight"
        from: 0; to: 1
        duration: 180
        easing.type: Easing.InQuad
        onFinished: {
            desktopMenuWindow.landed = true;
            hub.impact(-90 + desktopMenuWindow.pickedIndex * 360 / desktopMenuWindow.items.length);
            runTimer.restart();
        }
    }
    Timer {
        id: runTimer
        interval: 320
        onTriggered: {
            const i = desktopMenuWindow.pickedIndex;
            if (i >= 0 && i < desktopMenuWindow.items.length) desktopMenuWindow.run(desktopMenuWindow.items[i].act);
        }
    }

    Item {
        id: rootContainer
        anchors.fill: parent
        focus: desktopMenuWindow.isVisible
        Keys.onEscapePressed: DesktopMenuController.hide()

        onActiveFocusChanged: {
            if (!activeFocus && desktopMenuWindow.isVisible && desktopMenuWindow.shown > 0.5 && desktopMenuWindow.pickedIndex < 0)
                DesktopMenuController.hide();
        }

        Item {
            id: maskTarget
            x: desktopMenuWindow.centerX - desktopMenuWindow.reach
            y: desktopMenuWindow.centerY - desktopMenuWindow.reach
            width: desktopMenuWindow.reach * 2
            height: width
        }

        Item {
            id: menuContainer
            readonly property bool glassOn: ringGlass.active
            x: maskTarget.x; y: maskTarget.y
            width: maskTarget.width; height: maskTarget.height

            // the menu opens under the pointer, so a second right-click lands on it: any right-click here, or a
            // click on the empty space between the bubbles, closes it (bubbles and hub take only left clicks)
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                enabled: desktopMenuWindow.isVisible && desktopMenuWindow.pickedIndex < 0
                onClicked: DesktopMenuController.hide()
            }

            // one frosted wallpaper for the whole ring, cut to the bubble circles
            // (not hidden by glassOn: the blur only turns on while its parent is visible)
            Item {
                anchors.fill: parent
                opacity: desktopMenuWindow.shown
                layer.enabled: menuContainer.glassOn
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: bubbleMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 0.15
                }
                WallpaperBlur {
                    id: ringGlass
                    anchors.fill: parent
                    radius: 0
                    rim: 0
                }
            }

            // the same circles as the bubbles (place and size), as the glass's cut-out
            Item {
                id: bubbleMask
                anchors.fill: parent
                visible: false
                layer.enabled: menuContainer.glassOn
                Repeater {
                    model: desktopMenuWindow.items.length
                    Rectangle {
                        required property int index
                        readonly property Item twin: slots.itemAt(index)
                        visible: twin !== null && twin.opacity > 0.15
                        width: desktopMenuWindow.bubbleSize; height: width
                        radius: width / 2
                        x: twin ? twin.x : 0
                        y: twin ? twin.y : 0
                        scale: twin ? twin.scale * twin.growth : 1
                        color: "white"
                    }
                }
            }

            Repeater {
                id: slots
                model: desktopMenuWindow.items
                RadialSlot {
                    required property var modelData
                    required property int index
                    slotIndex: index
                    count: desktopMenuWindow.items.length
                    width: desktopMenuWindow.bubbleSize; height: width
                    ringRadius: desktopMenuWindow.ringRadius
                    centerX: menuContainer.width / 2
                    centerY: menuContainer.height / 2
                    shown: desktopMenuWindow.shown
                    fold: desktopMenuWindow.fold
                    flight: desktopMenuWindow.flight
                    picked: desktopMenuWindow.pickedIndex === index
                    z: picked ? 2 : 0      // the picked one flies over the hub and melts into it
                    openSerial: desktopMenuWindow.openSerial
                    glass: menuContainer.glassOn
                    icon: modelData.icon
                    iconPath: modelData.act === "claude" ? ClaudePanel.menuIconPath : ""
                    interactive: desktopMenuWindow.isVisible && desktopMenuWindow.pickedIndex < 0
                    onHoveredChanged: {
                        if (hovered) desktopMenuWindow.hoverIndex = index;
                        else if (desktopMenuWindow.hoverIndex === index) desktopMenuWindow.hoverIndex = -1;
                    }
                    onActivated: desktopMenuWindow.pick(index)
                }
            }

            RadialHub {
                id: hub
                readonly property var pickedItem: desktopMenuWindow.landed && desktopMenuWindow.pickedIndex >= 0 ? desktopMenuWindow.items[desktopMenuWindow.pickedIndex] : null
                width: desktopMenuWindow.hubSize; height: width
                anchors.centerIn: parent
                z: 1
                scale: (0.55 + 0.45 * Math.max(0, desktopMenuWindow.hubGrow)) * (0.6 + 0.4 * desktopMenuWindow.shown)
                opacity: Math.min(1, desktopMenuWindow.shown * 1.6)
                open: Math.min(1, Math.max(0, desktopMenuWindow.hubGrow))
                label: desktopMenuWindow.hoverIndex >= 0 ? desktopMenuWindow.items[desktopMenuWindow.hoverIndex].label : ""
                picked: pickedItem !== null
                pending: desktopMenuWindow.pickedIndex >= 0 && !desktopMenuWindow.landed
                pickedIcon: pickedItem ? pickedItem.icon : ""
                pickedIconPath: pickedItem && pickedItem.act === "claude" ? ClaudePanel.menuIconPath : ""
                onCloseRequested: DesktopMenuController.hide()
            }
        }
    }
}
