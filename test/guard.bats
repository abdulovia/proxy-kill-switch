# `pks guard` end to end, one round at a time, against the doubles of the
# network. The Firefox of the protected profile is stood in for by a sleep that
# ps and lsof report as that Firefox: what the guard closes is that sleep, and
# nothing else on the machine is touched.

load 'lib/stub'

FAKE_PID=""

setup() {
  stub_start
}

teardown() {
  if [ -n "$FAKE_PID" ]; then
    kill "$FAKE_PID" 2>/dev/null
    wait "$FAKE_PID" 2>/dev/null || true
  fi
  stub_stop
}

allowed() { # the exit is the one that is allowed
  stub_trace trace 198.51.100.7 DE
}

profile_dir() { # where the protected profile of this test lives
  printf '%s\n' "$(dirname "$PKS_CONFIG")/profiles/firefox-DE"
}

profile_start() { # $1 — prefs.js to give the profile: "clean" matches the config, "drift" has the proxy off
  local dir prefs
  dir="$(profile_dir)"
  mkdir -p "$dir"
  if [ "$1" = clean ]; then
    prefs="$BATS_TEST_TMPDIR/prefs.js"
    sed "s/\"network.proxy.socks_port\", 1080/\"network.proxy.socks_port\", $PORT/" "$BATS_TEST_DIRNAME/fixtures/profiles/firefox-DE/prefs.js" >"$prefs"
  else
    prefs="$BATS_TEST_DIRNAME/fixtures/proxy-off/firefox-DE/prefs.js"
  fi
  cp "$prefs" "$dir/prefs.js"
  /bin/sleep 600 >/dev/null 2>&1 &
  FAKE_PID=$!
  # ps and lsof answer as if that process were the Firefox of the protected profile.
  cat >"$STUB_DIR/bin/ps" <<EOF
#!/bin/bash
case " \$* " in
  *" -axo pid=,comm="*) printf '%s /Applications/Firefox.app/Contents/MacOS/firefox\n' "$FAKE_PID" ;;
  *" -o pid=,command= -p "*) printf '%s /Applications/Firefox.app/Contents/MacOS/firefox --profile %s\n' "$FAKE_PID" "$dir" ;;
esac
exit 0
EOF
  printf '#!/bin/bash\nexit 1\n' >"$STUB_DIR/bin/lsof"
  chmod +x "$STUB_DIR/bin/ps" "$STUB_DIR/bin/lsof"
}

@test "no config: 2" {
  run "$GUARD" run --once
  [ "$status" -eq 2 ]
  [[ "$output" == "pks: there is no config at $PKS_CONFIG"* ]]
}

@test "an unknown option: 2" {
  proxy_config
  run "$GUARD" run --nope
  [ "$status" -eq 2 ]
}

@test "one round, the proxy down: offline, and nothing is closed" {
  PORT=9
  proxy_config
  run "$GUARD" run --once --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"start: country DE, via proxy socks5://127.0.0.1:9, dry-run=1"* ]]
  [[ "$output" == *"state: init → offline — the proxy is not reachable"* ]]
  [[ "$output" != *"would close"* ]]
}

@test "one round, the exit allowed: ok" {
  standin_start
  proxy_config
  allowed
  run "$GUARD" run --once
  [ "$status" -eq 0 ]
  [[ "$output" == *"state: init → ok — exit 198.51.100.7 (DE)"* ]]
}

@test "another country: a leak by the exit" {
  standin_start
  proxy_config
  stub_trace trace 198.51.100.7 FR
  run "$GUARD" run --once --dry-run
  [[ "$output" == *"state: init → leak — the exit is in FR (198.51.100.7)"* ]]
}

@test "another address than the pinned one: a leak by the exit" {
  standin_start
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'EXIT_IP4="192.0.2.44"'
  allowed
  run "$GUARD" run --once --dry-run
  [[ "$output" == *"state: init → leak — the exit address 198.51.100.7 is not one of those pinned in the config"* ]]
}

@test "no answer from the exit: offline" {
  standin_start
  proxy_config
  stub_fail trace
  stub_no_wait
  run "$GUARD" run --once
  [[ "$output" == *"state: init → offline — the exit does not answer"* ]]
}

@test "the proxy is named without its credentials" {
  standin_start
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://user:secret@127.0.0.1:$PORT\""
  allowed
  run "$GUARD" run --once
  [[ "$output" == *"via proxy socks5://***@127.0.0.1:$PORT"* ]]
  [[ "$output" != *secret* ]]
  run "$GUARD" status
  [ "$status" -eq 0 ]
  [[ "$output" == *"Proxy:        socks5://***@127.0.0.1:$PORT (reachable)"* ]]
  [[ "$output" != *secret* ]]
}

@test "a profile whose proxy was switched off: the dry run says it would close it" {
  standin_start
  proxy_config
  allowed
  profile_start drift
  run "$GUARD" run --once --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"state: init → leak — the profile's proxy, or its WebRTC proxy-only mode, is switched off"* ]]
  [[ "$output" == *"dry-run: would close the protected profile (pid $FAKE_PID)"* ]]
  kill -0 "$FAKE_PID"
  [ -f "$(profile_dir)/prefs.js" ]
}

