import QtQuick
import QtQuick.Shapes
import "../antigravity"
import "StudioTheme.js" as Th

// Shared Claude Welcome + Login (Auth Gate) + Studio Type C experience:
// - Open: orange-gold energy streak from bottom-left -> layered bottom-left -> top-right liquid wave ->
//   After Effects-inspired Welcome Hero -> Login Auth Gate (`!loggedIn`) or Studio Type C (`loggedIn`).
// - Fold ("↙ พับเก็บ", signed-in Studio only): reverse liquid wave peels the card back (top-right -> bottom-left),
//   fires an orange-gold bullet down to the bottom-left corner, pops the corner dome and Clawd waves twice!
//   After waving: stands still when Idle (`!agentRunning`), or sits typing at a mini laptop when Running!
Item {
    id: stage

    property real frameInset: 10
    property real startX: frameInset + 29
    property real startY: height - frameInset - 109
    property real startHoleR: 25
    property string shaderUrl: ""
    property string agShaderUrl: ""          // Antigravity's card wipe (blue)
    property string agRevealUrl: ""          // Antigravity's intro reveal
    property string requestedAgent: ""       // open with this agent ("claude" | "antigravity"), else the last one used
    property bool showCloseButton: true
    property bool autoStart: true
    // for photographs of a window that is not on screen (it gets no frames, so nothing animates): open still
    property bool still: false
    // ---- agents: Claude and Antigravity share the card. One shows; the other keeps working behind it. An agent's
    // session starts the first time it is shown (claudeUsed / agUsed). The last one shown opens next time.
    // (state and switching: PanelAgents.qml)
    PanelAgents { id: agents; stage: stage }
    property alias agent: agents.agent
    property alias skipIntro: agents.skipIntro
    property alias claudeUsed: agents.claudeUsed
    property alias agUsed: agents.agUsed
    property alias agentsOpen: agents.agentsOpen
    property alias switching: agents.switching
    property alias switchP: agents.switchP
    property bool keybindRecording: false
    function switchTo(id) { agents.switchTo(id); }
    function startAgent() { agents.startAgent(); }
    function saveAgent() { agents.saveAgent(); }
    function setSkipIntro(v) { agents.setSkipIntro(v); }
    function skipAgIntro() { if (agPlayer.playing) agPlayer.skip(); }
    // the flows a switch waits for
    readonly property bool unfolding: unfoldFlow.running
    readonly property bool busy: foldFlow.running || unfoldFlow.running || introFlow.running || exitFlow.running
    readonly property bool isAg: agent === "antigravity"
    readonly property var curStore: isAg ? agStore : claudeStore
    readonly property var curView: isAg ? studios.agView : studios.claudeView
    readonly property var agentList: [
        { id: "claude", name: "Claude", running: claudeStore.tabs.anyRunning,
          attention: claudeStore.tabs.anyAttention, started: claudeStore.tabs.anyStarted },
        { id: "antigravity", name: "Antigravity", running: agStore.tabs.anyRunning,
          attention: agStore.tabs.anyAttention, started: agStore.tabs.anyStarted }
    ]

    // the live session: sign-in, running/idle and everything the Studio shows come from the store
    readonly property alias store: claudeStore
    // agy signs in inside its own terminal: "Sign in" on its login card shows that terminal
    property bool agLoginInTerminal: false
    property bool loggedIn: curStore.loggedIn || (isAg && agLoginInTerminal)
    property bool agentRunning: curStore.tabs.anyRunning
    property string greetingMode: "auto"
    // the terminal takes the keyboard only while the open Studio is on screen
    readonly property bool wantsKeyboard: boxP > 0.99 && inStudio && !folded && exitP < 0.5 && !switching && !agPlayer.visible

    ClaudeStore { id: claudeStore; active: stage.onScreen }
    AgStore { id: agStore; active: stage.agUsed && stage.onScreen }
    readonly property var terminal: curView ? curView.terminal : null
    onWantsKeyboardChanged: focusTerminal()
    function focusTerminal() {
        Qt.callLater(() => { if (stage.wantsKeyboard && !stage.keybindRecording && stage.terminal) stage.terminal.focusTerminal(); });
    }

    signal finished()
    signal loginLinkOpened(string url)
    signal sfxRequested(string file, real volume)

    readonly property real cardW: Math.min(width - 60, 1380)
    readonly property real cardH: Math.min(height - 50, 770)
    readonly property real cardX: Math.round((width - cardW) * 0.5)
    readonly property real cardY: Math.round((height - cardH) * 0.5)
    readonly property real cardCenterX: cardX + cardW * 0.5
    readonly property real cardCenterY: cardY + cardH * 0.5

    // the folded dome stays small so it never gets in the way (half of the first design)
    readonly property real domeBaseW: 38
    readonly property real domeBaseH: 33
    property real domeW: corner.hovered ? domeBaseW + 4 : domeBaseW
    property real domeH: corner.hovered ? domeBaseH + 3 : domeBaseH
    Behavior on domeW { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Behavior on domeH { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    readonly property real domeTargetX: frameInset
    readonly property real domeTargetY: height - frameInset - domeH
    readonly property real domeCenterX: frameInset + domeBaseW * 0.5
    readonly property real domeCenterY: height - frameInset - domeBaseH * 0.5

    // Exposed for PanelWindow pointer mask
    readonly property bool capturePointer: boxP > 0.01 || domeP > 0.01
    readonly property real maskX: boxP > 0.01 ? shellBox.x : corner.domeItem.x
    readonly property real maskY: boxP > 0.01 ? shellBox.y : corner.domeItem.y
    readonly property real maskW: boxP > 0.01 ? shellBox.width : corner.domeItem.width
    readonly property real maskH: boxP > 0.01 ? shellBox.height : corner.domeItem.height

    property real bulletP: 0
    property real burstP: 0
    property real boxP: 0
    property real ambient: 0
    property bool inStudio: false
    property bool _instantIntro: false
    property real studioP: inStudio ? 1 : 0
    Behavior on studioP { enabled: !stage.still && !stage._instantIntro; NumberAnimation { duration: 560; easing.type: Easing.InOutCubic } }

    // Fold / corner dome choreography state
    property bool folded: false
    property bool bulletFromDome: false
    property bool cornerGreetDone: false
    property real studioFoldOut: 0
    property real foldBulletP: 0
    property real foldBurstP: 0
    property real domeP: 0
    property real exitP: 0

    // Brief CornerRevolver origin marker opacity: visible only during initial Replay All launch
    readonly property real introOriginOpacity: (!bulletFromDome && !folded && domeP < 0.05 && introFlow.running)
        ? Math.max(0, 1 - burstP * 1.45)
        : 0

    // closing like any window (SUPER + X over the panel): the exit fade, then the session ends
    function close() {
        if (exitFlow.running) return;
        foldFlow.stop(); unfoldFlow.stop(); introFlow.stop(); agents.stop();
        if (folded) boxP = 0;
        exitFlow.start();
    }

    function enterStudio() {
        if (!inStudio) inStudio = true;
    }

    onLoggedInChanged: {
        if (!loggedIn && folded) {
            foldFlow.stop();
            unfoldFlow.stop();
            cornerGreetDone = false;
            corner.clawd.resetPose();
            folded = false;
            bulletFromDome = false;
            domeP = 0;
            studioFoldOut = 0;
            foldBulletP = 0;
            foldBurstP = 0;
            boxP = 1;
            ambient = 1;
        }
    }

    function startFold() {
        if (!loggedIn || folded || foldFlow.running || unfoldFlow.running || switching) return;
        if (agPlayer.playing) agPlayer.skip();
        folded = true;
        bulletFromDome = true;
        cornerGreetDone = false;
        corner.clawd.resetPose();
        bulletP = 0;
        burstP = 0;
        foldBulletP = 0;
        foldBurstP = 0;
        foldFlow.restart();
    }

    function startUnfold() {
        if (!folded || foldFlow.running || unfoldFlow.running) return;
        bulletFromDome = true;
        unfoldFlow.restart();
    }

    function replayFull() {
        exitFlow.stop();
        foldFlow.stop();
        unfoldFlow.stop();
        introFlow.stop();
        hero.reset();
        corner.clawd.resetPose();
        folded = false;
        bulletFromDome = false;
        cornerGreetDone = false;
        inStudio = false;
        studioFoldOut = 0;
        foldBulletP = 0;
        foldBurstP = 0;
        domeP = 0;
        exitP = 0;
        bulletP = 0;
        burstP = 0;
        boxP = 0;
        ambient = 0;
        introFlow.restart();
    }

    function replayHero() {
        exitFlow.stop();
        foldFlow.stop();
        unfoldFlow.stop();
        introFlow.stop();
        hero.reset();
        corner.clawd.resetPose();
        folded = false;
        bulletFromDome = false;
        cornerGreetDone = false;
        inStudio = false;
        studioFoldOut = 0;
        foldBulletP = 0;
        foldBurstP = 0;
        domeP = 0;
        exitP = 0;
        bulletP = 1;
        burstP = 1;
        boxP = 1;
        ambient = 1;
        hero.play();
    }

    function toggleStudio() {
        if (folded) {
            startUnfold();
            return;
        }
        inStudio = !inStudio;
    }

    function toggleFold() {
        if (!loggedIn || foldFlow.running || unfoldFlow.running) return;
        if (folded) {
            startUnfold();
            return;
        }
        if (!inStudio) inStudio = true;
        startFold();
    }

    Component.onCompleted: {
        startAgent();
        if (still || agents.skipIntro) {
            _instantIntro = true;
            bulletP = 1; burstP = 1; boxP = 1; ambient = 1;
            inStudio = true;
            onScreen = true;
            Qt.callLater(() => { _instantIntro = false; });
        } else if (autoStart) {
            introFlow.start();
        }
    }
    // the opening animation comes first: everything heavy waits for its first frame
    property bool onScreen: still
    FrameAnimation { running: !stage.onScreen; onTriggered: stage.onScreen = true }

    // Launch flow: corner streak -> bottom-left to top-right liquid wave -> Welcome Hero
    SequentialAnimation {
        id: introFlow
        ScriptAction { script: stage.sfxRequested("claude/shot.wav", 0.65) }
        NumberAnimation { target: stage; property: "bulletP"; from: 0; to: 1; duration: 165; easing.type: Easing.OutQuad }
        ParallelAnimation {
            NumberAnimation { target: stage; property: "boxP"; from: 0; to: 1; duration: 580; easing.type: Easing.Linear }
            NumberAnimation { target: stage; property: "burstP"; from: 0; to: 1; duration: 420; easing.type: Easing.OutCubic }
            NumberAnimation { target: stage; property: "ambient"; from: 0; to: 1; duration: 600; easing.type: Easing.OutCubic }
            SequentialAnimation {
                PauseAnimation { duration: 190 }
                ScriptAction { script: stage.sfxRequested("claude/wave.wav", 0.42) }
            }
            SequentialAnimation {
                PauseAnimation { duration: 420 }
                ScriptAction { script: if (!stage.isAg) hero.play() }
            }
        }
        ScriptAction { script: if (stage.isAg) { stage.inStudio = true; agPlayer.play(); } }
    }

    // Fold flow: reverse liquid wipe (top-right -> bottom-left) + orange streak to corner ->
    // corner impact burst + dome pop + Clawd waves twice -> settles to Idle or Typing
    SequentialAnimation {
        id: foldFlow
        ParallelAnimation {
            NumberAnimation { target: stage; property: "studioFoldOut"; from: 0; to: 1; duration: 170; easing.type: Easing.OutCubic }
            NumberAnimation { target: stage; property: "boxP"; from: 1; to: 0; duration: 420; easing.type: Easing.Linear }
            SequentialAnimation {
                PauseAnimation { duration: 110 }
                ScriptAction { script: stage.sfxRequested("claude/wave.wav", 0.34) }
            }
            SequentialAnimation {
                PauseAnimation { duration: 250 }
                ScriptAction { script: stage.sfxRequested("claude/shot.wav", 0.62) }
                NumberAnimation { target: stage; property: "foldBulletP"; from: 0; to: 1; duration: 170; easing.type: Easing.InQuad }
            }
        }
        ParallelAnimation {
            NumberAnimation { target: stage; property: "foldBurstP"; from: 0; to: 1; duration: 340; easing.type: Easing.OutCubic }
            NumberAnimation { target: stage; property: "domeP"; from: 0; to: 1; duration: 280; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
            ScriptAction { script: corner.clawd.waveTwice() }
        }
    }

    // Unfold flow: dome pulls in -> fires orange-gold streak straight from the resting corner dome -> opens into Studio
    SequentialAnimation {
        id: unfoldFlow
        ScriptAction {
            script: {
                stage.cornerGreetDone = false;
                corner.clawd.resetPose();
                stage.studioFoldOut = 0;
                stage.bulletFromDome = true;
                stage.bulletP = 0;
                stage.burstP = 0;
                stage.foldBulletP = 0;
                stage.foldBurstP = 0;
                stage.inStudio = true;
            }
        }
        ParallelAnimation {
            NumberAnimation { target: stage; property: "domeP"; from: 1; to: 0; duration: 135; easing.type: Easing.InCubic }
            SequentialAnimation {
                PauseAnimation { duration: 85 }
                ScriptAction {
                    script: {
                        stage.folded = false;
                        stage.sfxRequested("claude/shot.wav", 0.56);
                    }
                }
                NumberAnimation { target: stage; property: "bulletP"; from: 0; to: 1; duration: 145; easing.type: Easing.OutQuad }
            }
        }
        ParallelAnimation {
            NumberAnimation { target: stage; property: "burstP"; from: 0; to: 1; duration: 360; easing.type: Easing.OutCubic }
            NumberAnimation { target: stage; property: "boxP"; from: 0; to: 1; duration: 450; easing.type: Easing.Linear }
            NumberAnimation { target: stage; property: "ambient"; from: 0; to: 1; duration: 460; easing.type: Easing.OutCubic }
            SequentialAnimation {
                PauseAnimation { duration: 130 }
                ScriptAction { script: stage.sfxRequested("claude/wave.wav", 0.36) }
            }
        }
        ScriptAction { script: agents.unfolded() }
    }

    SequentialAnimation {
        id: exitFlow
        NumberAnimation { target: stage; property: "exitP"; from: 0; to: 1; duration: 300; easing.type: Easing.InOutSine }
        ScriptAction { script: { claudeStore.stopSession(); agStore.stopSession(); stage.finished(); } }
    }

    // Launch / Unfold energy streak (from CornerRevolver on initial open, or from corner dome on unfold -> card center)
    LaunchBullet {
        anchors.fill: parent
        holeR: stage.bulletFromDome ? 9 : stage.startHoleR
        fromX: stage.bulletFromDome ? stage.domeCenterX : stage.startX
        fromY: stage.bulletFromDome ? stage.domeCenterY : stage.startY
        toX: stage.cardCenterX
        toY: stage.cardCenterY
        progress: stage.bulletP
        burst: stage.burstP
        coreColor: stage.isAg ? "#F2F7FF" : "#FFF5EA"
        accentColor: stage.isAg ? "#5B8DEF" : "#E47849"
        glowColor: stage.isAg ? "#7FA8FF" : "#FF965E"
        filamentColor: stage.isAg ? "#6F9BF5" : "#F08A55"
        tipColor: stage.isAg ? "#EEF4FF" : "#FFF4E8"
        tipCoreColor: stage.isAg ? "#FAFCFF" : "#FFFAF2"
        ringColor: stage.isAg ? "#8AB4FF" : "#FF9C66"
        glowSource: stage.isAg ? "../antigravity/assets/glow-orb-blue.svg" : "assets/glow-orb.svg"
    }

    // Fold energy streak (card center -> bottom-left corner dome)
    LaunchBullet {
        anchors.fill: parent
        holeR: 9
        fromX: stage.cardCenterX
        fromY: stage.cardCenterY
        toX: stage.domeCenterX
        toY: stage.domeCenterY
        progress: stage.foldBulletP
        burst: stage.foldBurstP
        coreColor: stage.isAg ? "#F2F7FF" : "#FFF5EA"
        accentColor: stage.isAg ? "#5B8DEF" : "#E47849"
        glowColor: stage.isAg ? "#7FA8FF" : "#FF965E"
        filamentColor: stage.isAg ? "#6F9BF5" : "#F08A55"
        tipColor: stage.isAg ? "#EEF4FF" : "#FFF4E8"
        tipCoreColor: stage.isAg ? "#FAFCFF" : "#FFFAF2"
        ringColor: stage.isAg ? "#8AB4FF" : "#FF9C66"
        glowSource: stage.isAg ? "../antigravity/assets/glow-orb-blue.svg" : "assets/glow-orb.svg"
    }

    // Main Card Container: 1380x770 Welcome -> 1380x770 Studio Type C
    Item {
        id: shellBox
        visible: stage.boxP > 0.001
        opacity: 1 - stage.exitP
        x: stage.cardX
        y: stage.cardY
        width: stage.cardW
        height: stage.cardH
        clip: true

        Rectangle {
            id: cardSurface
            anchors.fill: parent
            color: "transparent"
            clip: true

            Item {
                id: cardContent
                anchors.fill: parent

                Rectangle {
                    id: cardFill
                    anchors.fill: parent
                    radius: 22
                    color: Th.c(stage.agent, "#0A0807")
                    border.width: 1
                    border.color: Th.c(stage.agent, "#4CE2774A")
                }

                WelcomeBackdrop {
                    visible: !stage.isAg
                    ambient: stage.ambient * (1 - stage.studioFoldOut * 0.5)
                    flare: hero.backdropFlare * (1 - stage.studioP)
                    horizonGlow: stage.studioP > 0 && stage.studioP < 1 ? Math.sin(stage.studioP * Math.PI) : 0
                    cardRadius: 22
                    animate: stage.ambient > 0.02 && !stage.folded && stage.exitP < 0.5
                }

                // STAGE 1: WELCOME HERO
                Item {
                    width: stage.cardW
                    height: stage.cardH
                    visible: stage.boxP > 0.001 && stage.studioP < 0.72 && !stage.folded && !stage.isAg
                    opacity: 1 - stage.studioFoldOut

                    WelcomeHero {
                        id: hero
                        anchors.fill: parent
                        autoPlay: false
                        cardWidth: stage.cardW
                        cardHeight: stage.cardH
                        studioShiftP: stage.studioP
                        greetingMode: stage.greetingMode
                        userName: claudeStore.userName
                        onWaveFinished: stage.enterStudio()
                        onSfxRequested: function(file, vol) { stage.sfxRequested(file, vol) }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: stage.boxP > 0.9 && !stage.inStudio
                        cursorShape: Qt.PointingHandCursor
                        onClicked: stage.enterStudio()
                    }
                }

                // STAGE 2: LOGIN GATE (!loggedIn) OR STUDIO TYPE C (loggedIn)
                PanelStudios {
                    id: studios
                    width: stage.cardW
                    height: stage.cardH
                    stage: stage
                    claudeStore: claudeStore
                    agStore: agStore
                    agPlayer: agPlayer
                    onCloseRequested: exitFlow.start()
                }

                // Antigravity's intro: draws over its Studio, then opens it from where its lines hit
                AgIntroPlayer {
                    id: agPlayer
                    anchors.fill: parent
                    cardRadius: 22
                    wanted: stage.isAg && introFlow.running && stage.onScreen
                    revealShader: stage.agRevealUrl
                    studio: studios.agView
                    userName: claudeStore.userName
                    onSfxRequested: function(file, vol) { stage.sfxRequested(file, vol) }
                }
            }

            // a still of the card as it was, under the new agent's wave while switching
            ShaderEffectSource {
                id: switchSnap
                anchors.fill: parent
                z: 49
                sourceItem: stage.switching ? cardContent : null
                live: false
                visible: stage.switching
                onSourceItemChanged: if (sourceItem) scheduleUpdate()
            }

            ShaderEffectSource {
                id: cardTexture
                sourceItem: cardContent
                hideSource: (stage.boxP > 0.001 && stage.boxP < 0.999) || stage.switching
                live: (stage.boxP > 0.001 && stage.boxP < 0.999) || stage.switching
                visible: false
            }

            // Layered water-wave reveal / reverse collapse
            ShaderEffect {
                anchors.fill: parent
                z: 50
                visible: (stage.boxP > 0.001 && stage.boxP < 0.999) || stage.switching
                property variant source: cardTexture
                property vector2d itemSize: Qt.vector2d(width, height)
                property real reveal: stage.switching ? stage.switchP : stage.boxP
                property real amp: 24
                property real radius: 22
                property color crest: stage.isAg ? "#5B8DEF" : "#E47849"
                fragmentShader: stage.isAg && stage.agShaderUrl !== "" ? stage.agShaderUrl : stage.shaderUrl
            }
        }
    }

    // STAGE 3: the folded corner dome (CornerDome.qml): the open agent's mascot, its state, a click unfolds
    CornerDome {
        id: corner
        anchors.fill: parent
        stage: stage
    }
}
