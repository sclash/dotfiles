.pragma library

function shouldRun(connectedAirPods, panelOpen, statusConnected) {
    return connectedAirPods === true || panelOpen === true || statusConnected === true
}

// systemctl --user is-active prints one state word per unit and exits 0 only
// when the unit is active. "activating" is not active: a restart still holds
// an old status file, so that file must not be read until the unit is up.
function unitIsActive(state, exitCode) {
    const first = String(state || "").trim().split("\n")[0].trim().toLowerCase()
    return exitCode === 0 && first === "active"
}

function nextAction(want, active) {
    if (want === true && active !== true) return "start"
    if (want !== true && active === true) return "stop"
    return "none"
}
