import QtQuick
import QtQuick.Layouts
import "../../../theme"
import "../../../services"
import "../../../services/vpnSchema.js" as Schema

// Connect-time prompt for secrets set to Ask (NetworkService.vpnNeed) and for
// OpenVPN's username, which starts as the saved one (vpnNeedValues). When the
// VPN rejects the login it asks again and says why (vpnNeedError). Values go
// to NetworkService.vpnConnect (→ nm-vpn stdin; secrets then through nmcli's
// passwd-file pipe), and the fields are cleared at once.
// Spec §9–10.
Rectangle {
    id: prompt
    property bool reveal: false
    readonly property var keys: NetworkService.vpnNeed
    readonly property bool hasSecret: {
        for (let i = 0; i < keys.length; i++) {
            const f = Schema.fieldByKey(NetworkService.vpnNeedType, keys[i])
            if (!f || f.kind === "secret") return true
        }
        return false
    }
    signal done()

    visible: keys.length > 0 && !NetworkService.connecting
    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + Theme.padL * 2
    radius: Theme.roundingItem
    color: Theme.bgActive
    border.color: Theme.borderSelected
    border.width: 1
    // A text field passes on the keys it doesn't use, Enter included. Stop them
    // here, or they'd act on the list behind the prompt.
    Keys.onPressed: (e) => { e.accepted = true }

    function fieldAt(i) { return rep.itemAt(i) }
    function firstEmpty() {
        for (let i = 0; i < rep.count; i++) { const f = fieldAt(i); if (f && f.text.trim() === "") return f }
        return null
    }
    // Fill in what is known and focus what is missing. Not in the delegate: the
    // Repeater keeps its fields when it asks for the same keys again.
    function start() {
        for (let i = 0; i < rep.count; i++) {
            const f = fieldAt(i)
            if (f) f.text = f.secret ? "" : (NetworkService.vpnNeedValues[prompt.keys[i]] || "")
        }
        const first = firstEmpty() || fieldAt(0)
        if (first) first.focusInput()
    }
    function clear() {
        for (let i = 0; i < rep.count; i++) { const f = fieldAt(i); if (f) f.clear() }
        reveal = false
    }
    function submit() {
        const empty = firstEmpty()
        if (empty) { empty.focusInput(); return }
        const secrets = {}, data = {}
        for (let i = 0; i < rep.count; i++) {
            const f = fieldAt(i)
            if (!f) continue
            const key = prompt.keys[i]
            const field = Schema.fieldByKey(NetworkService.vpnNeedType, key)
            if (field && field.kind !== "secret") data[key] = f.text
            else secrets[key] = f.text
        }
        const uuid = NetworkService.vpnNeedUuid
        clear()
        NetworkService.vpnConnect(uuid, secrets, NetworkService.vpnNeedMode, data)
        prompt.done()
    }
    function cancel() { clear(); NetworkService.vpnCancelNeed(); prompt.done() }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: Theme.padL
        spacing: Theme.gapM
        RowLayout {
            spacing: Theme.gapM
            Layout.fillWidth: true
            Text { text: Icons.lock; font.family: Theme.fontFamily; font.pixelSize: 16; color: Theme.fg }
            Text {
                text: "Sign in to " + NetworkService.vpnNeedName
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Theme.fontWeightMedium
                color: Theme.fg
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
        Text {
            visible: NetworkService.vpnNeedError !== ""
            text: Icons.warning + " " + NetworkService.vpnNeedError
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.critical
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        Repeater {
            id: rep
            model: prompt.keys
            delegate: VpnNeedField {
                required property var modelData
                required property int index
                vpnType: NetworkService.vpnNeedType
                key: modelData
                label: Schema.labelFor(NetworkService.vpnNeedType, modelData)
                revealed: prompt.reveal
                onRevealToggled: prompt.reveal = !prompt.reveal
                onAccepted: { const next = prompt.fieldAt(index + 1); if (next) next.focusInput(); else prompt.submit() }
                onEscaped: prompt.cancel()
            }
        }
        Text {
            text: (prompt.hasSecret ? "Ctrl+s show/hide · " : "") + "Enter next / connect · Esc cancel"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            color: Theme.fgDim
            Layout.alignment: Qt.AlignHCenter
        }
    }
}
