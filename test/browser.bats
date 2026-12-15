# `pks browser` end to end: Firefox is stood in for by a script that says what
# it was started with, the network by the doubles.

load 'lib/stub'

# run --separate-stderr: what the check says and what Firefox says are told apart.
bats_require_minimum_version 1.5.0

setup() {
  stub_start
}

teardown() {
  stub_stop
}

allowed() { # the exit is the one that is allowed
  stub_trace trace 198.51.100.7 DE
  stub_answer ipify 198.51.100.7
}

profile() { # where the protected profile of this test lives
  printf '%s\n' "$(dirname "$PKS_CONFIG")/profiles/firefox-DE"
}

browser_config() { # $1 — PROXY, the rest further lines of the config; Firefox is a script that says what it was started with
  local proxy="$1"
  shift
  cat >"$BATS_TEST_TMPDIR/firefox" <<'EOF'
#!/bin/bash
printf 'TZ=%s\n' "$TZ"
printf 'arg=%s\n' "$@"
EOF
  chmod +x "$BATS_TEST_TMPDIR/firefox"
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"$proxy\"" "FIREFOX_BIN=\"$BATS_TEST_TMPDIR/firefox\"" "$@"
}

@test "no Firefox where FIREFOX_BIN points: 2" {
  standin_start
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" "FIREFOX_BIN=\"$BATS_TEST_TMPDIR/none\""
  run "$BROWSER"
  [ "$status" -eq 2 ]
  [[ "$output" == "pks: FIREFOX_BIN: $BATS_TEST_TMPDIR/none is not an executable file"* ]]
}

@test "a proxy with credentials: 2 — Firefox cannot use them" {
  standin_start
  browser_config "socks5://user:secret@127.0.0.1:$PORT"
  run "$BROWSER"
  [ "$status" -eq 2 ]
  [ "$output" = "pks: PROXY carries credentials, and Firefox cannot use them: point PROXY at a local proxy that needs none" ]
}

@test "the exit not confirmed: the profile is not opened" {
  standin_start
  browser_config "socks5://127.0.0.1:$PORT"
  stub_trace trace 198.51.100.7 FR
  stub_answer ipify 198.51.100.7
  run "$BROWSER"
  [ "$status" -eq 1 ]
  [ "${lines[${#lines[@]} - 1]}" = "pks: the exit is not confirmed — make 'pks check' pass first" ]
  [[ "$output" != *"arg="* ]]
}

@test "the exit allowed: Firefox starts with the profile, in the time zone of the exit" {
  standin_start
  browser_config "socks5://127.0.0.1:$PORT"
  allowed
  # What the check says goes to stderr: stdout is Firefox's alone.
  run --separate-stderr "$BROWSER"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "TZ=Europe/Berlin" ]
  [ "${lines[1]}" = "arg=--new-instance" ]
  [ "${lines[2]}" = "arg=--profile" ]
  [ "${lines[3]}" = "arg=$(profile)" ]
  [[ "$output" != *"Result:"* ]]
  [[ "$stderr" == *"Result: fine"* ]]
}

@test "the profile has the proxy, the WebRTC lines and nothing else of this computer" {
  standin_start
  browser_config "socks5://127.0.0.1:$PORT"
  allowed
  run "$BROWSER"

  grep -qx 'user_pref("network.proxy.type", 1);' "$(profile)/user.js"
  grep -qx 'user_pref("network.proxy.socks", "127.0.0.1");' "$(profile)/user.js"
  grep -qx "user_pref(\"network.proxy.socks_port\", $PORT);" "$(profile)/user.js"
  grep -qx 'user_pref("network.proxy.socks_remote_dns", true);' "$(profile)/user.js"
  grep -qx 'user_pref("media.peerconnection.ice.proxy_only_if_behind_proxy", true);' "$(profile)/user.js"
  grep -qx 'user_pref("media.peerconnection.ice.no_host", true);' "$(profile)/user.js"
  grep -qx 'user_pref("geo.enabled", false);' "$(profile)/user.js"
  grep -qx 'user_pref("intl.accept_languages", "en-US, en");' "$(profile)/user.js"
  grep -qx 'user_pref("intl.locale.requested", "en-US");' "$(profile)/user.js"
  grep -qx 'user_pref("browser.search.region", "DE");' "$(profile)/user.js"
  grep -qx 'user_pref("toolkit.telemetry.enabled", false);' "$(profile)/user.js"
  [ "$(stat -f %Lp "$(profile)")" = 700 ]
  [ "$(stat -f %Lp "$(profile)/user.js")" = 600 ]
  [ "$(ls -A "$(profile)")" = user.js ]
}

