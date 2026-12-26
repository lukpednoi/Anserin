import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import "../"

// Wraps IpcHandler in Item so `host` is NOT exposed as an IPC property on IpcHandler.
Item {
    id: mainIpc
    required property var host
    visible: false

    IpcHandler {
        target: "main"

        function toggleFromBar(widget: string, arg: string, screenName: string): void {
            const targetScreen = LauncherController.getScreen(screenName);
            if (!targetScreen || targetScreen.name !== screenName) return;
            if (widget === "launcher") {
                ClipboardController.hide();
                LauncherController.toggle(targetScreen, true);
                return;
            }
            mainIpc.host.barRequestScreen = screenName;
            try {
                handleCommand("toggle", widget, arg);
            } finally {
                mainIpc.host.barRequestScreen = "";
            }
        }

        function forceReload(): void {
            Config.requestShellReload();
        }

        function clearNotifications(): void {
            NotificationManager.clearNotifications();
        }

        function handleCommand(cmd: string, targetWidget: string, arg: string): void {
            cmd = cmd || "";
            targetWidget = targetWidget || "";
            arg = arg || "";
            if (cmd === "clearNotifications" || cmd === "clear_notifications" || cmd === "clearNotifs") {
                NotificationManager.clearNotifications();
                return;
            }

            if (cmd === "launcher" || targetWidget === "launcher") {
                if (cmd === "close") {
                    LauncherController.hide();
                } else if (cmd === "open") {
                    ClipboardController.hide();
                    LauncherController.show();
                } else {
                    ClipboardController.hide();
                    LauncherController.toggle();
                }
                return;
            }

            if (cmd === "clipboard" || targetWidget === "clipboard" || cmd === "clip" || targetWidget === "clip") {
                if (cmd === "close") {
                    ClipboardController.hide();
                } else if (cmd === "open") {
                    LauncherController.hide();
                    ClipboardController.show();
                } else {
                    LauncherController.hide();
                    ClipboardController.toggle();
                }
                return;
            }

            if (cmd === "airplane" || targetWidget === "airplane" || cmd === "flight" || targetWidget === "flight") {
                let isAirplane = !Networking.wifiEnabled && !(Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled);
                if (isAirplane) {
                    Networking.wifiEnabled = true;
                    if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = true;
                } else {
                    Networking.wifiEnabled = false;
                    if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = false;
                }
                return;
            }

            if (cmd === "autohide" || targetWidget === "autohide") {
                let bar = Config.getSetting("bar", {});
                bar.autohide = !bar.autohide;
                Config.setSetting("bar", bar);
                return;
            }

            let effectivelyActive = mainIpc.host.targetActive;

            if (cmd === "close") {
                mainIpc.host.switchWidget("hidden", "");
            } else if (cmd === "toggle" || cmd === "open") {
                if (targetWidget === effectivelyActive) {
                    let currentItem = mainIpc.host.currentWidgetItem(targetWidget);

                    if (arg !== "" && arg !== mainIpc.host.activeArg) {
                        mainIpc.host.activeArg = arg;
                        if (currentItem && currentItem.activeMode !== undefined) {
                            currentItem.activeMode = arg;
                        }
                        if (currentItem && currentItem.gotoTab !== undefined) {
                            currentItem.gotoTab(arg);
                        }
                    } else if (cmd === "toggle") {
                        mainIpc.host.switchWidget("hidden", "");
                    }
                } else if (mainIpc.host.opens(targetWidget)) {
                    const pinPanel = (targetWidget === "blankpanel" || targetWidget === "controlcenter")
                        && arg === "" && mainIpc.host.barRequestScreen === "";
                    mainIpc.host.switchWidget(targetWidget, arg, pinPanel);
                }
            } else if (mainIpc.host.opens(cmd)) {
                let legacyArg = targetWidget;

                if (cmd === effectivelyActive) {
                    let currentItem = mainIpc.host.currentWidgetItem(cmd);
                    if (legacyArg !== "" && currentItem && currentItem.activeMode !== undefined && currentItem.activeMode !== legacyArg) {
                        currentItem.activeMode = legacyArg;
                    } else if (legacyArg !== "" && currentItem && currentItem.gotoTab !== undefined) {
                        currentItem.gotoTab(legacyArg);
                    } else {
                        mainIpc.host.switchWidget("hidden", "");
                    }
                } else {
                    const pinPanel = (cmd === "blankpanel" || cmd === "controlcenter")
                        && legacyArg === "" && mainIpc.host.barRequestScreen === "";
                    mainIpc.host.switchWidget(cmd, legacyArg, pinPanel);
                }
            }
        }

        function getWidgetGeometry(widgetName: string): void {
            let layout = mainIpc.host.getLayout(widgetName);
            if (layout) {
                let geo = {
                    startX: Math.round(layout.rx + mainIpc.host.frameInset),
                    startY: Math.round(layout.ry + mainIpc.host.frameInset),
                    endX: Math.round(layout.rx + mainIpc.host.frameInset + layout.w),
                    endY: Math.round(layout.ry + mainIpc.host.frameInset + layout.h)
                };
                Quickshell.execDetached(["bash", "-c", "echo '" + JSON.stringify(geo) + "' > " + Caching.runDir + "/tutorial_target.json"]);
            }
        }
    }
}