@test "and the real run closes it, and moves the changed preferences aside" {
  standin_start
  proxy_config
  allowed
  profile_start drift
  run "$GUARD" run --once
  [ "$status" -eq 0 ]
  [[ "$output" == *"closing the protected profile (pid $FAKE_PID)"* ]]
  wait "$FAKE_PID" 2>/dev/null || true
  run kill -0 "$FAKE_PID"
  [ "$status" -ne 0 ]
  [ ! -e "$(profile_dir)/prefs.js" ]
  ls "$(profile_dir)" | grep -q '^prefs\.js\.drift-'
}

@test "a profile with its preferences in place is left alone" {
  standin_start
  proxy_config
  allowed
  profile_start clean
  run "$GUARD" run --once
  [ "$status" -eq 0 ]
  [[ "$output" == *"state: init → ok — exit 198.51.100.7 (DE)"* ]]
  [[ "$output" != *"closing"* ]]
  kill -0 "$FAKE_PID"
  [ -f "$(profile_dir)/prefs.js" ]
}

@test "through a tunnel: the route outside it is a leak" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  stub_answer route "interface: en0"
  run "$GUARD" run --once --dry-run
  [[ "$output" == *"state: init → leak — the route goes outside the tunnel (en0)"* ]]
}

@test "through a tunnel: no default route is offline" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  run "$GUARD" run --once
  [[ "$output" == *"state: init → offline — there is no default route"* ]]
}

@test "through a tunnel: the tunnel up and the exit allowed" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  stub_answer route "interface: utun4"
  allowed
  run "$GUARD" run --once
  [[ "$output" == *"start: country DE, by the system route"* ]]
  [[ "$output" == *"state: init → ok — exit 198.51.100.7 (DE)"* ]]
}

@test "status says what the guard sees" {
  standin_start
  proxy_config
  allowed
  run "$GUARD" status
  [ "$status" -eq 0 ]
  [[ "$output" == *"Config:       country DE, time zone Europe/Berlin"* ]]
  [[ "$output" == *"Exit:         ok — exit 198.51.100.7 (DE)"* ]]
  [[ "$output" == *"Profile:      not running"* ]]
  [[ "$output" == *"launchd:      the agent is not loaded"* ]]
  [[ "$output" == *"Browser:      the default is an unknown browser"* ]]
}

@test "status, the proxy down: says so at once, and asks nothing of the exit" {
  PORT=9
  proxy_config
  allowed
  stub_no_wait
  run "$GUARD" status
  [ "$status" -eq 0 ]
  [[ "$output" == *"Proxy:        socks5://127.0.0.1:9 (NOT REACHABLE)"* ]]
  [[ "$output" == *"Exit:         offline — the proxy is not reachable"* ]]
  run stub_called www.cloudflare.com
  [ "$status" -ne 0 ]
}

@test "status through a tunnel: says where the route goes" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  allowed
  stub_answer route "interface: en0"
  run "$GUARD" status
  [[ "$output" == *"Route:        en0 — OUTSIDE THE TUNNEL"* ]]
  [[ "$output" == *"Exit:         ok — exit 198.51.100.7 (DE)"* ]]
  stub_answer route "interface: utun4"
  run "$GUARD" status
  [[ "$output" == *"Route:        utun4 — through the tunnel"* ]]
}

@test "the config is read again when its file changes" {
  standin_start
  proxy_config
  allowed
  PKS_FAST=1 "$GUARD" run >"$BATS_TEST_TMPDIR/out" 2>&1 &
  guard_pid=$!
  sleep 1.5
  config_write 'COUNTRY="FR"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\""
  sleep 2.5
  kill "$guard_pid" 2>/dev/null
  wait "$guard_pid" 2>/dev/null || true
  grep -q "config read again: country FR" "$BATS_TEST_TMPDIR/out"
  grep -q "state: ok → leak — the exit is in DE (198.51.100.7)" "$BATS_TEST_TMPDIR/out"
}

@test "a config that cannot be read closes the profile, and is read again once it can" {
  standin_start
  proxy_config
  allowed
  profile_start clean
  PKS_FAST=1 "$GUARD" run >"$BATS_TEST_TMPDIR/out" 2>&1 &
  guard_pid=$!
  sleep 1.5
  printf 'COUNTRY="DE"\nBROKEN\n' >"$PKS_CONFIG"
  sleep 3.5
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\""
  sleep 7
  kill "$guard_pid" 2>/dev/null
  wait "$guard_pid" 2>/dev/null || true
  grep -q "config unreadable: $PKS_CONFIG:2: the value of BROKEN goes in double quotes" "$BATS_TEST_TMPDIR/out"
  grep -q "closing the protected profile (pid $FAKE_PID)" "$BATS_TEST_TMPDIR/out"
  grep -q "state: ok → offline — config unreadable" "$BATS_TEST_TMPDIR/out"
  grep -q "config read again: country DE" "$BATS_TEST_TMPDIR/out"
  grep -q "state: offline → ok — exit 198.51.100.7 (DE)" "$BATS_TEST_TMPDIR/out"
}

@test "a log that grew too large is rotated" {
  standin_start
  proxy_config
  allowed
  mkdir -p "$(dirname "$PKS_LOG")"
  dd if=/dev/zero of="$PKS_LOG" bs=1048576 count=2 2>/dev/null
  run "$GUARD" run --once
  [ "$status" -eq 0 ]
  [ -e "$PKS_LOG.1" ]
  [ ! -s "$PKS_LOG" ]
}
