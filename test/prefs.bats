# The comparison of a profile's prefs.js with the critical lines: what the
# guard closes a profile for.

load 'lib/stub'

FIXTURES="$BATS_TEST_DIRNAME/fixtures"

setup() {
  # shellcheck source=../../lib/pks-common.sh
  . "$ROOT/lib/pks-common.sh"
}

with_proxy() {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'PROXY="socks5://127.0.0.1:1080"'
  load_config
}

through_the_tunnel() {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  load_config
}

@test "what Firefox writes back from the generated user.js passes" {
  with_proxy
  PROFILE_DIR="$FIXTURES/profiles"
  run prefs_drift
  [ "$status" -eq 1 ]
}

@test "the proxy switched off is a change" {
  with_proxy
  PROFILE_DIR="$FIXTURES/proxy-off"
  run prefs_drift
  [ "$status" -eq 0 ]
}

@test "the WebRTC lines gone is a change" {
  with_proxy
  PROFILE_DIR="$FIXTURES/no-webrtc"
  run prefs_drift
  [ "$status" -eq 0 ]
}

@test "another port is a change" {
  with_proxy
  PROFILE_DIR="$BATS_TEST_TMPDIR/profiles"
  mkdir -p "$PROFILE_DIR/firefox-DE"
  sed 's/"network.proxy.socks_port", 1080/"network.proxy.socks_port", 1081/' "$FIXTURES/profiles/firefox-DE/prefs.js" >"$PROFILE_DIR/firefox-DE/prefs.js"
  run prefs_drift
  [ "$status" -eq 0 ]
}

@test "a line that appears twice counts as last written" {
  with_proxy
  PROFILE_DIR="$BATS_TEST_TMPDIR/profiles"
  mkdir -p "$PROFILE_DIR/firefox-DE"
  {
    cat "$FIXTURES/profiles/firefox-DE/prefs.js"
    echo 'user_pref("network.proxy.type", 0);'
  } >"$PROFILE_DIR/firefox-DE/prefs.js"
  run prefs_drift
  [ "$status" -eq 0 ]
}

@test "without a proxy only the WebRTC lines are compared" {
  through_the_tunnel
  PROFILE_DIR="$FIXTURES/tunnel-only"
  run prefs_drift
  [ "$status" -eq 1 ]
  PROFILE_DIR="$FIXTURES/profiles"
  run prefs_drift
  [ "$status" -eq 1 ]
  PROFILE_DIR="$FIXTURES/no-webrtc"
  run prefs_drift
  [ "$status" -eq 0 ]
}

@test "a profile without prefs.js has not written anything yet" {
  with_proxy
  PROFILE_DIR="$FIXTURES/empty"
  run prefs_drift
  [ "$status" -eq 1 ]
}