@test "the languages come from the config" {
  standin_start
  browser_config "socks5://127.0.0.1:$PORT" 'LANGS="de-DE, de, en-US, en"' 'UI_LANG="de"'
  allowed
  run "$BROWSER"
  [ "$status" -eq 0 ]
  grep -qx 'user_pref("intl.accept_languages", "de-DE, de, en-US, en");' "$(profile)/user.js"
  grep -qx 'user_pref("intl.locale.requested", "de");' "$(profile)/user.js"
}

@test "the addresses go to Firefox as they were given" {
  standin_start
  browser_config "http://127.0.0.1:$PORT"
  allowed
  run --separate-stderr "$BROWSER" "https://www.example.com/a b" https://www.example.com/c
  [ "$status" -eq 0 ]
  [ "${lines[4]}" = "arg=https://www.example.com/a b" ]
  [ "${lines[5]}" = "arg=https://www.example.com/c" ]
}

@test "an http proxy: the HTTP lines" {
  standin_start
  browser_config "http://127.0.0.1:$PORT"
  allowed
  run "$BROWSER"
  [ "$status" -eq 0 ]
  grep -qx 'user_pref("network.proxy.http", "127.0.0.1");' "$(profile)/user.js"
  grep -qx "user_pref(\"network.proxy.ssl_port\", $PORT);" "$(profile)/user.js"
  if grep -q 'network.proxy.socks"' "$(profile)/user.js"; then return 1; fi
}

@test "through a tunnel: no proxy lines, the WebRTC ones are there" {
  browser_config ""
  stub_answer route "interface: utun4"
  allowed
  stub_fail trace6
  stub_answer dig '"203.0.113.53"'
  stub_answer ipinfo DE
  run --separate-stderr "$BROWSER"
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "arg=--new-instance" ]
  grep -qx 'user_pref("media.peerconnection.ice.proxy_only_if_behind_proxy", true);' "$(profile)/user.js"
  if grep -q 'network.proxy\.' "$(profile)/user.js"; then return 1; fi
}

@test "the URL handler: an application that hands links to the protected profile" {
  standin_start
  browser_config "socks5://127.0.0.1:$PORT"
  # The handler goes to ~/Applications of a HOME of this test. LaunchServices is
  # stood in for: registering is the one step that would reach the whole machine.
  home="$BATS_TEST_TMPDIR/home"
  mkdir -p "$home"
  cat >"$STUB_DIR/bin/lsregister" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >>"$STUB_DIR/lsregister"
EOF
  chmod +x "$STUB_DIR/bin/lsregister"
  app="$home/Applications/Proxy Kill Switch Browser.app"
  plist="$app/Contents/Info.plist"
  run env HOME="$home" PKS_LSREGISTER="$STUB_DIR/bin/lsregister" "$BROWSER" install-handler
  [ "$status" -eq 0 ]
  [ -d "$app" ]
  [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" = io.github.abdulovia.proxy-kill-switch.browser ]
  /usr/libexec/PlistBuddy -c 'Print :CFBundleURLTypes:0' "$plist" | tr -d '\n ' | grep -qF 'CFBundleURLSchemes=Array{httphttps}'
  [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$plist")" = droplet ] # no icon of Firefox next to the stand-in: the template's stays
  codesign --verify --deep --strict "$app"
  osadecompile "$app/Contents/Resources/Scripts/main.scpt" | grep -qF -- "quoted form of \"$ROOT/bin/proxy-kill-switch\" & \" browser\""
  [ "$(cat "$STUB_DIR/lsregister")" = "-f $app" ]
  run env HOME="$home" PKS_LSREGISTER="$STUB_DIR/bin/lsregister" "$BROWSER" remove-handler
  [ "$status" -eq 0 ]
  [ ! -e "$app" ]
  [ "$(tail -n 1 "$STUB_DIR/lsregister")" = "-u $app" ]
}

@test "the URL handler carries the icon of Firefox when Firefox has one next to it" {
  standin_start
  # A Firefox in its bundle: the executable where Firefox keeps it, an icon next to it.
  bin="$BATS_TEST_TMPDIR/Firefox.app/Contents/MacOS/firefox"
  mkdir -p "$(dirname "$bin")" "$BATS_TEST_TMPDIR/Firefox.app/Contents/Resources"
  printf '#!/bin/bash\necho\n' >"$bin"
  chmod +x "$bin"
  echo "an icon" >"$BATS_TEST_TMPDIR/Firefox.app/Contents/Resources/firefox.icns"
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" "FIREFOX_BIN=\"$bin\""
  home="$BATS_TEST_TMPDIR/home"
  run env HOME="$home" PKS_LSREGISTER=/usr/bin/true "$BROWSER" install-handler
  [ "$status" -eq 0 ]
  app="$home/Applications/Proxy Kill Switch Browser.app"
  [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$app/Contents/Info.plist")" = app ]
  [ "$(cat "$app/Contents/Resources/app.icns")" = "an icon" ]
  codesign --verify --deep --strict "$app"
}

profile_runs_double() { # $1 — a profile that runs, the part after firefox- of its directory: ps says its directory is in the arguments of a Firefox process
  local dir
  dir="$(dirname "$(profile)")/firefox-$1"
  cat >"$STUB_DIR/bin/ps" <<EOF
#!/bin/bash
case " \$* " in
  *" -axo pid=,comm="*) echo "4242 /Applications/Firefox.app/Contents/MacOS/firefox" ;;
  *" -o pid=,command= -p "*) echo "4242 /Applications/Firefox.app/Contents/MacOS/firefox --profile $dir" ;;
