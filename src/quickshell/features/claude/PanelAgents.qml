import QtQuick
import Quickshell.Io

// Which agent the Agents panel (ClaudeExperience = `stage`) shows, and the switch between them.
// - agent: "claude" | "antigravity"; the last one shown opens next time (~/.local/state/anserin/agents-panel.json)
// - claudeUsed / agUsed: an agent's session starts the first time it shows, then keeps running behind the other
// - switchTo(): a still of the card stays under the new agent's open wave (switchP 0 → 1), in the new agent's colour
Item {
    id: agents
    visible: false
    required property var stage

    property string agent: "claude"
    property bool skipIntro: false
    property bool claudeUsed: false
    property bool agUsed: false
    property bool agentsOpen: false          // the AGENTS card, the same in both Studios
    property bool switching: false
    property real switchP: 0
    property string switchTarget: ""
    property string queuedAgent: ""          // asked for while the dome unfolds: switched to once it is open

    onAgentChanged: { if (agent === "antigravity") agUsed = true; else claudeUsed = true; }

    FileView { id: agentsFile; path: agents.stage.store.home + "/.local/state/anserin/agents-panel.json"; blockLoading: true; printErrors: false }
    function startAgent() {
        let data = {};
        try { data = JSON.parse(agentsFile.text()); } catch (e) {}
        let a = stage.requestedAgent || data.agent;
        agent = a === "antigravity" ? "antigravity" : "claude";
        skipIntro = data.skipIntro === true;
        if (agent === "claude") claudeUsed = true; else agUsed = true;
        if (stage.requestedAgent) saveAgent();
    }
    function saveAgent() { agentsFile.setText(JSON.stringify({ agent: agent, skipIntro: skipIntro }) + "\n"); }
    function setSkipIntro(v) { if (skipIntro === v) return; skipIntro = v; saveAgent(); }

    function switchTo(id) {
        if (stage.unfolding && id !== agent) { queuedAgent = id; return; }
        if (id === agent || (id !== "claude" && id !== "antigravity") || switching || stage.folded || stage.boxP < 0.999
            || stage.busy) return;
        stage.skipAgIntro();
        switchTarget = id;
        switchP = 0;
        switching = true;                    // the still is taken this frame (the old agent)
        switchDelay.restart();
    }
    // the dome finished unfolding: a switch asked for meanwhile happens now
    function unfolded() {
        if (queuedAgent === "") return;
        const q = queuedAgent;
        queuedAgent = "";
        Qt.callLater(() => agents.switchTo(q));
    }
    function stop() { switchFlow.stop(); switchDelay.stop(); switching = false; queuedAgent = ""; }

    Timer {
        id: switchDelay
        interval: 50
        onTriggered: { agents.agent = agents.switchTarget; agents.stage.inStudio = true; agents.saveAgent(); switchFlow.restart(); }
    }
    SequentialAnimation {
        id: switchFlow
        ScriptAction { script: agents.stage.sfxRequested("claude/wave.wav", 0.36) }
        NumberAnimation { target: agents; property: "switchP"; from: 0; to: 1; duration: 520; easing.type: Easing.Linear }
        ScriptAction { script: agents.switching = false }
    }
}
