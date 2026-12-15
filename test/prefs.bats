# The comparison of a profile's prefs.js with the critical lines: what the
# guard closes a profile for. Only the profiles that run are compared: ps and
# lsof say which ones do, and here they are doubles.

load 'lib/stub'

FIXTURES="$BATS_TEST_DIRNAME/fixtures"

setup() {
  stub_start
  # shellcheck source=../../lib/pks-common.sh
  . "$ROOT/lib/pks-common.sh"
}

teardown() {
  stub_stop
}

with_proxy() {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'PROXY="socks5://127.0.0.1:1080"'
  load_config
}

through_the_tunnel() {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  load_config
}

profiles_at() { # where the protected profiles of this test live: the library is told by two variables, one of them set when it was sourced
  PROFILE_DIR="$1"
  PROFILE_MARK="$PROFILE_DIR/firefox-"
}

runs() { # each argument — a profile that runs, the part after firefox- of its directory: ps says its directory is in the arguments of a Firefox process. "none": no Firefox runs
  local running="$*"
  [ "$running" != none ] || running=""
  cat >"$STUB_DIR/bin/ps" <<EOF
#!/bin/bash
case " \$* " in
  *" -axo pid=,comm="*) [ -z "$running" ] || echo "4242 /Applications/Firefox.app/Contents/MacOS/firefox" ;;
  *" -o pid=,command= -p "*)
    for d in $running; do echo "4242 /Applications/Firefox.app/Contents/MacOS/firefox --profile $PROFILE_DIR/firefox-\$d"; done ;;
esac
EOF
  printf '#!/bin/bash\nexit 1\n' >"$STUB_DIR/bin/lsof"
  chmod +x "$STUB_DIR/bin/ps" "$STUB_DIR/bin/lsof"
}

@test "what Firefox writes back from the generated user.js passes" {
  with_proxy
  profiles_at "$FIXTURES/profiles"
  runs DE
  drift=0
  prefs_drift && drift=1
  [ "$drift" -eq 0 ]
  [ -z "$DRIFT_PROFILES" ]
}

@test "the proxy switched off is a change, and the profile is named" {
  with_proxy
  profiles_at "$FIXTURES/proxy-off"
  runs DE
  drift=0
  prefs_drift && drift=1
  [ "$drift" -eq 1 ]
  [ "$DRIFT_PROFILES" = "DE " ]
}

@test "the WebRTC lines gone is a change" {
  with_proxy
  profiles_at "$FIXTURES/no-webrtc"
  runs DE
  run prefs_drift
  [ "$status" -eq 0 ]
}

@test "another port is a change" {
  with_proxy
  profiles_at "$BATS_TEST_TMPDIR/profiles"
  mkdir -p "$PROFILE_DIR/firefox-DE"
  sed 's/"network.proxy.socks_port", 1080/"network.proxy.socks_port", 1081/' "$FIXTURES/profiles/firefox-DE/prefs.js" >"$PROFILE_DIR/firefox-DE/prefs.js"
  runs DE
  run prefs_drift
  [ "$status" -eq 0 ]
}

@test "a line that appears twice counts as last written" {
  with_proxy
  profiles_at "$BATS_TEST_TMPDIR/profiles"
  mkdir -p "$PROFILE_DIR/firefox-DE"
  {
    cat "$FIXTURES/profiles/firefox-DE/prefs.js"
    echo 'user_pref("network.proxy.type", 0);'
  } >"$PROFILE_DIR/firefox-DE/prefs.js"
  runs DE
  run prefs_drift
  [ "$status" -eq 0 ]
}

@test "without a proxy only the WebRTC lines are compared" {
  through_the_tunnel
  profiles_at "$FIXTURES/tunnel-only"
  runs DE
  run prefs_drift
  [ "$status" -eq 1 ]
  profiles_at "$FIXTURES/no-webrtc"
  runs DE
  run prefs_drift
  [ "$status" -eq 0 ]
}

@test "a profile without prefs.js has not written anything yet" {
  with_proxy
  profiles_at "$FIXTURES/empty"
  runs DE
  run prefs_drift
  [ "$status" -eq 1 ]
}

@test "a profile that does not run is not compared: a backup copy may hold other lines" {
  with_proxy
  profiles_at "$BATS_TEST_TMPDIR/profiles"
  mkdir -p "$PROFILE_DIR/firefox-DE" "$PROFILE_DIR/firefox-DE.bak"
  cp "$FIXTURES/profiles/firefox-DE/prefs.js" "$PROFILE_DIR/firefox-DE/prefs.js"
  cp "$FIXTURES/proxy-off/firefox-DE/prefs.js" "$PROFILE_DIR/firefox-DE.bak/prefs.js"
  runs DE
  run prefs_drift
  [ "$status" -eq 1 ]
  runs none
  run prefs_drift
  [ "$status" -eq 1 ]
}

@test "a profile of another country that runs is compared as well, and named" {
  with_proxy
  profiles_at "$BATS_TEST_TMPDIR/profiles"
  mkdir -p "$PROFILE_DIR/firefox-FR"
  cp "$FIXTURES/no-webrtc/firefox-DE/prefs.js" "$PROFILE_DIR/firefox-FR/prefs.js"
  runs FR
  drift=0
  prefs_drift && drift=1
  [ "$drift" -eq 1 ]
  [ "$DRIFT_PROFILES" = "FR " ]
}

@test "the country of the config: the profile that runs is told by its directory" {
  with_proxy
  profiles_at "$BATS_TEST_TMPDIR/profiles"
  mkdir -p "$PROFILE_DIR/firefox-DE" "$PROFILE_DIR/firefox-FR"
  runs FR
  run profile_runs
  [ "$status" -eq 1 ]
  runs FR DE
  profile_runs
  runs none
  run profile_runs
  [ "$status" -eq 1 ]
}
