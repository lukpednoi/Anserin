pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "StudioTheme.js" as Th

// Right Rail of ClaudeStudioView, in the Antigravity panel's card style (a box per topic, plain white title,
// thin bars), in Claude's colours:
// - Usage: current session + current week plan limits (hidden until Claude's first answer)
// - Model: Model & Effort slide-down rows (StudioModelEffortAccordion)
// - Context: context window used, one bar (used | free | autocompact buffer)
// - Sessions: recent rooms with one Resume, filling the rest of the rail (StudioSessionsPane, the panel's own)
Rectangle {
    id: rail
    property string agent: "claude"         // "claude" | "antigravity": colours and names (StudioTheme.js)

    property bool agentRunning: false
    property var modelOptions: []
    property var effortOptions: []
    property int modelIndex: 0
    property int effortIndex: 2
    property string modelLabel: ""
    property string effortLabel: ""

    // plan limits come from the session's statusLine once Claude has answered; rows stay hidden until then
    property bool sessionLimitKnown: false
    property bool weekLimitKnown: false
    // recent rooms (StudioSessionsPane) — the store's list and the room that is running now
    property var store: null              // ClaudeStore / AgStore
    property string activeSessionId: ""
    property var recentSessions: []
    readonly property int recentCount: recentSessions ? recentSessions.length : 0
    property real sessionUsedPct: 0.00
    property string sessionResetText: "Resets 8:29am (Asia/Bangkok)"
    property real weekUsedPct: 0.99
    property string weekResetText: "Resets Nov 20, 9:59pm (Asia/Bangkok)"
    property real contextUsedPct: 0.03
    property real contextBufferPct: 0.033
    property string contextSummaryText: "28.4k / 1m tokens"
    property string contextFreeText: "938.6k free, 33k autocompact"

    // agents whose plan limits come as a list (AgStore.usageRows: [{ name, pct, low, value, reset }]) instead of
    // session + week
    property var usageRows: null
    property bool usageKnown: false
    property bool showContext: true
    // AGENTS card: every agent of the panel; the open one is marked, another one is picked to switch
    property var agents: []                 // [{ id, name, running, attention, started }]
    property bool agentsOpen: false

    // the cards the Antigravity intro draws as wireframe boxes
    function cardItems() { return [usageCard, modelCard, sessionsCard]; }

    signal modelPicked(int index)
    signal effortPicked(int index)
    signal sessionResumed(var sessionObj)
    signal agentsOpenToggled()
    signal agentPicked(string agentId)

    radius: 16
    color: Th.c(rail.agent, "#151210")
    border.color: Th.c(rail.agent, "#24FFFFFF")
    border.width: 1
    clip: true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        // ---- Usage ----
        Rectangle {
            id: usageCard
            Layout.fillWidth: true
            radius: 10
            color: Th.c(rail.agent, "#0F0C0B")
            border.width: 1
            border.color: Th.c(rail.agent, "#22FFFFFF")
            Layout.preferredHeight: usageCol.implicitHeight + 28
            ColumnLayout {
                id: usageCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14; leftMargin: 16; rightMargin: 16 }
                spacing: 10
                Text { text: "Usage"; font.family: "Google Sans"; font.pixelSize: 15; font.weight: Font.Medium; color: Th.c(rail.agent, "#FAF4EC") }
                Text {
                    visible: rail.usageRows !== null ? !rail.usageKnown : (!rail.sessionLimitKnown && !rail.weekLimitKnown)
                    Layout.fillWidth: true
                    text: "Plan limits show up after " + Th.name(rail.agent) + "'s first answer"
                    font.family: "Google Sans"
                    font.pixelSize: 11
                    color: Th.c(rail.agent, "#8E8379")
                    wrapMode: Text.WordWrap
                }
                Repeater {
                    model: rail.usageRows !== null
                        ? rail.usageRows
                        : [
                            { show: rail.sessionLimitKnown, name: "Current session", pct: rail.sessionUsedPct, reset: rail.sessionResetText },
                            { show: rail.weekLimitKnown, name: "Current week", pct: rail.weekUsedPct, reset: rail.weekResetText }
                        ].map(r => Object.assign(r, { low: r.pct >= 0.85, value: Math.round(r.pct * 100) + "% used" }))
                    delegate: ColumnLayout {
                        id: limitRow
                        required property var modelData
                        visible: modelData.show !== false
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: limitRow.modelData.name + "   " + limitRow.modelData.value
                            font.family: "Google Sans"
                            font.pixelSize: 11
                            color: Th.c(rail.agent, "#B8ADA2")
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 4
                            radius: 2
                            color: Th.c(rail.agent, "#2A2421")
                            Rectangle {
                                width: Math.round(parent.width * Math.max(0, Math.min(1, limitRow.modelData.pct)))
                                height: parent.height
                                radius: 2
                                color: limitRow.modelData.low ? Th.c(rail.agent, "#FF6B5E") : Th.c(rail.agent, "#E2774A")
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: limitRow.modelData.reset
                            font.family: "Google Sans"
                            font.pixelSize: 10
                            color: Th.c(rail.agent, "#7E746B")
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }

        // ---- Model ----
        Rectangle {
            id: modelCard
            Layout.fillWidth: true
            radius: 10
            color: Th.c(rail.agent, "#0F0C0B")
            border.width: 1
            border.color: Th.c(rail.agent, "#22FFFFFF")
            Layout.preferredHeight: modelCol.implicitHeight + 26
            ColumnLayout {
                id: modelCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14; leftMargin: 10; rightMargin: 10 }
                spacing: 6
                Text { text: "Model"; font.family: "Google Sans"; font.pixelSize: 15; font.weight: Font.Medium; color: Th.c(rail.agent, "#FAF4EC"); Layout.leftMargin: 6 }
                StudioModelEffortAccordion {
                    agent: rail.agent
                    Layout.fillWidth: true
                    modelOptions: rail.modelOptions
                    effortOptions: rail.effortOptions
                    modelIndex: rail.modelIndex
                    effortIndex: rail.effortIndex
                    modelLabel: rail.modelLabel
                    effortLabel: rail.effortLabel
                    onModelPicked: function(idx) { rail.modelPicked(idx) }
                    onEffortPicked: function(idx) { rail.effortPicked(idx) }
                }
            }
        }

        // ---- Context ----
        Rectangle {
            visible: rail.showContext
            Layout.fillWidth: true
            radius: 10
            color: Th.c(rail.agent, "#0F0C0B")
            border.width: 1
            border.color: Th.c(rail.agent, "#22FFFFFF")
            Layout.preferredHeight: ctxCol.implicitHeight + 28
            ColumnLayout {
                id: ctxCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14; leftMargin: 16; rightMargin: 16 }
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Context"; font.family: "Google Sans"; font.pixelSize: 15; font.weight: Font.Medium; color: Th.c(rail.agent, "#FAF4EC") }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: Math.round(rail.contextUsedPct * 100) + "%"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        color: Th.c(rail.agent, "#FFAA7A")
                    }
                }
                Text {
                    text: rail.contextSummaryText
                    font.family: "Google Sans"
                    font.pixelSize: 13
                    color: Th.c(rail.agent, "#E8DFD5")
                }
                // used | free | autocompact buffer
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 4
                    radius: 2
                    color: Th.c(rail.agent, "#2A2421")
                    clip: true
                    Rectangle {
                        width: rail.contextUsedPct > 0 ? Math.max(4, Math.round(parent.width * rail.contextUsedPct)) : 0
                        height: parent.height
                        radius: 2
                        color: Th.c(rail.agent, "#E2774A")
                    }
                    Rectangle {
                        visible: rail.contextBufferPct > 0
                        anchors.right: parent.right
                        width: Math.max(4, Math.round(parent.width * rail.contextBufferPct))
                        height: parent.height
                        radius: 2
                        color: Th.c(rail.agent, "#5E554E")
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: rail.contextFreeText
                    font.family: "Google Sans"
                    font.pixelSize: 10
                    color: Th.c(rail.agent, "#7E746B")
                    elide: Text.ElideRight
                }
            }
        }

        // ---- Sessions: recent rooms to resume (the same pane the left rail used to hold) ----
        Rectangle {
            id: sessionsCard
            Layout.fillWidth: true
            radius: 10
            color: Th.c(rail.agent, "#0F0C0B")
            border.width: 1
            border.color: Th.c(rail.agent, "#22FFFFFF")
            Layout.fillHeight: true
            Layout.minimumHeight: 132
            clip: true
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Sessions"; font.family: "Google Sans"; font.pixelSize: 15; font.weight: Font.Medium; color: Th.c(rail.agent, "#FAF4EC") }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: rail.recentCount ? rail.recentCount + " recent" : ""
                        font.family: "Google Sans"
                        font.pixelSize: 11
                        color: Th.c(rail.agent, "#8E8379")
                    }
                }
                Text {
                    visible: rail.recentCount === 0
                    Layout.fillWidth: true
                    text: Th.name(rail.agent) + "'s recent rooms show up here"
                    font.family: "Google Sans"
                    font.pixelSize: 12
                    color: Th.c(rail.agent, "#8E8379")
                    wrapMode: Text.WordWrap
                }
                StudioSessionsPane {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: rail.recentCount > 0
                    agent: rail.agent
                    store: rail.store
                    showHeading: false
                    activeSessionId: rail.activeSessionId
                    onSessionResumed: function(s) { rail.sessionResumed(s) }
                }
            }
        }

        // ---- AGENTS: switch the panel to another agent (opens upward over Sessions; folds back down) ----
        StudioAgentsCard {
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            agent: rail.agent
            agents: rail.agents
            open: rail.agentsOpen
            onToggled: rail.agentsOpenToggled()
            onPicked: function(id) { rail.agentPicked(id) }
        }
    }
}