esac
EOF
  printf '#!/bin/bash\nexit 1\n' >"$STUB_DIR/bin/lsof"
  chmod +x "$STUB_DIR/bin/ps" "$STUB_DIR/bin/lsof"
}

@test "to the profile that runs, the addresses are forwarded: no second instance" {
  standin_start
  browser_config "socks5://127.0.0.1:$PORT"
  allowed
  profile_runs_double DE
  run --separate-stderr "$BROWSER" https://www.example.com/
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "TZ=Europe/Berlin" ]
  [ "${lines[1]}" = "arg=--profile" ]
  [ "${lines[2]}" = "arg=$(profile)" ]
  [ "${lines[3]}" = "arg=https://www.example.com/" ]
}

@test "a profile of another country that runs does not count: a new instance starts" {
  standin_start
  browser_config "socks5://127.0.0.1:$PORT"
  allowed
  profile_runs_double FR
  run --separate-stderr "$BROWSER"
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "arg=--new-instance" ]
}

@test "the lines of the binding are in prefs.js before the start, whatever was there" {
  standin_start
  browser_config "socks5://127.0.0.1:$PORT"
  allowed
  mkdir -p "$(profile)"
  cat >"$(profile)/prefs.js" <<'EOF'
user_pref("browser.startup.homepage", "about:blank");
user_pref("network.proxy.type", 0);
user_pref("network.proxy.socks_port", 1080);
EOF
  run "$BROWSER"
  [ "$status" -eq 0 ]
  f="$(profile)/prefs.js"
  grep -qx 'user_pref("browser.startup.homepage", "about:blank");' "$f"
  grep -qx 'user_pref("network.proxy.type", 1);' "$f"
  grep -qx "user_pref(\"network.proxy.socks_port\", $PORT);" "$f"
  if grep -q '1080\|proxy.type", 0' "$f"; then return 1; fi
  [ "$(grep -c 'network.proxy.socks_port' "$f")" = 1 ]
  [ "$(ls -A "$(profile)" | tr '\n' ' ')" = "prefs.js user.js " ]
}

@test "the URL handler can be built before there is a config" {
  standin_start
  browser_config "socks5://127.0.0.1:$PORT"
  printf 'FIREFOX_BIN="%s"\n' "$BATS_TEST_TMPDIR/firefox" >"$PKS_CONFIG"
  home="$BATS_TEST_TMPDIR/home"
  run env HOME="$home" PKS_LSREGISTER=/usr/bin/true "$BROWSER" install-handler
  [ "$status" -eq 0 ]
  [ -d "$home/Applications/Proxy Kill Switch Browser.app" ]
}

@test "the usage" {
  run "$BROWSER" --help
  [ "$status" -eq 0 ]
  [ "$output" = "usage: proxy-kill-switch browser [url…] | install-handler | remove-handler" ]
}
