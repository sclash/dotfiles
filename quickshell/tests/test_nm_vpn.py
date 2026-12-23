"""Tests for quickshell/scripts/nm-vpn.py: the pure logic, and the CLI against
the JSON-file backend (NM_VPN_FAKE_STATE) with a fake nmcli. No
NetworkManager is touched. Run: bash quickshell/tests/test-nm-vpn.sh"""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
HELPER = os.path.join(HERE, "..", "scripts", "nm-vpn.py")
_spec = importlib.util.spec_from_file_location("nm_vpn", HELPER)
nv = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(nv)

# Records argv (the last call, and every call in FAKE_NMCLI_LOG) and the
# passwd-file content; fails when FAKE_NMCLI_FAIL is set.
FAKE_NMCLI = r"""#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE_NMCLI_LOG"
[[ "$*" == "connection down "* ]] && exit 0
printf '%s\n' "$@" > "$FAKE_NMCLI_ARGS"
pf=""; prev=""
for a in "$@"; do [[ $prev == passwd-file ]] && pf=$a; prev=$a; done
if [[ -n $pf ]]; then cat "$pf" > "$FAKE_NMCLI_PASSWD"; else : > "$FAKE_NMCLI_PASSWD"; fi
if [[ -n ${FAKE_NMCLI_FAIL:-} ]]; then
  echo "Error: Connection activation failed: $FAKE_NMCLI_FAIL" >&2
  exit 4
fi
echo "Connection successfully activated (D-Bus active path: /x/1)"
"""


def l2tp(**over):
    rec = {"uuid": "u", "name": "Office", "type": "l2tp", "service": "org.freedesktop.NetworkManager.l2tp",
           "data": {"gateway": "g", "user": "alice", "password-flags": "0", "ipsec-psk-flags": "2"},
           "secrets": {"password": "stored-pw"}, "native": {"ipv4.never-default": "no"}, "user": {}}
    rec.update(over)
    return rec


def openvpn(**over):
    rec = {"uuid": "u-openvpn", "name": "Work", "type": "openvpn",
           "service": "org.freedesktop.NetworkManager.openvpn",
           "data": {"remote": "vpn.example.com", "connection-type": "password", "password-flags": "2"},
           "secrets": {}, "native": {"ipv4.never-default": "no"}, "user": {}}
    rec.update(over)
    return rec


def edit(**over):
    req = {"type": "l2tp", "name": "Office", "data": {"gateway": "g"}, "secrets": {}, "native": {}, "user": {}}
    req.update(over)
    return req


