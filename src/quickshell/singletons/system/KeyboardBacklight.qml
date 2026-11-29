pragma Singleton
import QtQuick
import Quickshell
import "../../"

Item {
    id: root

    property int value: 0
    property int _restoreValue: 100
    property int _pendingPercent: -1

    readonly property string script: Caching.serpantinumDir + "/scripts/kbd-backlight.sh"

    function _write(percent) {
        Quickshell.execDetached([root.script, "set", String(percent), "--quiet"]);
    }

    function _commitPending() {
        if (root._pendingPercent < 0) return;
        let pct = root._pendingPercent;
        root._pendingPercent = -1;
        root._write(pct);
    }

    function sync(percent) {
        root.value = Math.max(0, Math.min(100, Math.round(Number(percent) || 0)));
    }

    function set(percent) {
        root.sync(percent);
        root._pendingPercent = root.value;
        if (!throttleTimer.running) throttleTimer.start();
    }

    function flush() {
        throttleTimer.stop();
        root._commitPending();
    }

    function toggle() {
        throttleTimer.stop();
        root._pendingPercent = -1;
        if (root.value > 0) {
            root._restoreValue = root.value;
            root.value = 0;
        } else {
            root.value = root._restoreValue;
        }
        root._write(root.value);
    }

    Timer {
        id: throttleTimer
        interval: 120
        repeat: false
        onTriggered: root._commitPending()
    }
}
