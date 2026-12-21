import QtQuick
import Quickshell
import Quickshell.Io
import "services"

// Offscreen lifecycle smoke for AirPodsService, run by
// tests/smoke-airpods-lifecycle.sh. A stub systemctl in $tmp/bin logs every
// start/stop, tracks the unit state and writes a fixture status.json on the
// first start; a stub bluetoothctl reports no devices, so only the panel can
// want the daemon. No real service, no real systemctl and no real AirPods.
//
// The run starts with a leftover status.json from a crashed daemon and an
// inactive unit: the badge must stay hidden and the file must be discarded.
// The phases then walk the service through open, close, a failed start, a
// panel retry, the start timeout and a status written while the unit is down.
ShellRoot {
    id: shell
    property int failures: 0
    property int phase: 0
    property int tries: 0
    property int stable: 0
    property bool writeDone: false
    property var badge: null

    function check(name, cond, detail) {
        console.log((cond ? "SMOKE OK   " : "SMOKE FAIL ") + name + (cond || !detail ? "" : " — " + detail))
        if (!cond) failures++
    }

    function writeStatus(json) {
        writeProc.command = ["sh", "-c", "printf '%s' \"$1\" > \"$2\"", "sh", json, AirPodsService.statePath]
        writeProc.running = true
    }

    function finish() {
        console.log("SMOKE DONE failures=" + shell.failures)
        Qt.quit()
    }

    property var phases: [
        {
            name: "initial unit check rejects the stale status",
            ready: function () {
                return AirPodsService.unitKnown && !AirPodsService.unitCheckProc.running
            },
            run: function () {
                shell.check("lifecycle: stale file is not reachable", !AirPodsService.daemonReachable)
                shell.check("lifecycle: stale file is not connected", !AirPodsService.connected)
                shell.check("lifecycle: stale file does not mark the daemon active", !AirPodsService.daemonActive)
                const c = Qt.createComponent("components/bar/AirPodsIcon.qml")
                const badge = c.status === Component.Ready
                    ? c.createObject(win.contentItem)
                    : null
                shell.badge = badge
                shell.check("lifecycle: stale file hides the bar badge",
                            badge !== null && !badge.visible,
                            badge !== null ? "visible=" + badge.visible : c.errorString())
            }
        },
        {
            name: "open the panel",
            ready: function () { return !AirPodsService.panelOpen },
            run: function () { AirPodsService.notePanelOpen() }
        },
        {
            name: "the first start writes the status file",
            ready: function () {
                return AirPodsService.daemonActive && !AirPodsService.daemonStarting
            },
            run: function () {
                shell.check("lifecycle: open starts the daemon", AirPodsService.daemonActive)
                shell.check("lifecycle: the fixture is disconnected", !AirPodsService.connected)
                shell.check("lifecycle: a good start is not marked failed", !AirPodsService.startFailed)
            }
        },
        {
            name: "open the panel again while it is open",
            ready: function () { return AirPodsService.panelOpen && AirPodsService.daemonActive },
            run: function () { AirPodsService.notePanelOpen() }
        },
        {
            name: "the second open kept the same daemon",
            ready: function () { return true },
            run: function () {
                shell.check("lifecycle: a second open does not start again", AirPodsService.daemonActive)
            }
        },
        {
            name: "the Bluetooth poll verifies the active unit",
            ready: function () {
                return AirPodsService.panelOpen && AirPodsService.daemonActive
                    && !AirPodsService.daemonStarting && !AirPodsService.lifecycleBusy
                    && !AirPodsService.unitCheckProc.running
            },
            run: function () {
                shell.check("lifecycle: the active unit is reachable before the poll",
                            AirPodsService.daemonReachable)
                BluetoothService.dataUpdated()
            }
        },
        {
            name: "the active unit check keeps the daemon",
            ready: function () {
                return AirPodsService.unitKnown && !AirPodsService.unitCheckProc.running
            },
            run: function () {
                shell.check("lifecycle: the poll's unit check keeps the daemon active",
                            AirPodsService.daemonActive && AirPodsService.daemonReachable,
                            "active=" + AirPodsService.daemonActive
                                + " reachable=" + AirPodsService.daemonReachable)
            }
        },
        {
            name: "close the panel",
            ready: function () { return AirPodsService.panelOpen && AirPodsService.daemonActive },
            run: function () { AirPodsService.notePanelClosed() }
        },
        {
            name: "close stops the unit when no AirPods are connected",
            ready: function () { return !AirPodsService.daemonActive },
            run: function () {
                shell.check("lifecycle: close stops the daemon", !AirPodsService.daemonActive)
            }
        },
        {
            name: "open for a failing start",
            ready: function () { return !AirPodsService.panelOpen && !AirPodsService.daemonActive },
            run: function () { AirPodsService.notePanelOpen() }
        },
        {
            name: "the failed start is recorded",
            ready: function () { return AirPodsService.startFailed },
            run: function () {
                shell.check("lifecycle: a failed start is marked failed", AirPodsService.startFailed)
                shell.check("lifecycle: a failed start reports systemctl's error",
                            AirPodsService.lifecycleError.indexOf("failed") !== -1,
                            AirPodsService.lifecycleError)
            }
        },
        {
            name: "simulate the next Bluetooth poll",
            ready: function () { return AirPodsService.startFailed && !AirPodsService.lifecycleBusy },
            run: function () {
                BluetoothService.dataUpdated()
                AirPodsService.refresh()
                AirPodsService.reconcile()
            }
        },
        {
            name: "the poll did not retry",
            ready: function () { return true },
            run: function () {
                shell.check("lifecycle: the poll does not retry a failed start",
                            AirPodsService.startFailed && !AirPodsService.daemonStarting,
                            "startFailed=" + AirPodsService.startFailed
                                + " daemonStarting=" + AirPodsService.daemonStarting)
            }
        },
        {
            name: "retry from the panel",
            ready: function () { return AirPodsService.startFailed && !AirPodsService.lifecycleBusy },
            run: function () {
                AirPodsService.notePanelOpen()
                shell.check("lifecycle: a panel retry clears the old error",
                            AirPodsService.lifecycleError === "", AirPodsService.lifecycleError)
            }
        },
        {
            name: "the retry starts but never writes",
            ready: function () {
                return AirPodsService.startFailed
                    && AirPodsService.lifecycleError.indexOf("did not start") !== -1
            },
            run: function () {
                shell.check("lifecycle: the start timeout marks the start failed",
                            AirPodsService.startFailed)
                shell.check("lifecycle: the timeout reports the journal hint",
                            AirPodsService.lifecycleError.indexOf("journalctl") !== -1,
                            AirPodsService.lifecycleError)
                shell.check("lifecycle: the timeout ends the connecting state",
                            !AirPodsService.daemonStarting)
            }
        },
        {
            name: "wait for the timeout stop",
            ready: function () { return !AirPodsService.lifecycleBusy },
            run: function () {}
        },
        {
            name: "write a status while the unit is stopped",
            ready: function () {
                return !AirPodsService.lifecycleBusy && !AirPodsService.daemonActive
                    && !AirPodsService.unitCheckProc.running
            },
            run: function () {
                shell.writeDone = false
                shell.stable = 0
                shell.writeStatus('{"schema_version":1,"connected":true,"device_name":"Dead AirPods","left":{"available":true,"charging":false,"level":77},"right":{"available":true,"charging":false,"level":78},"case":{"available":false,"charging":false,"level":0},"headset":{"available":false,"charging":false,"level":0}}')
            }
        },
        {
            name: "a status from a dead unit is rejected",
            ready: function () {
                if (!shell.writeDone || AirPodsService.unitCheckProc.running) {
                    shell.stable = 0
                    return false
                }
                shell.stable++
                return shell.stable >= 5
            },
            run: function () {
                shell.stable = 0
                shell.check("lifecycle: a dead unit's status is not reachable",
                            !AirPodsService.daemonReachable)
                shell.check("lifecycle: a dead unit's status is not connected",
                            !AirPodsService.connected)
                shell.check("lifecycle: a dead unit stays inactive",
                            !AirPodsService.daemonActive)
                shell.check("lifecycle: the failed start still blocks the stale status",
                            AirPodsService.startFailed
                                && AirPodsService.lifecycleError.indexOf("did not start") !== -1,
                            "startFailed=" + AirPodsService.startFailed
                                + " error=" + AirPodsService.lifecycleError)
                shell.check("lifecycle: the badge stays hidden",
                            shell.badge !== null && !shell.badge.visible)
            }
        },
        {
            name: "close the panel after the rejected status",
            ready: function () { return AirPodsService.panelOpen && !AirPodsService.lifecycleBusy },
            run: function () { AirPodsService.notePanelClosed() }
        },
        {
            name: "nothing is left running",
            ready: function () { return !AirPodsService.panelOpen },
            run: function () {
                shell.check("lifecycle: the panel is closed", !AirPodsService.panelOpen)
                shell.check("lifecycle: the unit stays down", !AirPodsService.daemonActive)
            }
        }
    ]

    function tick() {
        if (shell.phase >= shell.phases.length) return
        const p = shell.phases[shell.phase]
        let ready = false
        try {
            ready = p.ready()
        } catch (e) {
            shell.check(p.name + " ready threw", false, String(e))
            shell.finish()
            return
        }
        if (!ready) {
            if (++shell.tries > 80) {
                shell.check(p.name + " timed out", false, "")
                shell.finish()
            }
            return
        }
        shell.tries = 0
        try {
            p.run()
        } catch (e) {
            shell.check(p.name + " threw", false, String(e))
            shell.finish()
            return
        }
        shell.phase++
        if (shell.phase >= shell.phases.length) shell.finish()
    }

    Timer {
        interval: 100
        repeat: true
        running: true
        onTriggered: shell.tick()
    }

    // Test-only writer: the service reads one status path, so the phases
    // replace the fixture on disk.
    Process {
        id: writeProc
        command: []
        onExited: {
            shell.writeDone = true
            AirPodsService.refresh()
        }
    }

    FloatingWindow {
        id: win
        visible: true
        implicitWidth: 200
        implicitHeight: 40
    }

    Component.onCompleted: AirPodsService.refresh()
}
