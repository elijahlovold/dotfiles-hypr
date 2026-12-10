import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// Entry point: instantiate once from shell.qml. Owns the dbus
// org.freedesktop.Notifications server and the list of currently-visible
// popups; NotificationPopups.qml only ever renders whatever's in
// root.popups, it never touches the server directly.
//
// Only one process can own the org.freedesktop.Notifications dbus name at a
// time - if a separate daemon (mako/dunst/swaync/etc) is already running,
// this server will fail to register and nothing will show up.
Scope {
    id: root

    property var popups: []
    property int _nextInboxId: 0

    function removePopup(notification) {
        root.popups = root.popups.filter(n => n !== notification);
    }

    // Close every popup without acting on it (right-click a card's
    // "clear all", or `qs ipc call notifications clear`). Dismissed, not
    // expired, so nothing lands in the inbox.
    function dismissAll() {
        for (const n of root.popups.slice())
            n.dismiss();
    }

    // Reload-failure notices (category "quickshell.error", summary =
    // which shell): only the latest one per shell matters, and a carried-
    // over one from before a reload of this shell is stale - the reload
    // that started this generation succeeded.
    function isShellError(n) {
        return n.hints?.category === "quickshell.error";
    }

    // Only a silent timeout (Expired) counts as "missed" and earns an inbox
    // entry - Dismissed/CloseRequested both mean the user (or the sending
    // app) already dealt with it, so there's nothing left to triage later.
    function handlePopupClosed(notification, reason) {
        if (reason === NotificationCloseReason.Expired) {
            NotificationsStore.addEntry({
                id: root._nextInboxId++,
                appName: notification.appName,
                appIcon: notification.appIcon,
                summary: notification.summary,
                body: notification.body,
                urgency: notification.urgency,
                time: Date.now(),
            });
        }
        root.removePopup(notification);
    }

    NotificationServer {
        id: server

        // keepOnReload matters a lot here specifically because this repo
        // hot-reloads on every save - without it, saving a tweak to a popup
        // skin would drop the dbus registration and lose in-flight
        // notifications.
        keepOnReload: true

        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        imageSupported: true
        persistenceSupported: false

        onNotification: notification => {
            if (root.isShellError(notification)) {
                if (notification.lastGeneration && notification.summary === "Quickshell") {
                    notification.dismiss();
                    return;
                }
                for (const n of root.popups.slice())
                    if (root.isShellError(n) && n.summary === notification.summary)
                        n.dismiss();
            }
            notification.tracked = true;
            notification.closed.connect(reason => root.handlePopupClosed(notification, reason));
            root.popups = [...root.popups, notification];
        }
    }

    NotificationPopups {
        popups: root.popups
        onDismissAll: root.dismissAll()
    }

    IpcHandler {
        target: "notifications"

        function clear(): void {
            root.dismissAll();
        }
    }
}
