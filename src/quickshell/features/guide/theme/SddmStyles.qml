import "../../../" as Real
import "../../night" as NightLooks
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// Single 16:9 live Login screen (SDDM) preview stage + Fastfetch-style expanding capsule dropdown
// (Original / New / PowerShell) with preview-before-apply so browsing never triggers password prompts.
Item {
    id: root

    required property var rootObj
    property var app: null
    property bool showHeader: true
    readonly property string selectedStyle: Real.SddmTheming.appliedStyle

    readonly property var styleList: [
        { key: "old",   name: "Original",   icon: "󰍂" },
        { key: "new",   name: "New",        icon: "󰍂" },
        { key: "win11", name: "PowerShell", icon: "󰆍" },
        { key: "sigil", name: "Sigil",      icon: "✦" }
    ]

    property string previewStyle: Real.SddmTheming.appliedStyle || "old"
    property bool dropdownOpen: false

    readonly property var activeStyleObj: {
        for (let i = 0; i < styleList.length; i++) {
            if (styleList[i].key === previewStyle) return styleList[i];
        }
        return styleList[0];
    }
    readonly property bool isDirty: previewStyle !== selectedStyle

    readonly property bool isNight: app ? app.night : false
    readonly property bool isDark: app ? app.darkMode : true
    readonly property color cTile: app ? app.cTile : Real.ThemeBackend.surface0
    readonly property color cHover: app ? app.cTileHov : Real.ThemeBackend.surface1
    readonly property color cAccent: app ? app.cAccent : Real.ThemeBackend.mauve
    readonly property color cText: app ? app.cText : Real.ThemeBackend.text
    readonly property color cSub: app ? app.cSub : Real.ThemeBackend.subtext0
    readonly property string uiFont: app ? app.uiFont : Real.ThemeBackend.fontFamily
    readonly property string iconFont: app ? app.iconFont : Real.ThemeBackend.iconFont
    readonly property string monoFont: "CaskaydiaCove Nerd Font Mono"

    property string _loadedStyle: ""

    function syncPreviewLoader() {
        if (!root.visible || !root.previewStyle) {
            if (_loadedStyle !== "") {
                _loadedStyle = "";
                sddmPreviewLoader.setSource("");
            }
            return;
        }
        if (_loadedStyle === root.previewStyle) return;
        _loadedStyle = root.previewStyle;
        sddmPreviewLoader.setSource(Qt.resolvedUrl("SddmPreview.qml"), {
            style: root.previewStyle,
            objectName: "sddm-preview-" + root.previewStyle,
            width: 1280,
            height: 720,
            enabled: false
        });
    }

    onSelectedStyleChanged: {
        if (selectedStyle) previewStyle = selectedStyle;
    }
    onVisibleChanged: {
        if (!visible) dropdownOpen = false;
        else if (!isDirty && selectedStyle) previewStyle = selectedStyle;
        syncPreviewLoader();
    }
    onPreviewStyleChanged: {
        if (visible) {
            stagePulse.restart();
            syncPreviewLoader();
        }
    }
    Component.onCompleted: if (visible) syncPreviewLoader()

    objectName: "sddm-styles"
    Layout.fillWidth: true
    implicitHeight: column.implicitHeight
    height: implicitHeight

    Column {
        id: column
        width: parent.width
        spacing: 8

        Text {
            visible: root.showHeader
            text: "SDDM"
            color: root.cText
            font.family: root.uiFont
            font.pixelSize: root.rootObj ? root.rootObj.s(16) : 16
            font.bold: true
        }

        // ---- Single 16:9 Live SDDM Preview Stage ----
        Rectangle {
            id: previewFrame
            width: parent.width
            height: Math.round(width * 9 / 16)
            radius: root.isNight ? 16 : 14
            color: Real.ThemeBackend.mantle
            border.width: root.isNight ? 0 : 1
            border.color: root.isNight
                ? "transparent"
                : Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, root.isDirty ? 0.42 : 0.24)

            ParallelAnimation {
                id: stagePulse
                NumberAnimation { target: previewClip; property: "opacity"; from: 0.45; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
            }

            ClippingRectangle {
                id: previewClip
                anchors.fill: parent
                anchors.margins: root.isNight ? 0 : 1
                radius: Math.max(10, previewFrame.radius - 1)
                color: Real.ThemeBackend.mantle

                Loader {
                    id: sddmPreviewLoader
                    x: 0
                    y: 0
                    width: 1280
                    height: 720
                    transformOrigin: Item.TopLeft
                    scale: previewClip.width / 1280
                    onLoaded: if (item) {
                        item.active = Qt.binding(() => root.visible);
                    }
                }

                // Top-right status badge (APPLIED vs PREVIEW)
                Rectangle {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 9
                    height: 20
                    width: badgeTxt.implicitWidth + 14
                    radius: 10
                    z: 3
                    color: root.isDirty
                        ? Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, 0.85)
                        : Qt.rgba(0.05, 0.06, 0.10, 0.62)
                    border.width: 1
                    border.color: root.isDirty ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.16)
                    Text {
                        id: badgeTxt
                        anchors.centerIn: parent
                        text: root.isDirty ? "PREVIEW" : "APPLIED"
                        font.family: root.monoFont
                        font.pixelSize: 8
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6
                        color: root.isDirty ? (root.app ? root.app.cOnAccent : "#0b0e14") : "#edf1f8"
                    }
                }
            }
        }

        // ---- Fastfetch-style inline expanding capsule dropdown ----
        Column {
            width: parent.width
            spacing: 5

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
                            color: root.isNight ? Real.Night.sub : root.cAccent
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
                    enabled: !Real.SddmTheming.busy
                    onClicked: {
                        if (root.app && root.app.sfx) root.app.sfx.playClick();
                        root.dropdownOpen = !root.dropdownOpen;
                    }
                }
            }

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
                            readonly property bool previewed: modelData.key === root.previewStyle
                            readonly property bool applied: modelData.key === root.selectedStyle
                            objectName: "sddm-select-" + modelData.key
                            width: ddListCol.width
                            height: 32
                            radius: 8
                            color: previewed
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
                                    color: ddRow.previewed ? root.cAccent : root.cSub
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: ddRow.modelData.name
                                    font.family: root.uiFont
                                    font.pixelSize: 11
                                    font.weight: ddRow.previewed ? Font.DemiBold : Font.Normal
                                    color: ddRow.previewed ? root.cAccent : root.cText
                                }
                                Text {
                                    visible: ddRow.applied
                                    text: "Applied"
                                    font.family: root.monoFont
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    color: root.cSub
                                }
                                Text {
                                    visible: ddRow.previewed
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
                                enabled: !Real.SddmTheming.busy
                                onClicked: {
                                    if (root.app && root.app.sfx) root.app.sfx.playSwitch();
                                    root.previewStyle = ddRow.modelData.key;
                                    root.dropdownOpen = false;
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- Apply bar (shown when previewing a different SDDM theme or while applying) ----
        Item {
            visible: root.isDirty || Real.SddmTheming.busy
            width: parent.width
            height: 32

            Text {
                anchors.left: parent.left
                anchors.leftMargin: root.isNight ? 0 : 4
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 116
                elide: Text.ElideRight
                text: Real.SddmTheming.busy
                    ? "Applying SDDM theme…"
                    : ("Previewing: " + root.activeStyleObj.name)
                font.family: root.monoFont
                font.pixelSize: 10
                color: root.cSub
            }

            Rectangle {
                visible: !root.isNight
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 28
                width: applyRow.implicitWidth + 20
                radius: 14
                opacity: Real.SddmTheming.busy ? 0.55 : 1.0
                color: applyHov.hovered ? Qt.lighter(root.cAccent, 1.08) : root.cAccent
                Behavior on color { ColorAnimation { duration: 120 } }
                Row {
                    id: applyRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰄬"
                        font.family: root.iconFont
                        font.pixelSize: 12
                        color: root.app ? root.app.cOnAccent : "#0b0e14"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Real.SddmTheming.busy ? "Applying…" : "Apply"
                        font.family: root.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: root.app ? root.app.cOnAccent : "#0b0e14"
                    }
                }
                HoverHandler { id: applyHov }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    enabled: !Real.SddmTheming.busy
                    onClicked: {
                        if (root.app && root.app.sfx) root.app.sfx.playClick();
                        Real.SddmTheming.select(root.previewStyle);
                    }
                }
            }

            NightLooks.NightButton {
                visible: root.isNight
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "󰄬"
                text: Real.SddmTheming.busy ? "Applying…" : "Apply"
                textSize: 12
                solid: true
                enabled: !Real.SddmTheming.busy
                onClicked: {
                    if (root.app && root.app.sfx) root.app.sfx.playClick();
                    Real.SddmTheming.select(root.previewStyle);
                }
            }
        }

        // Error message if SDDM install failed / cancelled
        Text {
            objectName: "sddm-status"
            width: parent.width
            visible: text !== ""
            text: Real.SddmTheming.error || ""
            color: Real.ThemeBackend.red
            font.family: root.uiFont
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }
    }
}