class PureLogic(unittest.TestCase):
    def test_mode_from_flags(self):
        self.assertEqual(nv.mode_from_flags(0, True), "save")
        self.assertEqual(nv.mode_from_flags(0, False), "unset")
        self.assertEqual(nv.mode_from_flags(2, True), "ask")
        self.assertEqual(nv.mode_from_flags(1, True), "ask")   # agent-owned: nothing supplies it any more
        self.assertEqual(nv.mode_from_flags(4, False), "unset")

    def test_plan_secret(self):
        self.assertEqual(nv.plan_secret("ask", "x", 0, True), (2, ""))
        self.assertEqual(nv.plan_secret("save", "pw", 2, False), (0, "pw"))
        self.assertEqual(nv.plan_secret("save", "", 0, True), (0, None))
        self.assertEqual(nv.plan_secret("save", "", 2, False), (4, ""))
        self.assertEqual(nv.plan_secret("save", "", 0, False), (4, ""))

    def test_secret_keys_come_from_flags_and_values(self):
        self.assertEqual(nv.secret_keys(l2tp()), ["ipsec-psk", "password"])
        wg = {"type": "wireguard", "data": {}, "secrets": {}, "native": {"peer.public-key": "P"}, "user": {}}
        self.assertEqual(nv.secret_keys(wg), ["wireguard.private-key", "peer.preshared-key"])

    def test_describe_never_contains_values(self):
        d = nv.describe(l2tp())
        self.assertEqual(d["secrets"], {"password": "save", "ipsec-psk": "ask"})
        self.assertNotIn("stored-pw", json.dumps(d))
        self.assertNotIn("secrets_unreadable", nv.describe(l2tp(secrets_unreadable=True)))

    def test_ask_keys(self):
        self.assertEqual(nv.ask_keys(l2tp()), ["ipsec-psk"])
        wg = {"uuid": "w", "name": "WG", "type": "wireguard", "data": {}, "secrets": {},
              "native": {"peer.public-key": "P", "wireguard.private-key-flags": "2", "peer.preshared-key-flags": "2"}, "user": {}}
        self.assertEqual(nv.ask_keys(wg), ["wireguard.private-key"])   # a peer PSK is never asked

    def test_ask_keys_openvpn_challenge_only_with_static_challenge(self):
        # The OpenVPN importer adds challenge-response-flags 2 to every file;
        # nm-openvpn only asks for it when the profile has a static-challenge.
        ovpn = {"uuid": "o", "name": "Work", "type": "openvpn", "service": "org.freedesktop.NetworkManager.openvpn",
                "data": {"remote": "r", "connection-type": "password", "password-flags": "2",
                         "challenge-response-flags": "2"},
                "secrets": {}, "native": {}, "user": {}}
        self.assertEqual(nv.ask_keys(ovpn), ["password"])
        ovpn["data"]["static-challenge"] = "Enter code, 1"
        self.assertEqual(nv.ask_keys(ovpn), ["challenge-response", "password"])
        other = l2tp(data={"gateway": "g", "challenge-response-flags": "2"})
        self.assertEqual(nv.ask_keys(other), ["challenge-response"])   # only OpenVPN is special-cased

    def test_needed_asks_the_username_with_the_password(self):
        # Like OpenVPN on Windows: whenever the user is asked to sign in, the
        # username is part of it, saved or not.
        saved = openvpn(data={"remote": "r", "connection-type": "password-tls", "password-flags": "2", "username": "alice"})
        self.assertEqual(nv.needed(openvpn(), {}, {}), ["username", "password"])
        self.assertEqual(nv.needed(saved, {}, {}), ["username", "password"])
        self.assertEqual(nv.needed(saved, {"password": "pw"}, {"username": "bob"}), [])
        self.assertEqual(nv.needed(saved, {"password": "pw"}, {}), [])          # the saved username is enough

    def test_needed_does_not_ask_when_everything_is_saved(self):
        rec = openvpn(data={"remote": "r", "connection-type": "password", "password-flags": "0", "username": "alice"},
                      secrets={"password": "pw"})
        self.assertEqual(nv.needed(rec, {}, {}), [])
        del rec["data"]["username"]
        self.assertEqual(nv.needed(rec, {}, {}), ["username"])

    def test_needed_leaves_other_logins_alone(self):
        self.assertEqual(nv.needed(openvpn(data={"remote": "r", "connection-type": "tls"}), {}, {}), [])
        self.assertEqual(nv.needed(l2tp(), {}, {}), ["ipsec-psk"])

    def test_framing_verdict(self):
        bad = "Bad LZO decompression header byte: 42"
        up = "Initialization Sequence Completed"
        self.assertEqual(nv.framing_verdict(0, [up, bad]), "mismatch")
        self.assertEqual(nv.framing_verdict(0, ["Bad compression stub (swap) decompression header byte: 42"]), "mismatch")
        self.assertEqual(nv.framing_verdict(300, [up, bad]), "ok")       # traffic arrives: the line is another VPN's
        self.assertEqual(nv.framing_verdict(0, [up]), "wait")
        self.assertEqual(nv.framing_verdict(0, []), "unknown")           # the journal is not readable
        self.assertEqual(nv.framing_verdict(None, [up]), "gone")

    def test_apply_keeps_flags_and_removes_absent_data(self):
        rec = nv.apply_request(l2tp(), edit(name="Office 2"))
        self.assertEqual(rec["name"], "Office 2")
        self.assertNotIn("user", rec["data"])
        self.assertEqual(rec["data"]["password-flags"], "0")
        self.assertEqual(rec["data"]["ipsec-psk-flags"], "2")
        self.assertEqual(rec["secrets"], {"password": "stored-pw"})   # secrets left out are kept

    def test_apply_secret_modes(self):
        rec = nv.apply_request(l2tp(), edit(secrets={"password": {"mode": "ask", "value": ""},
                                                     "ipsec-psk": {"mode": "save", "value": "psk"}}))
        self.assertEqual(rec["data"]["password-flags"], "2")
        self.assertNotIn("password", rec["secrets"])
        self.assertEqual(rec["data"]["ipsec-psk-flags"], "0")
        self.assertEqual(rec["secrets"]["ipsec-psk"], "psk")

    def test_apply_wireguard_multi_peer_keeps_peers(self):
        rec = {"uuid": "w", "name": "WG", "type": "wireguard", "service": None, "data": {}, "secrets": {"wireguard.private-key": "K"},
               "native": {"peer.count": "2", "peer.public-key": "P1", "connection.interface-name": "wg0",
                          "wireguard.private-key-flags": "0", "ipv4.addresses": "10.0.0.2/32"}, "user": {}}
        req = {"type": "wireguard", "name": "WG2", "data": {}, "secrets": {},
               "native": {"ipv4.addresses": "10.0.0.3/32", "peer.public-key": "OTHER"}, "user": {}}
        out = nv.apply_request(rec, req)
        self.assertEqual(out["native"]["peer.public-key"], "P1")
        self.assertEqual(out["native"]["peer.count"], "2")
        self.assertEqual(out["native"]["connection.interface-name"], "wg0")
        self.assertEqual(out["native"]["ipv4.addresses"], "10.0.0.3/32")
        self.assertEqual(out["secrets"]["wireguard.private-key"], "K")

    def test_apply_rejects_unknown_wireguard_secret(self):
        rec = {"uuid": "w", "name": "WG", "type": "wireguard", "service": None, "data": {}, "secrets": {}, "native": {}, "user": {}}
        with self.assertRaises(nv.Failure):
            nv.apply_request(rec, {"type": "wireguard", "name": "WG", "data": {}, "native": {}, "user": {},
                                   "secrets": {"password": {"mode": "save", "value": "x"}}})

    def test_passwd_lines(self):
        self.assertEqual(nv.passwd_lines(l2tp(), {"ipsec-psk": "a:b"}), "vpn.secrets.ipsec-psk:a:b\n")
        wg = {"type": "wireguard"}
        self.assertEqual(nv.passwd_lines(wg, {"wireguard.private-key": "K"}), "wireguard.private-key:K\n")
        with self.assertRaises(nv.Failure):
            nv.passwd_lines(l2tp(), {"ipsec-psk": "two\nlines"})

    def test_scrub_and_nmcli_message(self):
        self.assertEqual(nv.scrub("bad pw and pw2", ["pw", "pw2"]), "bad *** and ***")
        self.assertEqual(nv.nmcli_message("Warning: x\nError: Connection activation failed: boom\n"),
                         "Connection activation failed: boom")
        self.assertEqual(nv.nmcli_message(""), "")

    def test_wg_ifname_and_split_list(self):
        self.assertEqual(nv.wg_ifname("Home VPN (laptop)"), "wg-homevpnlapto")   # 12 characters after "wg-"
        self.assertLessEqual(len(nv.wg_ifname("x" * 40)), 15)
        self.assertEqual(nv.wg_ifname("!!!"), "wg-vpn")
        self.assertEqual(nv.split_list("10.0.0.2/32, fd00::2/128  1.1.1.1"), ["10.0.0.2/32", "fd00::2/128", "1.1.1.1"])

    def test_parse_edit_validation(self):
        with self.assertRaises(nv.Failure):
            nv.parse_edit({"type": "l2tp"}, False)                          # no name
        with self.assertRaises(nv.Failure):
            nv.parse_edit(edit(user={"color": "red"}), False)               # user keys need quickshell.
        with self.assertRaises(nv.Failure):
            nv.parse_edit(edit(data={"bad key": "x"}), False)
        with self.assertRaises(nv.Failure):
            nv.parse_edit(edit(secrets={"password": {"mode": "maybe", "value": ""}}), False)
        ok = nv.parse_edit(edit(data={"form:main:group": "staff"}), False)
        self.assertEqual(ok["data"]["form:main:group"], "staff")


