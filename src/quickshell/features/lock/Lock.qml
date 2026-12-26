import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import "../../"
import "duckspace"

Scope {
    id: root
    property alias uiState: lockUI
    property alias authContext: pam
    property alias suspendProcessHandle: suspendProcess
    property alias reloadProcessHandle: reloadProcess
    property alias poweroffProcessHandle: poweroffProcess
    property alias sessionLock: rootLock

    property string freezeTimestamp: ""
    property bool isUnlocking: false
    property int resumeRevision: 0
    property bool startupFade: false
    // lockscreen.style read when the lock starts, so changing it while locked never swaps the scene
    property string lockStyle: "dashboard"
    // Duck space scene 9: black cover that slides off the desktop right after unlocking. DuckSpaceLock raises
    // duckRevealGo itself after completeUnlock(): the session lock's `locked` change does not reach bindings.
    property bool duckRevealActive: false
    property bool duckRevealGo: false
    // Duck space: bumped by a click during the intro so every screen skips to the loop together
    property int duckSkipRev: 0
    readonly property string customBackground: Config.getSetting("lockscreen.backgroundMode", "follow") === "custom" ? Config.getSetting("lockscreen.customBackground", "") : ""
    readonly property bool isDesktop: UPower.displayDevice.ready ? !UPower.displayDevice.isLaptopBattery : SystemInfo.isDesktop

    Component.onCompleted: {
        SystemInfo.fetch();
        Quickshell.execDetached(["rm", "-f", Caching.getRunDir("lock") + "/locked"]);
    }

    Component.onDestruction: {
        Quickshell.execDetached(["rm", "-f", Caching.getRunDir("lock") + "/locked"]);
    }

    Process {
        id: grimLockSnapProcess
        property string timeStamp: ""
        property var screenNames: []

        command: {
            let ts = timeStamp;
            let dir = Caching.getRunDir("screenshot");
            let cmd = "dir=\"" + dir + "\"; mkdir -p \"$dir\"; ";
            let mons = screenNames;
            if (mons && mons.length > 0) {
                for (let i = 0; i < mons.length; i++) {
                    let m = mons[i];
                    cmd += "grim -o \"" + m + "\" -l 0 \"$dir/lock_freeze_" + m + "_" + ts + ".png\" & ";
                }
                cmd += "wait; ";
                let firstMon = mons[0];
                cmd += "ln -sf \"$dir/lock_freeze_" + firstMon + "_" + ts + ".png\" \"$dir/lock_freeze_default_" + ts + ".png\" 2>/dev/null || cp -f \"$dir/lock_freeze_" + firstMon + "_" + ts + ".png\" \"$dir/lock_freeze_default_" + ts + ".png\" 2>/dev/null || true;";
            } else {
                cmd += "grim -l 0 \"$dir/lock_freeze_default_" + ts + ".png\" || exit 1;";
            }
            return ["bash", "-c", cmd];
        }

        onExited: (exitCode) => {
            grimTimeoutTimer.stop();
            if (exitCode === 0) {
                root.freezeTimestamp = timeStamp;
            } else {
                root.freezeTimestamp = "";
            }
            root.doLock();
        }
    }

    Timer {
        id: grimTimeoutTimer
        interval: 500
        repeat: false
        onTriggered: {
            grimLockSnapProcess.running = false;
            root.doLock();
        }
    }

    function lock() {
        if (rootLock.locked) return;
        let ts = Date.now().toString();
        let mons = [];
        if (Quickshell.screens) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i] && Quickshell.screens[i].name) {
                    mons.push(Quickshell.screens[i].name);
                }
            }
        }
        grimLockSnapProcess.screenNames = mons;
        grimLockSnapProcess.timeStamp = ts;
        grimLockSnapProcess.running = false;
        grimLockSnapProcess.running = true;
        grimTimeoutTimer.restart();
    }

    function doLock() {
        root.lockStyle = Config.getSetting("lockscreen.style", "dashboard");
        Config.sessionLocked = true;
        grimTimeoutTimer.stop();
        SystemInfo.fetch();
        root.isUnlocking = false;
        lockUI.failed = false;
        lockUI.authenticating = false;
        lockUI.statusText = I18n.t("lock.status.locked");
        rootLock.locked = true;
        pamActionTimer.start();
    }

    function finishUnlock() {
        if (root.isUnlocking) return;
        root.isUnlocking = true;
    }

    function completeUnlock() {
        if (!rootLock.locked || !root.isUnlocking) return;
        rootLock.locked = false;
        root.isUnlocking = false;
        Quickshell.execDetached(["rm", "-f", Caching.getRunDir("lock") + "/locked"]);
        if (root.freezeTimestamp !== "") {
            Quickshell.execDetached(["bash", "-c", "rm -f " + Caching.getRunDir("screenshot") + "/lock_freeze_*_" + root.freezeTimestamp + ".png"]);
            root.freezeTimestamp = "";
        }
        Config.sessionLocked = false;
        Qt.callLater(function() {
            gc();
            if (typeof Sounds !== "undefined") Sounds.trimMemory();
        });
    }

    IpcHandler {
        target: "lock"
        function activate(): void {
            root.lock();
        }
        function startup(): void {
            if (rootLock.locked) return;
            root.startupFade = true;
            root.freezeTimestamp = "";
            root.doLock();
        }
        function startupReady(): bool { return rootLock.secure && !root.startupFade; }
    }


    QtObject {
        id: lockUI
        property bool failed: false
        property bool authenticating: false
        property string statusText: I18n.t("lock.status.locked")
    }

    Timer {
        id: pamActionTimer
        interval: 350
        onTriggered: {
            if (rootLock.locked) {
                pam.start();
            }
        }
    }

    PamContext {
        id: pam

        onCompleted: (result) => {
            lockUI.authenticating = false;
            if (result === PamResult.Success) {
                root.finishUnlock();
            } else {
                lockUI.failed = true;
                lockUI.statusText = I18n.t("lock.status.access_denied");
                pamActionTimer.start();
            }
        }
    }

    Process {
        id: suspendProcess
        command: ["bash", Caching.anserinDir + "/scripts/system/suspend.sh"]
        onExited: {
            SystemInfo.fetch();
            pamActionTimer.restart();
            root.resumeRevision++;
            if (rootLock.locked) {
                pam.start();
            }
        }
    }

    Process {
        id: poweroffProcess
        command: ["bash", Caching.anserinDir + "/scripts/system/poweroff.sh"]
    }

    Process {
        id: reloadProcess
        command: ["bash", Caching.anserinDir + "/scripts/system/reboot.sh"]
    }

    readonly property bool isLocked: rootLock.locked
    readonly property Component sceneComponent: Component {
        LockScreen {
            surface: parent ? parent.sceneHost : null
            lockController: root
            rootLock: root.sessionLock
            pam: root.authContext
            lockUI: root.uiState
            suspendProcess: root.suspendProcessHandle
            reloadProcess: root.reloadProcessHandle
            poweroffProcess: root.poweroffProcessHandle
        }
    }
    readonly property Component duckSpaceComponent: Component {
        DuckSpaceLock {
            surface: parent ? parent.sceneHost : null
            lockController: root
            rootLock: root.sessionLock
            pam: root.authContext
            lockUI: root.uiState
            suspendProcess: root.suspendProcessHandle
            reloadProcess: root.reloadProcessHandle
            poweroffProcess: root.poweroffProcessHandle
        }
    }

    LazyLoader {
        active: root.duckRevealActive
        DuckSpaceReveal {
            locked: !root.duckRevealGo
            onFinished: { root.duckRevealActive = false; root.duckRevealGo = false; }
        }
    }

    WlSessionLock {
        id: rootLock
        locked: false
        onSecureChanged: if (secure) root.startupFade = false
        onLockedChanged: {
            let lockFile = Caching.getRunDir("lock") + "/locked";
            if (locked) {
                Quickshell.execDetached(["touch", lockFile]);
            } else {
                Quickshell.execDetached(["rm", "-f", lockFile]);
            }
        }

        surface: Component {
            WlSessionLockSurface {
                id: surface

                Loader {
                    anchors.fill: parent
                    focus: true
                    property var sceneHost: surface
                    property bool decorationMode: false
                    property string decorationStage: "lockscreen"
                    sourceComponent: root.lockStyle === "duckspace" ? root.duckSpaceComponent : root.sceneComponent
                }
            }
        }
    }
}
