import QtQuick
import QtQuick.Layouts
import "../../../"
import "../../../ui/expressive"
import "."

// Minimal Music style ("minimal"): drawn at the Music page's design size (625 x 565) and scaled by MusicPopup
// (`host`), like Smart. Top: MinimalMusicHero; bottom: a console card with Lyrics | Equalizer | Audio behind a
// stretchy pill. Edit module → Music: Minimal sets Background (Orbs / Plain), Visualizer, Wave and Opens on.
Item {
    id: stage

    required property Item host
    property real renderScale: 1
    property real pageScale: 1
    readonly property bool frameless: Boolean(host && host.frameless)

    width: 625
    height: 565

    MinimalMusicState {
        id: musicState
        host: stage.host
        active: stage.visible && Boolean(stage.host && stage.host.active)
    }

    Rectangle {
        id: card
        anchors.fill: parent
        readonly property var st: musicState
        color: stage.frameless ? "transparent" : st.cPageBg

        MinimalMusicBackdrop {
            anchors.fill: parent
            visible: !stage.frameless
            st: card.st
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ── TOP HERO DECK (252px) ──
            MinimalMusicHero {
                Layout.fillWidth: true
                Layout.preferredHeight: 252
                st: card.st
                onOpenAudioTab: {
                    if (card.st) {
                        card.st.currentTab = 2;
                        Sounds.playSfx("reusables/clickbutton/click.wav");
                    }
                }
            }

            // ── BOTTOM INTERACTIVE CONSOLE CARD (fills remaining 313px) ──
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.bottomMargin: 14
                    anchors.topMargin: 2
                    radius: 20
                    color: card.st ? card.st.cCardBg : ThemeBackend.surface0
                    border.width: 1
                    border.color: card.st ? card.st.cBorder : ThemeBackend.surface2

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        // Console Header: Stretchy Spring Segmented Pill + Contextual Right Action
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            spacing: 8

                            // Stretchy Expressive Segmented Pill (mirrors ExSegmented physics, theme-override aware)
                            Rectangle {
                                id: segPill
                                Layout.preferredHeight: 34
                                Layout.preferredWidth: segRow.implicitWidth + 8
                                radius: 17
                                color: card.st ? card.st.cMantle : ThemeBackend.mantle
                                border.width: 1
                                border.color: card.st ? card.st.cBorder : ThemeBackend.surface2

                                readonly property int cur: card.st ? card.st.currentTab : 0
                                // re-read once the tabs exist: itemAt() is not tracked, and the Repeater fills in after this binding
                                property int tabsAdded: 0
                                readonly property Item curItem: tabsAdded > cur && cur >= 0 ? segRep.itemAt(cur) : null
                                property int prevIdx: 0
                                property bool movingRight: true
                                onCurChanged: {
                                    if (cur !== prevIdx) {
                                        movingRight = cur > prevIdx;
                                        prevIdx = cur;
                                        eqDeck.presetMenuOpen = false;
                                    }
                                }

                                ExSpring { id: segL; token: segPill.movingRight ? "spatialDefault" : "spatialFast"; eps: 0.1; target: segPill.curItem ? segPill.curItem.x : 0 }
                                ExSpring { id: segR; token: segPill.movingRight ? "spatialFast" : "spatialDefault"; eps: 0.1; target: segPill.curItem ? segPill.curItem.x + segPill.curItem.width : 0 }

                                Rectangle {
                                    visible: segPill.curItem !== null
                                    readonly property real a: Math.min(segL.value, segR.value)
                                    readonly property real b: Math.max(segL.value, segR.value)
                                    x: 4 + Math.min(a, b - 24)
                                    y: 4
                                    width: Math.max(24, b - a)
                                    height: parent.height - 8
                                    radius: height * 0.5
                                    color: card.st ? card.st.cAccent : ThemeBackend.mauve
                                }

                                Row {
                                    id: segRow
                                    x: 4; y: 4
                                    height: parent.height - 8
                                    Repeater {
                                        id: segRep
                                        onItemAdded: segPill.tabsAdded++
                                        model: [
                                            { icon: "󰲸", label: "Lyrics" },
                                            { icon: "󰺢", label: "Equalizer" },
                                            { icon: "󰓃", label: "Audio" }
                                        ]
                                        Item {
                                            required property var modelData
                                            required property int index
                                            readonly property bool on: segPill.cur === index
                                            width: tabLbl.implicitWidth + 22
                                            height: segRow.height

                                            Row {
                                                id: tabLbl
                                                anchors.centerIn: parent
                                                spacing: 5
                                                Text {
                                                    text: modelData.icon
                                                    font.family: ThemeBackend.iconFont
                                                    font.pixelSize: 13
                                                    color: on
                                                        ? (card.st ? card.st.cOnAccent : ThemeBackend.crust)
                                                        : (card.st ? card.st.cSubtext : ThemeBackend.subtext0)
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                                Text {
                                                    text: modelData.label
                                                    font.family: ThemeBackend.fontFamily
                                                    font.pixelSize: 12
                                                    font.weight: on ? Font.Bold : Font.Medium
                                                    color: on
                                                        ? (card.st ? card.st.cOnAccent : ThemeBackend.crust)
                                                        : (card.st ? card.st.cSubtext : ThemeBackend.subtext0)
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (card.st && card.st.currentTab !== index) {
                                                        Sounds.playSfx("reusables/clickbutton/click.wav");
                                                        card.st.currentTab = index;
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Contextual Action: Lyrics -> Select local .lrc file
                            Rectangle {
                                visible: card.st && card.st.currentTab === 0
                                Layout.preferredHeight: 30
                                Layout.preferredWidth: lrcBtnRow.implicitWidth + 20
                                radius: lrcBtnMa.pressed ? 9 : 15
                                Behavior on radius { SpringAnimation { spring: ExMotion.qtSpring("spatialFast"); damping: ExMotion.qtDamping("spatialFast") } }
                                color: lrcBtnMa.containsMouse
                                    ? (card.st ? card.st.cSurface1 : ThemeBackend.surface1)
                                    : (card.st ? card.st.cMantle : ThemeBackend.mantle)
                                border.width: 1
                                border.color: card.st ? card.st.cBorder : ThemeBackend.surface2

                                Row {
                                    id: lrcBtnRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text { text: "󰈔"; font.family: ThemeBackend.iconFont; font.pixelSize: 13; color: card.st ? card.st.cAccent : ThemeBackend.mauve; anchors.verticalCenter: parent.verticalCenter }
                                    Text { text: "Select file"; font.family: ThemeBackend.fontFamily; font.pixelSize: 11; font.weight: Font.Medium; color: card.st ? card.st.cText : ThemeBackend.text; anchors.verticalCenter: parent.verticalCenter }
                                }
                                MouseArea {
                                    id: lrcBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Sounds.playSfx("reusables/clickbutton/click.wav");
                                        card.st.pickLyricsFile();
                                    }
                                }
                            }

                            // Contextual Actions: Equalizer -> Preset Pill + Save/Saved Pill
                            Row {
                                visible: card.st && card.st.currentTab === 1
                                spacing: 6

                                Rectangle {
                                    height: 30
                                    width: presetLblRow.implicitWidth + 22
                                    radius: 15
                                    color: eqDeck.presetMenuOpen
                                        ? (card.st ? card.st.cAccentSoft : ThemeBackend.surface2)
                                        : (pPillMa.containsMouse ? (card.st ? card.st.cSurface1 : ThemeBackend.surface1) : (card.st ? card.st.cMantle : ThemeBackend.mantle))
                                    border.width: 1
                                    border.color: eqDeck.presetMenuOpen
                                        ? (card.st ? card.st.cAccent : ThemeBackend.mauve)
                                        : (card.st ? card.st.cBorder : ThemeBackend.surface2)

                                    Row {
                                        id: presetLblRow
                                        anchors.centerIn: parent
                                        spacing: 5
                                        Text {
                                            text: card.st ? card.st.eq.presetName : "Flat"
                                            font.family: ThemeBackend.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            color: card.st ? card.st.cText : ThemeBackend.text
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: eqDeck.presetMenuOpen ? "󰅃" : "󰅀"
                                            font.family: ThemeBackend.iconFont
                                            font.pixelSize: 13
                                            color: card.st ? card.st.cSubtext : ThemeBackend.subtext0
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                    MouseArea {
                                        id: pPillMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            eqDeck.presetMenuOpen = !eqDeck.presetMenuOpen;
                                            Sounds.playSfx("reusables/clickbutton/click.wav");
                                        }
                                        onWheel: (w) => {
                                            if (card.st) card.st.eq.pickPreset(card.st.eq.presetIdx + (w.angleDelta.y > 0 ? -1 : 1));
                                            w.accepted = true;
                                        }
                                    }
                                }

                                Rectangle {
                                    height: 30
                                    width: saveRow.implicitWidth + 20
                                    radius: saveMa.pressed ? 9 : 15
                                    Behavior on radius { SpringAnimation { spring: ExMotion.qtSpring("spatialFast"); damping: ExMotion.qtDamping("spatialFast") } }
                                    readonly property bool pending: Boolean(card.st && card.st.eq.pending)
                                    color: pending
                                        ? (card.st ? card.st.cAccent : ThemeBackend.mauve)
                                        : (card.st ? card.st.cMantle : ThemeBackend.mantle)
                                    border.width: pending ? 0 : 1
                                    border.color: card.st ? card.st.cBorder : ThemeBackend.surface2
                                    opacity: pending ? 1.0 : 0.72

                                    Row {
                                        id: saveRow
                                        anchors.centerIn: parent
                                        spacing: 5
                                        Text {
                                            text: parent.parent.pending ? "󰆓" : "󰄬"
                                            font.family: ThemeBackend.iconFont
                                            font.pixelSize: 13
                                            color: parent.parent.pending
                                                ? (card.st ? card.st.cOnAccent : ThemeBackend.crust)
                                                : (card.st ? card.st.cSubtext : ThemeBackend.subtext0)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: parent.parent.pending ? "Save" : "Saved"
                                            font.family: ThemeBackend.fontFamily
                                            font.pixelSize: 11
                                            font.weight: parent.parent.pending ? Font.Bold : Font.Medium
                                            color: parent.parent.pending
                                                ? (card.st ? card.st.cOnAccent : ThemeBackend.crust)
                                                : (card.st ? card.st.cSubtext : ThemeBackend.subtext0)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                    MouseArea {
                                        id: saveMa
                                        anchors.fill: parent
                                        enabled: parent.pending
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: if (card.st) card.st.eq.save()
                                    }
                                }
                            }

                            // Contextual Action: Audio -> Output count badge
                            Text {
                                visible: card.st && card.st.currentTab === 2
                                text: (Audio.outputs ? Audio.outputs.length : 0) + " outputs"
                                font.family: ThemeBackend.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: card.st ? card.st.cMuted : ThemeBackend.subtext1
                            }
                        }

                        // 3-Page Horizontal Spring Viewport
                        Item {
                            id: pagesClip
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true

                            property real slideX: -(card.st ? card.st.currentTab : 0) * width
                            Behavior on slideX { SpringAnimation { spring: ExMotion.qtSpring("spatialDefault"); damping: ExMotion.qtDamping("spatialDefault") } }

                            Row {
                                x: pagesClip.slideX
                                height: pagesClip.height

                                MinimalMusicLyrics {
                                    width: pagesClip.width
                                    height: pagesClip.height
                                    st: card.st
                                }

                                MinimalMusicEqDeck {
                                    id: eqDeck
                                    width: pagesClip.width
                                    height: pagesClip.height
                                    st: card.st
                                }

                                MinimalMusicAudio {
                                    width: pagesClip.width
                                    height: pagesClip.height
                                    st: card.st
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
