#!/usr/bin/env bash
# Offscreen lifecycle smoke for AirPodsService: runs the checks in
# smoke/airpods-lifecycle.qml against a stub systemctl and a stub bluetoothctl.
# No real service, no real systemctl and no real AirPods are touched.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
root="$tmp/qs"
mkdir -p "$root"
cp -r "$here/../components" "$here/../services" "$here/../theme" "$root/"
cp "$here/smoke/airpods-lifecycle.qml" "$root/shell.qml"

mkdir -p "$tmp/bin" "$tmp/state"
# A leftover status file from a daemon that died before cleaning up, with a
# connected device and battery levels that would light the bar badge.
cat > "$tmp/status.json" <<'JSON'
{"schema_version":1,"connected":true,"device_name":"Stale AirPods","model_name":"AirPods 5","model_number":"A3439","is_pro_series":false,"is_headset":false,"supports_noise_off":true,"supports_noise_control":true,"supports_adaptive":false,"supports_conversational_awareness":false,"supports_one_bud_anc":false,"noise_mode":1,"adaptive_noise_level":50,"one_bud_anc_mode":false,"conversational_awareness":false,"ear_detection_behavior":0,"lid_state":2,"left":{"available":true,"charging":false,"in_ear":true,"level":11},"right":{"available":true,"charging":false,"in_ear":true,"level":12},"case":{"available":false,"charging":false,"level":0},"headset":{"available":false,"charging":false,"level":0}}
JSON
printf '%s\n' inactive > "$tmp/unit"

cat > "$tmp/bin/systemctl" <<'STUB'
#!/bin/sh
# Stand-in systemctl: logs start/stop, tracks the unit state, writes a status
# file on the first start, fails the second start and starts silently on the
# third (the timeout case). is-active reads the stub state for the service's
# liveness check.
verb="$2"
case "$verb" in
  start|stop) printf '%s\n' "$verb" >> "$AIRPODS_SYSTEMCTL_LOG" ;;
esac
case "$verb" in
  start)
    n=$(cat "$AIRPODS_SYSTEMCTL_COUNT" 2>/dev/null || echo 0)
    n=$((n + 1))
    printf '%s\n' "$n" > "$AIRPODS_SYSTEMCTL_COUNT"
    if [ "$n" -eq 1 ]; then
      printf '%s\n' active > "$AIRPODS_UNIT_STATE"
      printf '%s\n' '{"schema_version":1,"connected":false}' > "$AIRPODS_STATE"
      exit 0
    elif [ "$n" -eq 2 ]; then
      printf '%s\n' inactive > "$AIRPODS_UNIT_STATE"
      echo "stub: unit failed to start" >&2
      exit 1
    fi
    printf '%s\n' active > "$AIRPODS_UNIT_STATE"
    ;;
  stop)
    printf '%s\n' inactive > "$AIRPODS_UNIT_STATE"
    rm -f "$AIRPODS_STATE"
    ;;
  is-active)
    state=$(cat "$AIRPODS_UNIT_STATE" 2>/dev/null || echo inactive)
    printf '%s\n' "$state"
    [ "$state" = active ] || exit 3
    ;;
esac
exit 0
STUB
chmod +x "$tmp/bin/systemctl"

cat > "$tmp/bin/bluetoothctl" <<'STUB'
#!/bin/sh
# Stand-in bluetoothctl: a controller and no connected devices, so the real
# AirPods can never keep wantDaemon true.
case "$1" in
  show) printf 'Controller 00:00:00:00:00:00 stub\nPowered: yes\n' ;;
esac
exit 0
STUB
chmod +x "$tmp/bin/bluetoothctl"

: > "$tmp/systemctl.log"
printf '0\n' > "$tmp/systemctl.count"

HOME="$tmp" XDG_STATE_HOME="$tmp/state" PATH="$tmp/bin:$PATH" \
  AIRPODS_STATE="$tmp/status.json" \
  AIRPODS_UNIT_STATE="$tmp/unit" \
  AIRPODS_START_TIMEOUT_MS=500 \
  AIRPODS_SYSTEMCTL_LOG="$tmp/systemctl.log" \
  AIRPODS_SYSTEMCTL_COUNT="$tmp/systemctl.count" \
  QT_QPA_PLATFORM=offscreen timeout 90 \
  quickshell -p "$root/shell.qml" > "$tmp/log" 2>&1

grep -oE 'SMOKE (OK|FAIL|DONE).*' "$tmp/log"
fail=0
if grep -q 'SMOKE DONE failures=0' "$tmp/log"; then
  mapfile -t calls < "$tmp/systemctl.log"
  starts=$(grep -c '^start$' "$tmp/systemctl.log" || true)
  stops=$(grep -c '^stop$' "$tmp/systemctl.log" || true)
  if [[ ${#calls[@]} -lt 5 || ${calls[0]} != start || ${calls[1]} != stop ]]; then
    echo "FAIL the first open did not start once and the close did not stop: ${calls[*]}"
    fail=1
  fi
  if [[ "$starts" -ne 3 ]]; then
    echo "FAIL expected 3 starts (open, failed start, panel retry), got $starts: ${calls[*]}"
    fail=1
  fi
  if [[ "$stops" -ne 2 ]]; then
    echo "FAIL expected 2 stops (close, timeout), got $stops: ${calls[*]}"
    fail=1
  fi
  if [[ ${calls[-1]} != stop ]]; then
    echo "FAIL the final close did not stop the unit: ${calls[*]}"
    fail=1
  fi
  last_start=-1
  for i in "${!calls[@]}"; do
    [[ ${calls[$i]} == start ]] && last_start=$i
  done
  stop_after=0
  for ((i = last_start + 1; i < ${#calls[@]}; i++)); do
    [[ ${calls[$i]} == stop ]] && stop_after=1
  done
  if ((!stop_after)); then
    echo "FAIL no stop after the timed-out start: ${calls[*]}"
    fail=1
  fi
  if [[ -f "$tmp/status.json" ]]; then
    echo "FAIL a stale status file survived the smoke"
    fail=1
  fi
  ((fail)) || echo "OK   systemctl calls: ${calls[*]}"
else
  fail=1
fi
if ((fail)); then
  echo "--- quickshell log (errors) ---"
  grep -iE 'error|warn|unavailable|cannot|failed' "$tmp/log" | head -20
  exit 1
fi
echo "OK (AirPods lifecycle smoke tests)"
