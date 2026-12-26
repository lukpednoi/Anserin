import QtQuick
import "../../"
import "../../ui"

Rectangle {
    id: filterBarBackground
    property var hostWin: null
    property var monitorListModel: null
    property var searchStateObj: null

    readonly property alias searchInput: searchInput

    function s(v) { return hostWin ? hostWin.s(v) : Scaler.s(v); }

    objectName: "wallpaper-filter-bar"
    anchors.top: parent ? parent.top : undefined
    anchors.topMargin: (hostWin && hostWin.embedded) ? 0 : ((hostWin && hostWin.isReady) ? s(65) : s(-75))
    opacity: (hostWin && hostWin.isReady) ? 1.0 : 0.0
    Behavior on anchors.topMargin { NumberAnimation { duration: 650; easing.type: Easing.OutQuint } }
    Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
    anchors.horizontalCenterOffset: (hostWin && hostWin.barRoom > 0 && parent) ? (hostWin.barRoom - parent.width) / 2 : 0
    z: 200
    height: s((hostWin && hostWin.embedded) ? 88 : 48)
    width: (hostWin && hostWin.embedded) ? (parent ? parent.width : 0) : Math.min((hostWin && hostWin.barRoom > 0) ? hostWin.barRoom : (parent ? parent.width : 800), filterRow.width + s(20))
    radius: ThemeBackend.borderRadius
    color: filterGlass.active ? "transparent" : Qt.rgba(ThemeBackend.base.r, ThemeBackend.base.g, ThemeBackend.base.b, 0.90)
    border.color: ThemeBackend.surface0
    border.width: 1

    // Liquid Glass, like the other popups
    WallpaperBlur {
        id: filterGlass
        anchors.fill: parent
        radius: parent.radius
        z: -1
    }

    WallpaperColorRow {
        objectName: "wallpaper-filter-colors"
        visible: hostWin ? hostWin.embedded : false
        x: filterBarBackground.s(10); y: filterBarBackground.s(47)
        width: parent.width - filterBarBackground.s(20)
        colors: hostWin ? hostWin.filterColors : []
        current: hostWin ? hostWin.currentFilter : ""
        active: hostWin ? !hostWin.isApplying : false
        scaler: filterBarBackground.s
        onPicked: (name) => { if (hostWin) hostWin.setFilter(name); }
    }

    Flickable {
        id: filterScroll
        x: filterBarBackground.s(10); y: filterBarBackground.s(7)
        width: parent.width - filterBarBackground.s(20); height: filterBarBackground.s(34)
        contentWidth: filterRow.width; contentHeight: height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Row {
            id: filterRow; spacing: filterBarBackground.s(8)

            Rectangle {
                id: notifDrawer; height: filterBarBackground.s(34)
                property real paddingLeft: (hostWin && hostWin.showSpinner) ? filterBarBackground.s(36) : filterBarBackground.s(12)
                property real targetWidth: (hostWin && hostWin.showNotification) ? Math.min(notifTextDrawer.implicitWidth + paddingLeft + filterBarBackground.s(16), filterBarBackground.s(300)) : 0
                width: targetWidth; visible: width > 0.1; radius: ThemeBackend.borderRadius; clip: true; anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                color: ThemeBackend.surface0; border.color: ThemeBackend.surface1; border.width: 1
                Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 200 } }
                Behavior on border.color { ColorAnimation { duration: 200 } }

                Item {
                    visible: hostWin ? hostWin.showSpinner : false
                    width: filterBarBackground.s(34)
                    height: filterBarBackground.s(34)
                    anchors.left: parent ? parent.left : undefined
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined

                    LoaderIcon {
                        anchors.centerIn: parent
                        width: filterBarBackground.s(16)
                        height: filterBarBackground.s(16)
                        accentColor: ThemeBackend.text
                        running: hostWin ? (hostWin.showSpinner && hostWin.showNotification) : false
                        morphSpeed: 1.2
                    }
                }
                Text {
                    id: notifTextDrawer; anchors.left: parent ? parent.left : undefined; anchors.leftMargin: (hostWin && hostWin.showSpinner) ? filterBarBackground.s(36) : filterBarBackground.s(12); anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    width: Math.min(implicitWidth, filterBarBackground.s(300) - anchors.leftMargin - filterBarBackground.s(12)); text: hostWin ? hostWin.currentNotification : ""; color: ThemeBackend.text; font.family: ThemeBackend.fontFamily; font.pixelSize: filterBarBackground.s(12); font.bold: true; elide: Text.ElideRight
                    opacity: (hostWin && hostWin.showNotification) ? 0.9 : 0.0; Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutQuart } }
                    Behavior on anchors.leftMargin { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                }
            }

            Rectangle {
                id: monitorDrawer; visible: filterBarBackground.monitorListModel ? filterBarBackground.monitorListModel.count > 1 : false; height: filterBarBackground.s(34)
                property real expandedWidth: filterBarBackground.s(34) + monitorListRow.implicitWidth + filterBarBackground.s(6)
                width: visible ? ((hostWin && hostWin.isMonitorSelectorOpen) ? expandedWidth : filterBarBackground.s(34)) : 0
                radius: ThemeBackend.borderRadius; clip: true; anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                color: (hostWin && hostWin.isMonitorSelectorOpen) ? ThemeBackend.surface2 : ThemeBackend.surface0
                border.color: (hostWin && hostWin.isMonitorSelectorOpen) ? ThemeBackend.text : ThemeBackend.surface1
                border.width: (hostWin && hostWin.isMonitorSelectorOpen) ? filterBarBackground.s(1.5) : 1
                Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 200 } }
                Behavior on border.color { ColorAnimation { duration: 200 } }

                CanvasIconButton {
                    id: monitorToggleBtn
                    size: filterBarBackground.s(34)
                    cornerRadius: filterBarBackground.s(10)
                    iconSize: filterBarBackground.s(14)
                    accentColor: "transparent"
                    textColor: (hostWin && hostWin.isMonitorSelectorOpen) ? ThemeBackend.text : ThemeBackend.subtext0
                    anchors.left: parent ? parent.left : undefined
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    paintCanvas: function(ctx, canvas) {
                        var s = filterBarBackground.s;
                        ctx.lineWidth = s(2);
                        ctx.strokeStyle = monitorToggleBtn.textColor;
                        ctx.lineJoin = "round";
                        ctx.lineCap = "round";
                        ctx.beginPath(); ctx.rect(s(1), s(2), s(12), s(8)); ctx.stroke();
                        ctx.beginPath(); ctx.moveTo(s(7), s(10)); ctx.lineTo(s(7), s(13)); ctx.moveTo(s(4), s(13)); ctx.lineTo(s(10), s(13)); ctx.stroke();
                    }
                    onClicked: {
                        if (hostWin && !hostWin.isApplying) {
                            hostWin.isMonitorSelectorOpen = !hostWin.isMonitorSelectorOpen;
                        }
                    }
                }

                Row {
                    id: monitorListRow; anchors.left: monitorToggleBtn.right; anchors.verticalCenter: parent ? parent.verticalCenter : undefined; spacing: filterBarBackground.s(6)
                    opacity: (hostWin && hostWin.isMonitorSelectorOpen) ? 1.0 : 0.0; Behavior on opacity { NumberAnimation { duration: 200 } }
                    Repeater {
                        model: filterBarBackground.monitorListModel
                        delegate: ClickButton {
                            height: filterBarBackground.s(26)
                            cornerRadius: filterBarBackground.s(6)
                            horizontalPadding: filterBarBackground.s(8)
                            buttonText: model.name
                            textFontSize: filterBarBackground.s(10)
                            accentColor: model.selected ? ThemeBackend.text : ThemeBackend.surface1
                            textColor: model.selected ? ThemeBackend.base : ThemeBackend.text
                            enabled: hostWin ? (hostWin.isMonitorSelectorOpen && !hostWin.isApplying) : false
                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined

                            onClicked: {
                                let mm = filterBarBackground.monitorListModel;
                                if (!mm) return;
                                if (model.selected) {
                                    let activeCount = 0;
                                    for (let i = 0; i < mm.count; i++) { if (mm.get(i).selected) activeCount++; }
                                    if (activeCount > 1) mm.setProperty(index, "selected", false);
                                } else {
                                    mm.setProperty(index, "selected", true);
                                }
                            }
                        }
                    }
                }
            }

            Repeater {
                model: hostWin ? hostWin.filterButtons : []
                delegate: Item {
                    objectName: "wallpaper-filter-" + modelData.name
                    width: (modelData.name === "Video" || modelData.name === "Anserin" || modelData.name === "All" || modelData.name === "Favorites") ? filterBarBackground.s(34) : (modelData.name === "History" ? filterBarBackground.s(34) + recentModeContainer.width : (modelData.hex === "" ? filterText.contentWidth + filterBarBackground.s(16) : filterBarBackground.s(34)))
                    height: filterBarBackground.s(34); anchors.verticalCenter: parent ? parent.verticalCenter : undefined

                    CanvasIconButton {
                        visible: modelData.name === "All"
                        anchors.fill: parent
                        size: filterBarBackground.s(34)
                        cornerRadius: filterBarBackground.s(10)
                        iconSize: filterBarBackground.s(14)
                        accentColor: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.surface2 : ThemeBackend.surface0
                        textColor: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.text : ThemeBackend.subtext0
                        action_highlight: hostWin ? (hostWin.currentFilter === modelData.name) : false
                        paintCanvas: function(ctx, canvas) {
                            var s = filterBarBackground.s;
                            ctx.fillStyle = textColor;
                            ctx.fillRect(0, 0, s(5), s(5));
                            ctx.fillRect(s(7), 0, s(5), s(5));
                            ctx.fillRect(0, s(7), s(5), s(5));
                            ctx.fillRect(s(7), s(7), s(5), s(5));
                        }
                        onClicked: { if (hostWin) hostWin.setFilter(modelData.name); }
                    }

                    CanvasIconButton {
                        visible: modelData.name === "Favorites"
                        anchors.fill: parent
                        size: filterBarBackground.s(34)
                        cornerRadius: filterBarBackground.s(10)
                        iconSize: filterBarBackground.s(14)
                        accentColor: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.surface2 : ThemeBackend.surface0
                        textColor: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.text : ThemeBackend.subtext0
                        action_highlight: hostWin ? (hostWin.currentFilter === modelData.name) : false
                        paintCanvas: function(ctx, canvas) {
                            var s = filterBarBackground.s;
                            ctx.fillStyle = textColor;
                            ctx.beginPath();
                            for (var i = 0; i < 10; i++) {
                                var r = i % 2 === 0 ? s(6.5) : s(2.8);
                                var a = -Math.PI / 2 + i * Math.PI / 5;
                                var x = s(6) + r * Math.cos(a);
                                var y = s(6.5) + r * Math.sin(a);
                                if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                            }
                            ctx.closePath();
                            ctx.fill();
                        }
                        onClicked: { if (hostWin) hostWin.setFilter(modelData.name); }
                    }

                    CanvasIconButton {
                        visible: modelData.name === "History"
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: filterBarBackground.s(34)
                        height: filterBarBackground.s(34)
                        size: filterBarBackground.s(34)
                        cornerRadius: filterBarBackground.s(10)
                        iconSize: filterBarBackground.s(14)
                        accentColor: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.surface2 : ThemeBackend.surface0
                        textColor: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.text : ThemeBackend.subtext0
                        action_highlight: hostWin ? (hostWin.currentFilter === modelData.name) : false
                        paintCanvas: function(ctx, canvas) {
                            var s = filterBarBackground.s;
                            ctx.strokeStyle = textColor;
                            ctx.lineWidth = s(1.5);
                            ctx.lineCap = "round";
                            ctx.beginPath();
                            ctx.arc(s(6), s(6), s(4.5), 0, Math.PI * 2);
                            ctx.stroke();
                            ctx.beginPath();
                            ctx.moveTo(s(6), s(3));
                            ctx.lineTo(s(6), s(6));
                            ctx.lineTo(s(8.5), s(6));
                            ctx.stroke();
                        }
                        onClicked: { if (hostWin) hostWin.setFilter(modelData.name); }
                    }

                    Item {
                        id: recentModeContainer
                        property bool shouldShow: modelData.name === "History" && hostWin && hostWin.currentFilter === "History"
                        width: shouldShow ? filterBarBackground.s(8) + recentModeSwitch.width : 0
                        height: filterBarBackground.s(34)
                        clip: true
                        visible: width > 0.1
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

                        Switch {
                            id: recentModeSwitch
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: implicitWidth
                            height: filterBarBackground.s(34)
                            opacity: recentModeContainer.shouldShow ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                            options: [I18n.t("wallpaper.notifications.history"), I18n.t("wallpaper.notifications.recently_added")]
                            currentIndex: (hostWin && hostWin.recentMode === "added") ? 1 : 0
                            enabled: hostWin ? !hostWin.isApplying : false
                            cornerRadius: ThemeBackend.borderRadius
                            fontPixelSize: filterBarBackground.s(12)
                            baseColor: ThemeBackend.surface0
                            accentColor: ThemeBackend.mauve
                            textColor: ThemeBackend.subtext0
                            activeTextColor: ThemeBackend.crust
                            onValueChanged: function(index, value) {
                                if (hostWin) hostWin.recentMode = index === 1 ? "added" : "applied";
                            }
                        }
                    }

                    CanvasIconButton {
                        visible: modelData.name === "Video"
                        anchors.fill: parent
                        size: filterBarBackground.s(34)
                        cornerRadius: filterBarBackground.s(10)
                        iconSize: filterBarBackground.s(12)
                        accentColor: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.surface2 : ThemeBackend.surface0
                        textColor: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.text : ThemeBackend.subtext0
                        action_highlight: hostWin ? (hostWin.currentFilter === modelData.name) : false
                        paintCanvas: function(ctx, canvas) {
                            var s = filterBarBackground.s;
                            ctx.fillStyle = textColor;
                            ctx.beginPath();
                            ctx.moveTo(0, 0);
                            ctx.lineTo(s(10), s(6));
                            ctx.lineTo(0, s(12));
                            ctx.closePath();
                            ctx.fill();
                        }
                        onClicked: { if (hostWin) hostWin.setFilter(modelData.name); }
                    }

                    CanvasIconButton {
                        visible: modelData.name === "Anserin"
                        anchors.fill: parent
                        size: filterBarBackground.s(34)
                        cornerRadius: filterBarBackground.s(10)
                        iconSize: filterBarBackground.s(14)
                        accentColor: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.surface2 : ThemeBackend.surface0
                        textColor: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.text : ThemeBackend.subtext0
                        action_highlight: hostWin ? (hostWin.currentFilter === modelData.name) : false
                        paintCanvas: function(ctx, canvas) {
                            var s = filterBarBackground.s;
                            var c = s(7);
                            var r = s(6.4);
                            ctx.fillStyle = textColor;
                            ctx.beginPath();
                            ctx.moveTo(c, c - r);
                            ctx.quadraticCurveTo(c, c, c + r, c);
                            ctx.quadraticCurveTo(c, c, c, c + r);
                            ctx.quadraticCurveTo(c, c, c - r, c);
                            ctx.quadraticCurveTo(c, c, c, c - r);
                            ctx.closePath();
                            ctx.fill();
                        }
                        onClicked: { if (hostWin) hostWin.setFilter(modelData.name); }
                    }

                    Rectangle {
                        visible: modelData.hex === "" && modelData.name !== "Video" && modelData.name !== "Anserin" && modelData.name !== "All" && modelData.name !== "Favorites" && modelData.name !== "History"
                        anchors.fill: parent
                        radius: ThemeBackend.borderRadius
                        color: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.surface2 : (filterMouse.containsMouse ? ThemeBackend.surface1 : ThemeBackend.surface0)
                        border.color: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.text : ThemeBackend.surface1
                        border.width: (hostWin && hostWin.currentFilter === modelData.name) ? filterBarBackground.s(1.5) : 1
                        scale: (hostWin && hostWin.currentFilter === modelData.name) ? 1.05 : (filterMouse.containsMouse ? 1.03 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutQuint } }
                        Behavior on border.color { ColorAnimation { duration: 200 } }
                        Behavior on color { ColorAnimation { duration: 200 } }

                        Text {
                            id: filterText
                            text: modelData.label
                            anchors.centerIn: parent
                            color: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.text : ThemeBackend.subtext0
                            font.family: ThemeBackend.fontFamily
                            font.pixelSize: filterBarBackground.s(12)
                            font.bold: hostWin ? (hostWin.currentFilter === modelData.name) : false
                            Behavior on color { ColorAnimation { duration: 200 } }
                        }

                        MouseArea {
                            id: filterMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: hostWin ? !hostWin.isApplying : false
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { if (hostWin) hostWin.setFilter(modelData.name); }
                        }
                    }

                    Rectangle {
                        visible: modelData.hex !== ""
                        anchors.fill: parent
                        radius: ThemeBackend.borderRadius
                        color: modelData.hex
                        border.color: (hostWin && hostWin.currentFilter === modelData.name) ? ThemeBackend.text : ThemeBackend.surface1
                        border.width: (hostWin && hostWin.currentFilter === modelData.name) ? filterBarBackground.s(1.5) : 1
                        scale: (hostWin && hostWin.currentFilter === modelData.name) ? 1.05 : (colorMouse.containsMouse ? 1.03 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutQuint } }
                        Behavior on border.color { ColorAnimation { duration: 200 } }

                        MouseArea {
                            id: colorMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: hostWin ? !hostWin.isApplying : false
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { if (hostWin) hostWin.setFilter(modelData.name); }
                        }
                    }
                }
            }

            Item {
                id: searchControlContainer
                property bool shouldShow: hostWin && hostWin.currentFilter === "Search" && hostWin.hasSearched
                width: shouldShow ? filterBarBackground.s(34) : 0
                height: filterBarBackground.s(34)
                clip: true
                visible: width > 0.1
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

                CanvasIconButton {
                    id: searchControlBtn
                    anchors.centerIn: parent
                    size: filterBarBackground.s(34)
                    cornerRadius: filterBarBackground.s(10)
                    iconSize: filterBarBackground.s(34)
                    accentColor: (hostWin && hostWin.isSearchPaused) ? ThemeBackend.surface2 : ThemeBackend.surface0
                    textColor: (hostWin && hostWin.isSearchPaused) ? ThemeBackend.text : ThemeBackend.subtext0
                    action_highlight: hostWin ? hostWin.isSearchPaused : false
                    paintCanvas: function(ctx, canvas) {
                        var s = filterBarBackground.s;
                        ctx.fillStyle = searchControlBtn.textColor;
                        if (!hostWin || !hostWin.isSearchPaused) {
                            ctx.fillRect(s(12), s(11), s(3), s(12));
                            ctx.fillRect(s(19), s(11), s(3), s(12));
                        } else {
                            ctx.beginPath();
                            ctx.moveTo(s(13), s(10));
                            ctx.lineTo(s(24), s(17));
                            ctx.lineTo(s(13), s(24));
                            ctx.closePath();
                            ctx.fill();
                        }
                    }
                    onClicked: {
                        if (hostWin && !hostWin.isApplying) {
                            hostWin.isSearchPaused = !hostWin.isSearchPaused;
                        }
                    }
                }
            }

            Item {
                id: searchContainer
                property bool isSearchOpen: hostWin ? (hostWin.currentFilter === "Search") : false
                onWidthChanged: if (isSearchOpen) filterScroll.contentX = Math.max(0, filterScroll.contentWidth - filterScroll.width)
                property real openWidth: filterBarBackground.s(34) + filterBarBackground.s(6) + filterBarBackground.s(220) + filterBarBackground.s(6) + filterBarBackground.s(34)
                property real closedWidth: filterBarBackground.s(34)
                width: isSearchOpen ? openWidth : closedWidth
                height: filterBarBackground.s(34)
                clip: true
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

                CanvasIconButton {
                    id: searchToggleBtn
                    objectName: "wallpaper-search-toggle"
                    size: filterBarBackground.s(34)
                    cornerRadius: filterBarBackground.s(10)
                    iconSize: filterBarBackground.s(14)
                    accentColor: searchContainer.isSearchOpen ? ThemeBackend.surface2 : ThemeBackend.surface0
                    textColor: searchContainer.isSearchOpen ? ThemeBackend.text : ThemeBackend.subtext0
                    action_highlight: searchContainer.isSearchOpen
                    paintCanvas: function(ctx, canvas) {
                        var s = filterBarBackground.s;
                        ctx.lineWidth = s(1.5);
                        ctx.lineCap = "round";
                        ctx.strokeStyle = searchToggleBtn.textColor;
                        ctx.beginPath();
                        ctx.arc(s(5.5), s(5.5), s(3.5), 0, Math.PI * 2);
                        ctx.stroke();
                        ctx.beginPath();
                        ctx.moveTo(s(8), s(8));
                        ctx.lineTo(s(12.5), s(12.5));
                        ctx.stroke();
                    }
                    onClicked: {
                        if (!hostWin) return;
                        if (hostWin.currentFilter === "Search") {
                            hostWin.setFilter("All");
                        } else {
                            hostWin.setFilter("Search");
                        }
                    }
                }

                Input {
                    id: searchInput
                    objectName: "wallpaper-search-input"
                    anchors.left: searchToggleBtn.right
                    anchors.leftMargin: filterBarBackground.s(6)
                    anchors.verticalCenter: parent.verticalCenter
                    width: filterBarBackground.s(220)
                    implicitWidth: filterBarBackground.s(220)
                    implicitHeight: filterBarBackground.s(34)
                    height: filterBarBackground.s(34)
                    opacity: searchContainer.isSearchOpen ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    cornerRadius: ThemeBackend.borderRadius
                    baseColor: Qt.rgba(ThemeBackend.surface0.r, ThemeBackend.surface0.g, ThemeBackend.surface0.b, 0.85)
                    borderColor: ThemeBackend.text
                    textColor: ThemeBackend.text
                    subTextColor: ThemeBackend.subtext0
                    accentColor: ThemeBackend.text
                    fontFamily: ThemeBackend.fontFamily
                    fontPixelSize: filterBarBackground.s(12)
                    placeholderText: I18n.t("wallpaper.notifications.type_to_search")
                    showClearButton: true

                    onTextEdited: function(newText) {
                        if (hostWin) hostWin.hasSearched = false;
                        if (filterBarBackground.searchStateObj) {
                            filterBarBackground.searchStateObj.searched = false;
                            filterBarBackground.searchStateObj.save();
                        }
                    }

                    onAccepted: function(finalText) {
                        searchInput.focus = false;
                        if (hostWin) {
                            hostWin.triggerOnlineSearch();
                            hostWin.activeView.forceActiveFocus();
                        }
                    }
                }

                CanvasIconButton {
                    id: submitBtn
                    anchors.left: searchInput.right
                    anchors.leftMargin: filterBarBackground.s(6)
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: searchContainer.isSearchOpen ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    size: filterBarBackground.s(34)
                    cornerRadius: ThemeBackend.borderRadius
                    iconSize: filterBarBackground.s(34)
                    accentColor: ThemeBackend.surface1
                    textColor: ThemeBackend.text
                    paintCanvas: function(ctx, canvas) {
                        var s = filterBarBackground.s;
                        ctx.lineWidth = s(1.5);
                        ctx.lineCap = "round";
                        ctx.lineJoin = "round";
                        ctx.strokeStyle = submitBtn.textColor;
                        ctx.beginPath();
                        ctx.moveTo(s(12), s(17));
                        ctx.lineTo(s(22), s(17));
                        ctx.moveTo(s(18), s(13));
                        ctx.lineTo(s(22), s(17));
                        ctx.lineTo(s(18), s(21));
                        ctx.stroke();
                    }
                    onClicked: {
                        if (hostWin && !hostWin.isApplying) {
                            searchInput.focus = false;
                            hostWin.triggerOnlineSearch();
                            hostWin.activeView.forceActiveFocus();
                        }
                    }
                }
            }
        }
    }
}
