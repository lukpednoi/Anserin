import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../../"
import "../../ui"
import "redactor"
import "redactor/elements"
import "duckspace"

// Single 16:9 live Lock screen preview stage + Fastfetch-style expanding capsule dropdown
// (Dashboard / Simple / Duck space). Mounts ONLY the active style preview and releases on close.
Column {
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

    readonly property var styleList: [
        { key: "dashboard", name: "Dashboard", icon: "󰕮" },
        { key: "simple",    name: "Simple",    icon: "󰌾" },
        { key: "duckspace", name: "Duck space", icon: "󰇥" }
    ]
    readonly property var activeStyleObj: {
        for (let i = 0; i < styleList.length; i++) {
            if (styleList[i].key === selectedStyle) return styleList[i];
        }
        return styleList[0];
    }

    readonly property bool isNight: app ? app.night : false
    readonly property bool isDark: app ? app.darkMode : true
    readonly property color cTile: app ? app.cTile : ThemeBackend.surface0
    readonly property color cHover: app ? app.cTileHov : ThemeBackend.surface1
    readonly property color cAccent: app ? app.cAccent : ThemeBackend.mauve
    readonly property color cText: app ? app.cText : ThemeBackend.text
    readonly property color cSub: app ? app.cSub : ThemeBackend.subtext0
    readonly property string uiFont: app ? app.uiFont : ThemeBackend.fontFamily
    readonly property string iconFont: app ? app.iconFont : ThemeBackend.iconFont
    readonly property string monoFont: "CaskaydiaCove Nerd Font Mono"

    property bool dropdownOpen: false
    onActiveChanged: if (!active) dropdownOpen = false
    onSelectedStyleChanged: if (active) stagePulse.restart()

    spacing: 8

    // Live Simple lockscreen layout store (only active while visible and Simple is selected)
    Loader {
        id: simpleStoreLoader
        active: root.active && root.selectedStyle === "simple"
        sourceComponent: LockLayoutStore { monitorName: root.primaryMonitor || "default" }
    }

    // Read-only context matching LockScreen.qml for previewing the user's Simple layout
    QtObject {
        id: previewCtx
        readonly property string currentUser: SystemInfo.username !== "" ? SystemInfo.username : I18n.t("lock.default_user", "User")
        readonly property string faceIconPath: SystemInfo.avatarPath !== "" ? (SystemInfo.avatarPath.startsWith("file://") ? SystemInfo.avatarPath : "file://" + SystemInfo.avatarPath) : ""
        function s(v) { return Scaler.s(v); }
    }

    // ---- Single 16:9 Live Lock Preview Stage ----
    Rectangle {
        id: stageFrame
        width: parent.width
        height: Math.round(width * 9 / 16)
        radius: root.isNight ? 16 : 14
        color: root.selectedStyle === "duckspace" ? "#020308" : ThemeBackend.mantle
        border.width: root.isNight ? 0 : 1
        border.color: root.isNight ? "transparent" : Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, 0.24)

        ParallelAnimation {
            id: stagePulse
            NumberAnimation { target: pvBox; property: "opacity"; from: 0.45; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
        }

        ClippingRectangle {
            id: pvBox
            anchors.fill: parent
            anchors.margins: root.isNight ? 0 : 1
            radius: Math.max(10, stageFrame.radius - 1)
            color: root.selectedStyle === "duckspace" ? "#020308" : ThemeBackend.mantle

            // 1. Dashboard & Simple share the user's real WallpaperMedia background
            Loader {
                anchors.fill: parent
                active: root.active && root.selectedStyle !== "duckspace"
                sourceComponent: WallpaperMedia {
                    path: root.backgroundPath
                    active: root.active
                }
            }

            // Dashboard card layout preview
            Item {
                anchors.fill: parent
                visible: root.selectedStyle === "dashboard"
                enabled: false
                Rectangle { anchors.fill: parent; color: Qt.rgba(ThemeBackend.scrimColor.r, ThemeBackend.scrimColor.g, ThemeBackend.scrimColor.b, 0.22) }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.54
                    height: parent.height * 0.62
                    radius: 14
                    color: Qt.alpha(ThemeBackend.base, 0.72)
                    border.width: 1
                    border.color: Qt.alpha(ThemeBackend.text, 0.14)
                    Column {
                        anchors.centerIn: parent
                        spacing: 8
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatTime(new Date(), "HH:mm")
                            font.family: ThemeBackend.fontFamily
                            font.pixelSize: 28
                            font.bold: true
                            color: ThemeBackend.text
                        }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.round(pvBox.width * 0.34); height: 18; radius: 9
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
                visible: root.selectedStyle === "simple" && simpleStoreLoader.item !== null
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
                visible: root.selectedStyle === "duckspace"
                enabled: false

                Image {
                    anchors.fill: parent
                    source: root.active && root.selectedStyle === "duckspace"
                        ? ("file://" + Caching.anserinDir + "/assets/lock/duckspace/preview.jpg")
                        : ""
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
                        live: root.active && root.selectedStyle === "duckspace" && !(root.duckMedia && root.duckMedia.busy)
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
    }

    // ---- Fastfetch-style inline expanding capsule dropdown ----
    Column {
        width: parent.width
        spacing: 5

        // Trigger capsule pill
        Rectangle {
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
                    text: root.activeStyleObj.icon
                    font.family: root.iconFont
                    font.pixelSize: 13
                    color: root.cAccent
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.activeStyleObj.name
                    font.family: root.uiFont
                    font.pixelSize: root.isNight ? 12 : 11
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
                        text: String(root.styleList.length)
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
                    if (root.app && root.app.sfx) root.app.sfx.playClick();
                    root.dropdownOpen = !root.dropdownOpen;
                }
            }
        }

        // Expanding option list (in-flow so it never clips or triggers panel auto-hide)
        Rectangle {
            id: ddPanel
            readonly property real targetH: ddListCol.implicitHeight + 8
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

            Column {
                id: ddListCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 4
                spacing: 2

                Repeater {
                    model: root.styleList
                    Rectangle {
                        id: ddRow
                        required property var modelData
                        readonly property bool selected: modelData.key === root.selectedStyle
                        width: ddListCol.width
                        height: 32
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
                                text: ddRow.modelData.icon
                                font.family: root.iconFont
                                font.pixelSize: 13
                                color: ddRow.selected ? root.cAccent : root.cSub
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: ddRow.modelData.name
                                font.family: root.uiFont
                                font.pixelSize: 11
                                font.weight: ddRow.selected ? Font.DemiBold : Font.Normal
                                color: ddRow.selected ? root.cAccent : root.cText
                            }
                            Text {
                                visible: ddRow.modelData.key === "duckspace" && root.duckMedia && root.duckMedia.checked
                                text: root.duckMedia
                                    ? (root.duckMedia.busy ? (Math.round(root.duckMedia.progress * 100) + "%")
                                        : (root.duckMedia.ready ? "Ready" : root.duckMedia.packSizeLabel))
                                    : ""
                                font.family: root.monoFont
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                color: root.duckMedia && root.duckMedia.ready ? "#8ce0ff" : root.cSub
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
                            onClicked: {
                                root.dropdownOpen = false;
                                root.stylePicked(ddRow.modelData.key);
                            }
                        }
                    }
                }
            }
        }
    }
}
