import QtQuick
import QtQuick.Layouts
import "../../ui"
import "../../ui/expressive"
import "../../"
import "."

// Classic / Default style for the desktop right-click menu: a frosted vertical card that springs out
// from the pointer with icon badges turning into cookies on hover.
Item {
    id: view
    property bool isVisible: false
    property real targetX: 0
    property real targetY: 0
    property var items: []

    readonly property bool stayVisible: menuContainer.animProgress > 0.001
    readonly property bool canAutoHideOnFocusLoss: menuContainer.animProgress > 0.5
    readonly property Item maskItem: maskTarget

    signal actionTriggered(string act)
    signal closeRequested()

    function s(val) { return Scaler.s(val); }

    function playOpenAnimation() {
        closeAnim.stop();
        openAnim.stop();
        menuContainer.animProgress = 0.0;
        openAnim.restart();
    }

    function playCloseAnimation() {
        openAnim.stop();
        closeAnim.restart();
    }

    readonly property real cornerRadius: Math.max(s(16), Math.min(s(22), ThemeBackend.clampedBorderRadius + s(4)))
    readonly property real menuWidth: s(196)
    readonly property real menuHeight: contentCol.implicitHeight + s(12)
    readonly property real menuOffset: s(4)

    readonly property real clampedX: {
        const margin = s(10);
        if (targetX + menuWidth > view.width - margin)
            return Math.max(margin, targetX - menuWidth - menuOffset);
        return Math.max(margin, Math.min(view.width - menuWidth - margin, targetX + menuOffset));
    }
    readonly property real clampedY: {
        const margin = s(10);
        if (targetY + menuHeight > view.height - margin)
            return Math.max(margin, targetY - menuHeight - menuOffset);
        return Math.max(margin, Math.min(view.height - menuHeight - margin, targetY + menuOffset));
    }

    Item {
        id: maskTarget
        x: view.clampedX
        y: view.clampedY
        width: view.menuWidth
        height: view.menuHeight
    }

    Rectangle {
        id: menuContainer
        property real animProgress: 0.0

        SpringAnimation {
            id: openAnim
            target: menuContainer
            property: "animProgress"
            to: 1.0
            spring: ExMotion.qtSpring("spatialDefault")
            damping: ExMotion.qtDamping("spatialDefault")
            epsilon: 0.002
        }
        NumberAnimation {
            id: closeAnim
            target: menuContainer
            property: "animProgress"
            to: 0.0
            duration: ExMotion.fast
            easing.type: Easing.InQuad
        }

        x: view.clampedX
        y: view.clampedY
        width: view.menuWidth
        height: view.menuHeight
        radius: view.cornerRadius
        color: menuGlass.active ? "transparent" : ThemeBackend.base
        border.width: 1
        border.color: Qt.alpha(ThemeBackend.surface2, 0.5)
        clip: true

        opacity: Math.max(0, Math.min(1, animProgress * 1.4))
        transform: Scale {
            origin.x: Math.max(0, Math.min(menuContainer.width, view.targetX - view.clampedX))
            origin.y: Math.max(0, Math.min(menuContainer.height, view.targetY - view.clampedY))
            xScale: 0.86 + 0.14 * menuContainer.animProgress
            yScale: 0.86 + 0.14 * menuContainer.animProgress
        }

        WallpaperBlur {
            id: menuGlass
            anchors.fill: parent
            radius: parent.radius
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            enabled: view.isVisible
            onClicked: view.closeRequested()
        }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: view.s(6)
            spacing: view.s(2)

            Repeater {
                model: view.items
                DesktopMenuRow {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    icon: modelData.icon
                    iconPath: modelData.act === "claude" ? ClaudePanel.menuIconPath : ""
                    label: modelData.label
                    primary: index === 0
                    interactive: view.isVisible
                    // rows arrive one after another (~35 ms apart) on the same open spring
                    enter: Math.max(0, Math.min(1.2, (menuContainer.animProgress - index * 0.09) / (1 - index * 0.09)))
                    onActivated: view.actionTriggered(modelData.act)
                }
            }
        }
    }
}
