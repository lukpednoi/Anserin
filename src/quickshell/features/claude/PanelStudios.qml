import QtQuick

// Under the welcome in the Agents panel's card: each agent's Studio, or its sign-in.
// A Studio is heavy, so it is made piece by piece while the opening animation plays; one that has to be on screen
// before it is ready is finished at once.
Item {
    id: studios
    required property var stage              // ClaudeExperience
    required property var claudeStore
    required property var agStore
    property var agPlayer: null              // AgIntroPlayer, over Antigravity's Studio until it reveals it
    readonly property var claudeView: claudeStudio.item
    readonly property var agView: agStudio.item

    signal closeRequested()

    visible: stage.studioP > 0.14
    opacity: Math.min(1, Math.max(0, (stage.studioP - 0.16) / 0.72)) * (1 - stage.studioFoldOut * 0.75)
    transformOrigin: Item.BottomLeft
    scale: (0.968 + 0.032 * stage.studioP) * (1 - stage.studioFoldOut * 0.04)
    transform: Translate { y: (1 - studios.stage.studioP) * 52 }

    // Claude's is made behind Antigravity's too, so the first switch to it is as quick
    Loader {
        id: claudeStudio
        anchors.fill: parent
        active: studios.stage.onScreen && (studios.stage.claudeUsed || agStudio.status === Loader.Ready)
        asynchronous: studios.stage.isAg || !studios.stage.inStudio
        visible: !studios.stage.isAg && studios.claudeStore.loggedIn
        onLoaded: studios.stage.focusTerminal()
        sourceComponent: Component {
            ClaudeStudioView {
                store: studios.claudeStore
                // the session boots during the welcome, once sign-in is known (the first time Claude shows)
                terminalAutoStart: studios.claudeStore.authChecked && studios.claudeStore.loggedIn && studios.stage.claudeUsed
                stageWidth: studios.stage.cardW
                stageHeight: studios.stage.cardH
                showCloseButton: studios.stage.showCloseButton
                agentRunning: studios.claudeStore.agentRunning
                cursorActive: !studios.stage.isAg && studios.stage.loggedIn && studios.stage.inStudio && !studios.stage.folded && studios.stage.exitP < 0.5
                agents: studios.stage.agentList
                agentsOpen: studios.stage.agentsOpen
                skipIntro: studios.stage.skipIntro
                onSkipIntroToggled: studios.stage.setSkipIntro(!studios.stage.skipIntro)
                onKeybindRecordingChanged: function(rec) { studios.stage.keybindRecording = rec }
                onAgentsToggleRequested: studios.stage.agentsOpen = !studios.stage.agentsOpen
                onAgentSwitchRequested: function(id) { studios.stage.switchTo(id) }
                onFoldRequested: studios.stage.startFold()
                onCloseRequested: studios.closeRequested()
            }
        }
    }

    // Antigravity's Studio: made the first time it shows, then kept (agy keeps working behind Claude)
    Loader {
        id: agStudio
        anchors.fill: parent
        active: studios.stage.onScreen && studios.stage.agUsed
        asynchronous: !studios.stage.isAg || !studios.stage.inStudio
        visible: studios.stage.isAg && studios.stage.loggedIn
        // under the intro until it reveals the Studio
        opacity: studios.agPlayer && studios.agPlayer.visible && !studios.agPlayer.revealing ? 0 : 1
        onLoaded: studios.stage.focusTerminal()
        sourceComponent: Component {
            ClaudeStudioView {
                agent: "antigravity"
                store: studios.agStore
                terminalAutoStart: studios.agStore.authChecked && (studios.agStore.loggedIn || studios.stage.agLoginInTerminal)
                stageWidth: studios.stage.cardW
                stageHeight: studios.stage.cardH
                showCloseButton: studios.stage.showCloseButton
                agentRunning: studios.agStore.agentRunning
                cursorActive: studios.stage.isAg && studios.stage.loggedIn && studios.stage.inStudio && !studios.stage.folded && studios.stage.exitP < 0.5
                agents: studios.stage.agentList
                agentsOpen: studios.stage.agentsOpen
                skipIntro: studios.stage.skipIntro
                onSkipIntroToggled: studios.stage.setSkipIntro(!studios.stage.skipIntro)
                onKeybindRecordingChanged: function(rec) { studios.stage.keybindRecording = rec }
                onAgentsToggleRequested: studios.stage.agentsOpen = !studios.stage.agentsOpen
                onAgentSwitchRequested: function(id) { studios.stage.switchTo(id) }
                onFoldRequested: studios.stage.startFold()
                onCloseRequested: studios.closeRequested()
            }
        }
    }

    ClaudeLoginView {
        anchors.fill: parent
        agent: studios.stage.agent
        visible: !studios.stage.loggedIn && (!studios.stage.isAg || studios.agStore.authChecked)
        active: visible && studios.stage.inStudio && !studios.stage.folded && studios.stage.exitP < 0.5
        loginUrl: studios.stage.curStore.loginUrl
        waiting: studios.stage.curStore.loginRunning
        onActiveChanged: if (active) studios.stage.curStore.startLogin()
        onTerminalSignInRequested: studios.stage.agLoginInTerminal = true
        showCloseButton: studios.stage.showCloseButton
        onCloseRequested: studios.closeRequested()
        onOpenLoginRequested: function(url) { studios.claudeStore.openUrl(url); studios.stage.loginLinkOpened(url) }
        onSfxRequested: function(file, vol) { studios.stage.sfxRequested(file, vol) }
    }
}