class Cli(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = self.tmp.name
        self.state = os.path.join(d, "state.json")
        with open(self.state, "w") as f:
            json.dump({
                "types": [
                    {"name": "l2tp", "service": "org.freedesktop.NetworkManager.l2tp", "import": False},
                    {"name": "openvpn", "service": "org.freedesktop.NetworkManager.openvpn", "import": True},
                    {"name": "wireguard", "service": None, "import": True},
                ],
                "profiles": {"u-office": {k: v for k, v in l2tp(secrets={"password": "stored-pw-1"}).items() if k != "uuid"},
                             "u-openvpn": {k: v for k, v in openvpn().items() if k != "uuid"}},
                "imports": {"office.ovpn": {"name": "office", "type": "openvpn", "service": "org.freedesktop.NetworkManager.openvpn",
                                            "data": {"remote": "ovpn.example.com", "connection-type": "password"},
                                            "secrets": {}, "native": {}, "user": {}}},
            }, f)
        self.ovpn = os.path.join(d, "office.ovpn")
        with open(self.ovpn, "w") as f:
            f.write("client\n")
        self.nmcli = os.path.join(d, "nmcli")
        with open(self.nmcli, "w") as f:
            f.write(FAKE_NMCLI)
        os.chmod(self.nmcli, 0o755)
        self.args_file = os.path.join(d, "nmcli-args")
        self.passwd_file = os.path.join(d, "nmcli-passwd")
        self.log_file = os.path.join(d, "nmcli-log")
        self.env = dict(os.environ, NM_VPN_FAKE_STATE=self.state, NM_VPN_NMCLI_BIN=self.nmcli,
                        FAKE_NMCLI_ARGS=self.args_file, FAKE_NMCLI_PASSWD=self.passwd_file,
                        FAKE_NMCLI_LOG=self.log_file, NM_VPN_FRAMING_WAIT="0")
        self.env.pop("FAKE_NMCLI_FAIL", None)

    def tearDown(self):
        self.tmp.cleanup()

    def stored(self, uuid):
        with open(self.state) as f:
            return json.load(f)["profiles"][uuid]

    def set_state(self, **changes):
        with open(self.state) as f:
            st = json.load(f)
        st.update(changes)
        with open(self.state, "w") as f:
            json.dump(st, f)

    def set_profile_data(self, uuid, **data):
        with open(self.state) as f:
            st = json.load(f)
        st["profiles"][uuid]["data"].update(data)
        self.set_state(profiles=st["profiles"])

    def nmcli_calls(self):
        """"up" / "down" per nmcli call, in order."""
        if not os.path.exists(self.log_file):
            return []
        with open(self.log_file) as f:
            return ["down" if " down " in " " + ln else "up" for ln in f]

    def run_cli(self, cmd, req, **extra):
        p = subprocess.run([sys.executable, "-I", HELPER, cmd], input=req if isinstance(req, str) else json.dumps(req),
                           env=dict(self.env, **extra), capture_output=True, text=True, timeout=30)
        lines = [ln for ln in p.stdout.splitlines() if ln.strip()]
        self.assertEqual(len(lines), 1, p.stdout + p.stderr)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(lines[0])

    def test_types(self):
        r = self.run_cli("types", {})
        self.assertTrue(r["ok"])
        self.assertEqual([t["name"] for t in r["types"]], ["l2tp", "openvpn", "wireguard"])

    def test_get_never_returns_secret_values(self):
        r = self.run_cli("get", {"uuid": "u-office"})
        self.assertEqual(r["profile"]["secrets"], {"password": "save", "ipsec-psk": "ask"})
        self.assertNotIn("stored-pw-1", json.dumps(r))

    def test_get_unknown_uuid(self):
        r = self.run_cli("get", {"uuid": "nope"})
        self.assertFalse(r["ok"])
        self.assertIn("No VPN profile", r["error"])

    def test_add_then_store(self):
        r = self.run_cli("add", edit(name="New", secrets={"password": {"mode": "save", "value": "new-pw-2"},
                                                          "ipsec-psk": {"mode": "ask", "value": ""}}))
        self.assertTrue(r["ok"], r)
        s = self.stored(r["uuid"])
        self.assertEqual(s["data"]["password-flags"], "0")
        self.assertEqual(s["data"]["ipsec-psk-flags"], "2")
        self.assertEqual(s["secrets"], {"password": "new-pw-2"})

    def test_add_empty_save_is_not_required(self):
        r = self.run_cli("add", edit(secrets={"password": {"mode": "save", "value": ""}}))
        self.assertEqual(self.stored(r["uuid"])["data"]["password-flags"], "4")

    def test_add_unknown_type(self):
        r = self.run_cli("add", edit(type="fortisslvpn"))
        self.assertFalse(r["ok"])
        self.assertIn("not installed", r["error"])

    def test_update_empty_secret_keeps_stored(self):
        r = self.run_cli("update", edit(uuid="u-office", name="Renamed", secrets={"password": {"mode": "save", "value": ""}}))
        self.assertTrue(r["ok"], r)
        s = self.stored("u-office")
        self.assertEqual(s["name"], "Renamed")
        self.assertEqual(s["secrets"]["password"], "stored-pw-1")
        self.assertNotIn("user", s["data"])          # left out → removed
        self.assertIn("ipsec-psk-flags", s["data"])  # flags are never dropped

    def test_update_to_ask_drops_stored(self):
        self.run_cli("update", edit(uuid="u-office", secrets={"password": {"mode": "ask", "value": ""}}))
        s = self.stored("u-office")
        self.assertEqual(s["data"]["password-flags"], "2")
        self.assertNotIn("password", s["secrets"])

    def test_update_refuses_when_secrets_unreadable(self):
        with open(self.state) as f:
            st = json.load(f)
        st["profiles"]["u-office"]["secrets_unreadable"] = True
        with open(self.state, "w") as f:
            json.dump(st, f)
        before = self.stored("u-office")
        r = self.run_cli("update", edit(uuid="u-office", name="Renamed"))
        self.assertFalse(r["ok"])
        self.assertIn("Could not read the profile's saved secrets; nothing was changed. Try again.", r["error"])
        self.assertEqual(self.stored("u-office"), before)
        g = self.run_cli("get", {"uuid": "u-office"})     # get stays usable, key not leaked
        self.assertTrue(g["ok"], g)
        self.assertNotIn("secrets_unreadable", json.dumps(g))

    def test_update_type_mismatch(self):
        r = self.run_cli("update", edit(uuid="u-office", type="openvpn"))
        self.assertFalse(r["ok"])

    def test_import(self):
        r = self.run_cli("import", {"type": "openvpn", "path": self.ovpn})
        self.assertTrue(r["ok"], r)
        self.assertEqual(self.stored(r["uuid"])["type"], "openvpn")

    def test_import_missing_file(self):
        r = self.run_cli("import", {"type": "openvpn", "path": self.ovpn + ".nope"})
        self.assertFalse(r["ok"])
        self.assertIn("No such file", r["error"])

    def test_connect_needs_ask_secrets_first(self):
        r = self.run_cli("connect", {"uuid": "u-office"})
        self.assertEqual(r, {"ok": False, "need": ["ipsec-psk"], "type": "l2tp"})
        self.assertFalse(os.path.exists(self.args_file))   # nmcli never ran

    def test_connect_passes_secrets_on_a_pipe(self):
        r = self.run_cli("connect", {"uuid": "u-office", "secrets": {"ipsec-psk": "psk-secret-3"}})
        self.assertEqual(r, {"ok": True})
        with open(self.args_file) as f:
            args = f.read()
        self.assertNotIn("psk-secret-3", args)
        self.assertIn("passwd-file", args)
        self.assertIn("u-office", args)
        with open(self.passwd_file) as f:
            self.assertEqual(f.read(), "vpn.secrets.ipsec-psk:psk-secret-3\n")

    def test_connect_asks_missing_openvpn_username(self):
        r = self.run_cli("connect", {"uuid": "u-openvpn"})
        self.assertEqual(r, {"ok": False, "need": ["username", "password"], "type": "openvpn"})
        self.assertFalse(os.path.exists(self.args_file))   # nmcli never ran

    def test_connect_saves_openvpn_username_then_connects(self):
        r = self.run_cli("connect", {"uuid": "u-openvpn", "data": {"username": "andrea.sergi"},
                                     "secrets": {"password": "pw-1"}})
        self.assertEqual(r, {"ok": True})
        self.assertEqual(self.stored("u-openvpn")["data"]["username"], "andrea.sergi")
        with open(self.passwd_file) as f:
            self.assertEqual(f.read(), "vpn.secrets.password:pw-1\n")
        # The next connect asks for both again, with the username filled in.
        r = self.run_cli("connect", {"uuid": "u-openvpn"})
        self.assertEqual(r, {"ok": False, "need": ["username", "password"], "type": "openvpn",
                             "values": {"username": "andrea.sergi"}})

    def test_connect_can_change_a_saved_username(self):
        self.set_profile_data("u-openvpn", username="jjjjjjjj")
        r = self.run_cli("connect", {"uuid": "u-openvpn", "data": {"username": "andrea.sergi"},
                                     "secrets": {"password": "pw-1"}})
        self.assertEqual(r, {"ok": True})
        self.assertEqual(self.stored("u-openvpn")["data"]["username"], "andrea.sergi")

    def test_rejected_login_asks_again_after_one_attempt(self):
        self.set_state(login_rejections=1)
        r = self.run_cli("connect", {"uuid": "u-openvpn", "data": {"username": "alice"}, "secrets": {"password": "bad-pw"}})
        self.assertEqual(r, {"ok": False, "need": ["username", "password"], "type": "openvpn",
                             "values": {"username": "alice"}, "error": nv.LOGIN_REJECTED})
        self.assertEqual(self.nmcli_calls(), ["up"])       # never hammer the server with the same password
        self.assertNotIn("bad-pw", json.dumps(r))

    def test_rejected_login_restores_the_route_mode(self):
        self.set_state(login_rejections=1)
        self.run_cli("connect", {"uuid": "u-openvpn", "mode": "split", "data": {"username": "alice"}, "secrets": {"password": "x"}})
        self.assertEqual(self.stored("u-openvpn")["native"]["ipv4.never-default"], "no")

    def test_rejected_saved_login_says_to_edit_the_profile(self):
        self.run_cli("update", edit(uuid="u-office", secrets={"ipsec-psk": {"mode": "save", "value": "p"}}))
        self.set_state(login_rejections=1)
        r = self.run_cli("connect", {"uuid": "u-office"})
        self.assertEqual(r, {"ok": False, "error": nv.SAVED_LOGIN_REJECTED})

    def test_a_failed_connect_is_not_retried(self):
        r = self.run_cli("connect", {"uuid": "u-openvpn", "data": {"username": "alice"}, "secrets": {"password": "p"}},
                         FAKE_NMCLI_FAIL="boom")
        self.assertFalse(r["ok"])
        self.assertEqual(self.nmcli_calls(), ["up"])

    CONNECT = {"uuid": "u-openvpn", "data": {"username": "alice"}, "secrets": {"password": "pw-1"}}

    def test_unused_compression_is_turned_off_and_reconnected(self):
        self.set_profile_data("u-openvpn", **{"comp-lzo": "adaptive"})
        self.set_state(evidence=[[0, ["Initialization Sequence Completed", "Bad LZO decompression header byte: 42"]]])
        r = self.run_cli("connect", self.CONNECT)
        self.assertEqual(r, {"ok": True, "note": nv.COMPRESSION_OFF})
        self.assertNotIn("comp-lzo", self.stored("u-openvpn")["data"])
        self.assertEqual(self.nmcli_calls(), ["up", "down", "up"])
        with open(self.passwd_file) as f:
            self.assertEqual(f.read(), "vpn.secrets.password:pw-1\n")      # the reconnect signs in again

    def test_compression_the_server_uses_is_kept(self):
        self.set_profile_data("u-openvpn", **{"comp-lzo": "adaptive"})
        self.set_state(evidence=[[300, ["Initialization Sequence Completed"]]])
        self.assertEqual(self.run_cli("connect", self.CONNECT), {"ok": True})
        self.assertEqual(self.stored("u-openvpn")["data"]["comp-lzo"], "adaptive")
        self.assertEqual(self.nmcli_calls(), ["up"])

    def test_compression_is_kept_without_proof(self):
        for evidence in ([0, []], [0, ["Initialization Sequence Completed"]]):    # unreadable journal; a quiet tunnel
            self.set_profile_data("u-openvpn", **{"comp-lzo": "adaptive"})
            self.set_state(evidence=[evidence])
            self.assertEqual(self.run_cli("connect", self.CONNECT), {"ok": True})
            self.assertEqual(self.stored("u-openvpn")["data"]["comp-lzo"], "adaptive")

    def test_cancelling_during_the_compression_check_stays_disconnected(self):
        self.set_profile_data("u-openvpn", **{"comp-lzo": "adaptive"})
        self.set_state(evidence=[[None, []]])
        r = self.run_cli("connect", self.CONNECT)
        self.assertEqual(r, {"ok": False, "error": "Disconnected"})
        self.assertEqual(self.nmcli_calls(), ["up"])

    def test_connect_rejects_non_username_data(self):
        r = self.run_cli("connect", {"uuid": "u-openvpn", "data": {"username": "alice", "remote": "x"},
                                     "secrets": {"password": "pw-1"}})
        self.assertFalse(r["ok"])
        self.assertIn("cannot set remote when connecting", r["error"])

    def test_connect_rejects_data_for_other_types(self):
        r = self.run_cli("connect", {"uuid": "u-office", "data": {"username": "x"},
                                     "secrets": {"ipsec-psk": "p"}})
        self.assertFalse(r["ok"])
        self.assertIn("cannot set data when connecting", r["error"])

    def test_connect_empty_openvpn_username_is_asked_again(self):
        r = self.run_cli("connect", {"uuid": "u-openvpn", "data": {"username": "  "},
                                     "secrets": {"password": "pw-1"}})
        self.assertEqual(r, {"ok": False, "need": ["username"], "type": "openvpn"})

    def test_connect_without_ask_secrets_has_no_passwd_file(self):
        self.run_cli("update", edit(uuid="u-office", secrets={"ipsec-psk": {"mode": "save", "value": "p"}}))
        self.assertEqual(self.run_cli("connect", {"uuid": "u-office"}), {"ok": True})
        with open(self.args_file) as f:
            self.assertNotIn("passwd-file", f.read())

    def test_connect_error_is_scrubbed(self):
        r = self.run_cli("connect", {"uuid": "u-office", "secrets": {"ipsec-psk": "psk-secret-3"}},
                         FAKE_NMCLI_FAIL="rejected psk-secret-3")
        self.assertFalse(r["ok"])
        self.assertEqual(r["error"], "Connection activation failed: rejected ***")

    def saved_psk(self):
        self.run_cli("update", edit(uuid="u-office",
            secrets={"ipsec-psk": {"mode": "save", "value": "p"}}))

    def test_connect_mode_split_sets_never_default_yes(self):
        self.saved_psk()
        self.assertEqual(self.run_cli("connect", {"uuid": "u-office", "mode": "split"}), {"ok": True})
        self.assertEqual(self.stored("u-office")["native"]["ipv4.never-default"], "yes")
        self.assertEqual(self.stored("u-office")["native"]["ipv6.never-default"], "yes")

    def test_connect_mode_full_sets_never_default_no(self):
        self.saved_psk()
        with open(self.state) as f:
            st = json.load(f)
        st["profiles"]["u-office"]["native"]["ipv4.never-default"] = "yes"
        with open(self.state, "w") as f:
            json.dump(st, f)
        self.assertEqual(self.run_cli("connect", {"uuid": "u-office", "mode": "full"}), {"ok": True})
        self.assertEqual(self.stored("u-office")["native"]["ipv4.never-default"], "no")
        self.assertEqual(self.stored("u-office")["native"]["ipv6.never-default"], "no")

    def test_connect_without_mode_leaves_profile_unchanged(self):
        self.saved_psk()
        with open(self.state) as f:
            st = json.load(f)
        st["profiles"]["u-office"]["native"]["ipv4.never-default"] = "yes"
        with open(self.state, "w") as f:
            json.dump(st, f)
        self.assertEqual(self.run_cli("connect", {"uuid": "u-office"}), {"ok": True})
        self.assertEqual(self.stored("u-office")["native"]["ipv4.never-default"], "yes")

    def test_connect_empty_mode_leaves_profile_unchanged(self):
        self.saved_psk()
        with open(self.state) as f:
            st = json.load(f)
        st["profiles"]["u-office"]["native"]["ipv4.never-default"] = "yes"
        with open(self.state, "w") as f:
            json.dump(st, f)
        self.assertEqual(self.run_cli("connect", {"uuid": "u-office", "mode": ""}), {"ok": True})
        self.assertEqual(self.stored("u-office")["native"]["ipv4.never-default"], "yes")

    def test_connect_mode_is_not_applied_when_secrets_are_missing(self):
        r = self.run_cli("connect", {"uuid": "u-office", "mode": "split"})
        self.assertEqual(r, {"ok": False, "need": ["ipsec-psk"], "type": "l2tp"})
        self.assertEqual(self.stored("u-office")["native"]["ipv4.never-default"], "no")

    def test_connect_rejects_bad_mode(self):
        r = self.run_cli("connect", {"uuid": "u-office", "mode": "both"})
        self.assertFalse(r["ok"])
        self.assertIn("mode must be full or split", r["error"])
        self.assertFalse(os.path.exists(self.args_file))

    def test_connect_mode_failure_restores_previous(self):
        self.saved_psk()
        with open(self.state) as f:
            st = json.load(f)
        st["profiles"]["u-office"]["native"]["ipv4.never-default"] = "yes"
        with open(self.state, "w") as f:
            json.dump(st, f)
        r = self.run_cli("connect", {"uuid": "u-office", "mode": "full"},
                         FAKE_NMCLI_FAIL="boom")
        self.assertFalse(r["ok"])
        self.assertEqual(self.stored("u-office")["native"]["ipv4.never-default"], "yes")
        self.assertEqual(self.stored("u-office")["native"]["ipv6.never-default"], "yes")

    def test_bad_json(self):
        r = self.run_cli("get", "not json")
        self.assertFalse(r["ok"])
        self.assertIn("not JSON", r["error"])

    def test_usage(self):
        p = subprocess.run([sys.executable, "-I", HELPER], input="", env=self.env, capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 2)
        self.assertFalse(json.loads(p.stdout.strip())["ok"])


if __name__ == "__main__":
    unittest.main()
