import QtQuick
import QtQuick.Effects
import "../../ui"
import "../../ui/expressive"
import "../../"
import "."

// Radial Bubble style for the desktop right-click menu: a round accent hub at the pointer with glass bubbles
// springing out clockwise around it. Hovering a bubble shows its name in the hub; picking flies it into the hub.
Item {
    id: view
    property bool isVisible: false
    property real targetX: 0
    property real targetY: 0
    property var items: []

    readonly property bool stayVisible: view.shown > 0.001
    readonly property bool canAutoHideOnFocusLoss: view.shown > 0.5 && view.pickedIndex < 0
    readonly property Item maskItem: maskTarget

    signal actionTriggered(string act)
    signal closeRequested()

    function s(val) { return Scaler.s(val); }

    function playOpenAnimation() {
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
    }

    function playCloseAnimation() {
        showAnim.stop();
        foldAnim.stop();
        flightAnim.stop();
        runTimer.stop();
        closeAnim.restart();
    }

    // ring geometry: the hub in the middle, the bubbles on a circle around it
    readonly property real hubSize: s(76)
    readonly property real bubbleSize: s(50)
    readonly property real ringRadius: s(84)
    readonly property real reach: ringRadius * 1.28 + bubbleSize * 0.62   // room for the opening overshoot
    // the click point, moved in so the whole ring stays on screen
    readonly property real centerX: Math.max(reach + s(6), Math.min(view.width - reach - s(6), targetX))
    readonly property real centerY: Math.max(reach + s(6), Math.min(view.height - reach - s(6), targetY))

    property int hoverIndex: -1
    property int pickedIndex: -1
    property bool landed: false     // the picked bubble has reached the hub
    property int openSerial: 0
    property real shown: 0          // the whole menu: 0 → 1 on open, back to 0 on close
    property real fold: 0           // the bubbles not picked folding in after a pick
    property real flight: 0         // the picked bubble shooting into the hub
    property real hubGrow: 0        // the hub popping in: once past full size, then back

    NumberAnimation { id: showAnim; target: view; property: "shown"; to: 1; duration: 120; easing.type: Easing.OutQuad }
    NumberAnimation { id: closeAnim; target: view; property: "shown"; to: 0; duration: ExMotion.normal; easing.type: Easing.InQuad }
    NumberAnimation { id: hubGrowAnim; target: view; property: "hubGrow"; from: 0; to: 1; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 3 }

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

    NumberAnimation { id: foldAnim; target: view; property: "fold"; from: 0; to: 1; duration: ExMotion.normal; easing.type: Easing.InQuad }
    NumberAnimation {
        id: flightAnim
        target: view
        property: "flight"
        from: 0; to: 1
        duration: 180
        easing.type: Easing.InQuad
        onFinished: {
            view.landed = true;
            hub.impact(-90 + view.pickedIndex * 360 / Math.max(1, view.items.length));
            runTimer.restart();
        }
    }
    Timer {
        id: runTimer
        interval: 320
        onTriggered: {
            const i = view.pickedIndex;
            if (i >= 0 && i < view.items.length) view.actionTriggered(view.items[i].act);
        }
    }

    Item {
        id: maskTarget
        x: view.centerX - view.reach
        y: view.centerY - view.reach
        width: view.reach * 2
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
            enabled: view.isVisible && view.pickedIndex < 0
            onClicked: view.closeRequested()
        }

        // one frosted wallpaper for the whole ring, cut to the bubble circles
        // (not hidden by glassOn: the blur only turns on while its parent is visible)
        Item {
            anchors.fill: parent
            opacity: view.shown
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
                model: view.items.length
                Rectangle {
                    required property int index
                    readonly property Item twin: slots.itemAt(index)
                    visible: twin !== null && twin.opacity > 0.15
                    width: view.bubbleSize; height: width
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
            model: view.items
            RadialSlot {
                required property var modelData
                required property int index
                slotIndex: index
                count: view.items.length
                width: view.bubbleSize; height: width
                ringRadius: view.ringRadius
                centerX: menuContainer.width / 2
                centerY: menuContainer.height / 2
                shown: view.shown
                fold: view.fold
                flight: view.flight
                picked: view.pickedIndex === index
                z: picked ? 2 : 0      // the picked one flies over the hub and melts into it
                openSerial: view.openSerial
                glass: menuContainer.glassOn
                icon: modelData.icon
                iconPath: modelData.act === "claude" ? ClaudePanel.menuIconPath : ""
                interactive: view.isVisible && view.pickedIndex < 0
                onHoveredChanged: {
                    if (hovered) view.hoverIndex = index;
                    else if (view.hoverIndex === index) view.hoverIndex = -1;
                }
                onActivated: view.pick(index)
            }
        }

        RadialHub {
            id: hub
            readonly property var pickedItem: view.landed && view.pickedIndex >= 0 ? view.items[view.pickedIndex] : null
            width: view.hubSize; height: width
            anchors.centerIn: parent
            z: 1
            scale: (0.55 + 0.45 * Math.max(0, view.hubGrow)) * (0.6 + 0.4 * view.shown)
            opacity: Math.min(1, view.shown * 1.6)
            open: Math.min(1, Math.max(0, view.hubGrow))
            label: view.hoverIndex >= 0 ? view.items[view.hoverIndex].label : ""
            picked: pickedItem !== null
            pending: view.pickedIndex >= 0 && !view.landed
            pickedIcon: pickedItem ? pickedItem.icon : ""
            pickedIconPath: pickedItem && pickedItem.act === "claude" ? ClaudePanel.menuIconPath : ""
            onCloseRequested: view.closeRequested()
        }
    }
}
