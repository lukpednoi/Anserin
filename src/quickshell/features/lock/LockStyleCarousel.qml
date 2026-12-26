import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../../"
import "../../ui"
import "redactor"
import "redactor/elements"
import "duckspace"

// Horizontal Lock screen Style carousel (Dashboard / Simple / Duck space) matching Edit module's
// peek-and-focus cards and SDDM's PreviewStrip mouse-wheel / drag / click-to-focus interaction.
// Clicking a side card slides it to the center; clicking the centered card picks/applies that style.
Item {
    id: root
    property var app: null
    property string selectedStyle: "dashboard"
    property string backgroundPath: ""
    property string primaryMonitor: ""
    property var duckMedia: null
    property bool active: true
    property color edgeColor: ThemeBackend.mantle

    signal stylePicked(string styleKey)
    signal wallpaperSelectRequested(var cardRect, url currentPic)
    signal wallpaperResetRequested()

    readonly property var styleKeys: ["dashboard", "simple", "duckspace"]
    readonly property int selectedIdx: Math.max(0, styleKeys.indexOf(selectedStyle))
    readonly property int centeredIndex: strip.centred

    implicitHeight: strip.implicitHeight
    height: implicitHeight

    // Live Simple lockscreen layout store (only active while this carousel is visible)
    Loader {
        id: simpleStoreLoader
        active: root.active
        sourceComponent: LockLayoutStore { monitorName: root.primaryMonitor || "default" }
    }

    // Read-only context matching LockScreen.qml for previewing the user's Simple layout
    QtObject {
        id: previewCtx
        readonly property string currentUser: SystemInfo.username !== "" ? SystemInfo.username : I18n.t("lock.default_user", "User")
        readonly property string faceIconPath: SystemInfo.avatarPath !== "" ? (SystemInfo.avatarPath.startsWith("file://") ? SystemInfo.avatarPath : "file://" + SystemInfo.avatarPath) : ""
        function s(v) { return Scaler.s(v); }
    }

    PreviewStrip {
        id: strip
        width: parent.width
        columns: 3
        columnSpacing: 12
        carousel: true
        cardWidth: Math.min(Math.max(250, width * 0.72), 340)
        sideScale: 0.86
        edgeColor: root.edgeColor
        focusIndex: root.selectedIdx

        Repeater {
            model: [
                { key: "dashboard", name: "Dashboard" },
                { key: "simple", name: "Simple" },
                { key: "duckspace", name: "Duck space" }
            ]

            Rectangle {
                id: card
                required property var modelData
                required property int index

                readonly property bool isSelected: root.selectedStyle === modelData.key
                readonly property bool isCentered: strip.centred === index
                property real popScale: 1

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: pvBox.height + 44
                radius: Math.min(ThemeBackend.clampedBorderRadius, 16)
                color: cardGlass.active ? "transparent" : (cardMa.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0)
                border.width: isSelected ? 2 : 1
                border.color: isSelected ? ThemeBackend.mauve : Qt.alpha(ThemeBackend.text, cardMa.containsMouse ? 0.24 : 0.12)
                scale: popScale
                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on border.color { ColorAnimation { duration: 180 } }

                GlassFill {
                    id: cardGlass
                    anchors.fill: parent
                    radius: card.radius
                    allowed: true
                    tintColor: cardMa.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0
                }

                SequentialAnimation {
                    id: popAnim
                    NumberAnimation { target: card; property: "popScale"; to: 0.97; duration: 95; easing.type: Easing.OutQuad }
                    NumberAnimation { target: card; property: "popScale"; to: 1.0; duration: 240; easing.type: Easing.OutBack }
                }

                ClippingRectangle {
                    id: pvBox
                    x: 8; y: 8
                    width: parent.width - 16
                    height: Math.round(width * 9 / 16)
                    radius: Math.max(8, card.radius - 4)
                    color: card.modelData.key === "duckspace" ? "#020308" : ThemeBackend.mantle

                    // 1. Dashboard & Simple share the user's real WallpaperMedia background
                    Loader {
                        anchors.fill: parent
                        active: root.active && card.modelData.key !== "duckspace"
                        sourceComponent: WallpaperMedia {
                            path: root.backgroundPath
                            active: root.active && Math.abs(strip.pos - card.index) < 1.5
                        }
                    }

                    // Subtle Dashboard card silhouette so Dashboard & Simple read distinctly at a glance
                    Item {
                        anchors.fill: parent
                        visible: card.modelData.key === "dashboard"
                        enabled: false
                        Rectangle { anchors.fill: parent; color: Qt.rgba(ThemeBackend.scrimColor.r, ThemeBackend.scrimColor.g, ThemeBackend.scrimColor.b, 0.22) }
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width * 0.54
                            height: parent.height * 0.62
                            radius: 12
                            color: Qt.alpha(ThemeBackend.base, 0.72)
                            border.width: 1
                            border.color: Qt.alpha(ThemeBackend.text, 0.14)
                            Column {
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Qt.formatTime(new Date(), "HH:mm")
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: 22
                                    font.bold: true
                                    color: ThemeBackend.text
                                }
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Math.round(pvBox.width * 0.34); height: 14; radius: 7
                                    color: Qt.alpha(ThemeBackend.surface1, 0.85)
                                    border.width: 1; border.color: Qt.alpha(ThemeBackend.text, 0.14)
                                }
                            }
                        }
                    }

                    // 2. Simple: user's real arranged Simple widgets + prompt
                    Item {
                        id: simpleStage
                        anchors.fill: parent
                        visible: card.modelData.key === "simple" && simpleStoreLoader.item !== null
                        enabled: false
                        readonly property var st: simpleStoreLoader.item
                        readonly property real refW: st && st.refW > 0 ? st.refW : 1920
                        readonly property real refH: st && st.refH > 0 ? st.refH : 1080
                        readonly property real fit: Math.min(width / refW, height / refH)

                        Item {
                            width: simpleStage.refW
                            height: simpleStage.refH
                            anchors.centerIn: parent
                            scale: simpleStage.fit

                            Rectangle { anchors.fill: parent; color: Qt.rgba(ThemeBackend.scrimColor.r, ThemeBackend.scrimColor.g, ThemeBackend.scrimColor.b, 0.22) }

                            Loader {
                                anchors.fill: parent
                                active: simpleStage.visible && simpleStage.st !== null
                                sourceComponent: LockLayoutView {
                                    store: simpleStage.st
                                    scope: "screen"
                                    ctx: previewCtx
                                    isPreview: true
                                }
                            }

                            Column {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height * 0.6 - height / 2
                                spacing: Scaler.s(14)
                                LockAvatarElement {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Scaler.s(96); height: width
                                    ctx: previewCtx
                                }
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: pvUser.implicitWidth + Scaler.s(32); height: Scaler.s(36)
                                    radius: height / 2
                                    color: Qt.alpha(ThemeBackend.surface0, 0.8)
                                    border.width: 1; border.color: Qt.alpha(ThemeBackend.text, 0.12)
                                    Text {
                                        id: pvUser; anchors.centerIn: parent
                                        text: previewCtx.currentUser
                                        font.family: ThemeBackend.fontFamily; font.pixelSize: Math.round(Scaler.s(16)); font.bold: true
                                        color: ThemeBackend.text
                                    }
                                }
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Scaler.s(300); height: Scaler.s(46)
                                    radius: Math.min(ThemeBackend.borderRadius, height / 2)
                                    color: Qt.alpha(ThemeBackend.surface0, 0.82)
                                    border.width: 1; border.color: Qt.alpha(ThemeBackend.text, 0.16)
                                    Text {
                                        anchors.centerIn: parent
                                        text: "••••••••"
                                        font.family: ThemeBackend.fontFamily; font.pixelSize: Math.round(Scaler.s(16)); font.letterSpacing: 3
                                        color: ThemeBackend.subtext0
                                    }
                                }
                            }
                        }
                    }

                    // 3. Duck space: preview.jpg + scaled password-screen layout
                    Item {
                        anchors.fill: parent
                        visible: card.modelData.key === "duckspace"
                        enabled: false

                        Image {
                            anchors.fill: parent
                            source: "file://" + Caching.anserinDir + "/assets/lock/duckspace/preview.jpg"
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }

                        Item {
                            width: 1920; height: 1080
                            transformOrigin: Item.TopLeft
                            scale: pvBox.width / 1920

                            DuckSpaceTitle {
                                anchors.right: parent.right; anchors.top: parent.top
                                anchors.rightMargin: Scaler.s(64); anchors.topMargin: Scaler.s(48)
                                reveal: 1
                                live: root.active && card.isCentered && !(root.duckMedia && root.duckMedia.busy)
                            }
                            DuckSpacePassword {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Math.round(parent.height * 0.8 - height / 2)
                                open: 1
                                live: false
                                interactive: false
                            }
                            DuckSpacePower {
                                anchors.right: parent.right; anchors.bottom: parent.bottom
                                anchors.rightMargin: Scaler.s(48); anchors.bottomMargin: Scaler.s(44)
                                opacity: 1
                            }
                        }
                    }
                }

                // Footer row: checkmark + style name (left), subtle status pill for Duck space (right)
                Row {
                    x: 12
                    y: pvBox.y + pvBox.height + 9
                    spacing: 6
                    Text {
                        visible: card.isSelected
                        text: "󰄬"
                        font.family: ThemeBackend.iconFont
                        font.pixelSize: 13
                        color: ThemeBackend.mauve
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: card.modelData.name
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                        color: card.isSelected ? ThemeBackend.mauve : ThemeBackend.text
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Text {
                    visible: card.modelData.key === "duckspace" && root.duckMedia && root.duckMedia.checked
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: pvBox.y + pvBox.height + 10
                    text: root.duckMedia
                        ? (root.duckMedia.busy ? (Math.round(root.duckMedia.progress * 100) + "%")
                            : (root.duckMedia.ready ? "Ready" : root.duckMedia.packSizeLabel))
                        : ""
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    color: root.duckMedia && root.duckMedia.ready ? "#8ce0ff" : ThemeBackend.subtext0
                }

                MouseArea {
                    id: cardMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (strip.centred !== card.index) {
                            strip.choose(card.index);
                            return;
                        }
                        popAnim.restart();
                        root.stylePicked(card.modelData.key);
                    }
                }
            }
        }
    }
}
