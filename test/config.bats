# The library on its own: the config, the pin, the defaults. Each test sources
# lib/pks-common.sh and calls a function. What load_config says is in
# CONFIG_ERROR, not on stdout: loads leaves the status in LOAD_STATUS.

load 'lib/stub'

setup() {
  mkdir -p "$(dirname "$PKS_CONFIG")"
  # shellcheck source=../../lib/pks-common.sh
  . "$ROOT/lib/pks-common.sh"
}

@test "a well-formed config is read" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'EXIT_IP4="198.51.100.7 203.0.113.9"' 'PROXY="socks5://127.0.0.1:1080"'
  loads
  [ "$LOAD_STATUS" -eq 0 ]
  [ "$COUNTRY" = DE ]
  [ "$TIMEZONE" = Europe/Berlin ]
  [ "$PROXY_HOST" = 127.0.0.1 ]
  [ "$PROXY_PORT" = 1080 ]
  [ "$EXIT_IP4" = "198.51.100.7 203.0.113.9" ]
}

@test "comments, empty lines and line ends from Windows are fine" {
  printf '# a comment\r\n\r\nCOUNTRY="DE"\r\nTIMEZONE="Europe/Berlin"\r\n' >"$PKS_CONFIG"
  loads
  [ "$LOAD_STATUS" -eq 0 ]
  [ "$COUNTRY" = DE ]
  [ "$TIMEZONE" = Europe/Berlin ]
}

@test "config.example is a config the tool accepts" {
  cp "$ROOT/config.example" "$PKS_CONFIG"
  loads
  [ "$LOAD_STATUS" -eq 0 ]
  [ "$COUNTRY" = DE ]
  [ "$PROXY_PORT" = 1080 ]
}

@test "a comment after the value is refused" {
  printf 'COUNTRY="DE" # two letters\nTIMEZONE="Europe/Berlin"\n' >"$PKS_CONFIG"
  loads
  refused "$PKS_CONFIG:1: nothing may follow the closing double quote of COUNTRY"
}

@test "a value without quotes is refused" {
  printf 'COUNTRY=DE\n' >"$PKS_CONFIG"
  loads
  refused "$PKS_CONFIG:1: the value of COUNTRY goes in double quotes"
}

@test "a value is taken as written: nothing in it runs" {
  config_write "COUNTRY=\"\$(touch $BATS_TEST_TMPDIR/run)\"" 'TIMEZONE="Europe/Berlin"'
  loads
  [ "$LOAD_STATUS" -eq 1 ]
  [ ! -e "$BATS_TEST_TMPDIR/run" ]
  config_write "COUNTRY=\$(touch $BATS_TEST_TMPDIR/run)" 'TIMEZONE="Europe/Berlin"'
  loads
  [ "$LOAD_STATUS" -eq 1 ]
  [ ! -e "$BATS_TEST_TMPDIR/run" ]
}

@test "a command instead of a line is refused, and not run" {
  config_write 'TIMEZONE="Europe/Berlin"' "touch \"$BATS_TEST_TMPDIR/run\"" 'COUNTRY="DE"'
  loads
  refused "$PKS_CONFIG:2: expected KEY=\"value\" or a comment"
  [ ! -e "$BATS_TEST_TMPDIR/run" ]
}

@test "a key that is not known stops the tool, by name and line" {
  config_write 'COUNTRY="DE"' 'TIMEZNE="Europe/Berlin"'
  loads
  refused "$PKS_CONFIG:2: unknown key TIMEZNE"
}

@test "the config has to exist" {
  loads
  refused "there is no config at $PKS_CONFIG"
}

@test "COUNTRY has to be two letters" {
  config_write 'TIMEZONE="Europe/Berlin"'
  loads
  refused "COUNTRY is not set to two letters"
  config_write 'COUNTRY="DEU"' 'TIMEZONE="Europe/Berlin"'
  loads
  refused "COUNTRY is not set to two letters"
}

@test "the country of the command line wins, in capitals" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  loads fr
  [ "$COUNTRY" = FR ]
  loads franconia
  refused "COUNTRY is not set to two letters"
}

@test "TIMEZONE has to be a zone that exists" {
  config_write 'COUNTRY="DE"'
  loads
  refused "TIMEZONE is not set"
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Nowhere"'
  loads
  refused "TIMEZONE: no such zone"
  config_write 'COUNTRY="DE"' 'TIMEZONE="../../etc"'
  loads
  refused "TIMEZONE: no such zone"
}

@test "a key that is set twice is refused, by its second line" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'COUNTRY="FR"'
  loads
  refused "$PKS_CONFIG:3: COUNTRY is set twice"
}

@test "EXIT_IP4 holds addresses, one or several" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'EXIT_IP4="198.51.100.7 203.0.113.9"'
  loads
  [ "$LOAD_STATUS" -eq 0 ]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'EXIT_IP4="198.51.100.7 not-an-address"'
  loads
  [ "$CONFIG_ERROR" = "EXIT_IP4: not-an-address is not an IPv4 address" ]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'EXIT_IP4="198.51.100.256"'
  loads
  refused "EXIT_IP4: 198.51.100.256 is not an IPv4 address"
}

@test "the values that reach the preferences of the profile are language codes only" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'LANGS="de-DE, de; id"'
  loads
  refused "LANGS and UI_LANG: language codes only"
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'LANGS="de-DE, de");user_pref(\"x\", 1);"'
  loads
  refused "$PKS_CONFIG:3: no double quotes inside the value of LANGS"
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'UI_LANG="en-US, de"'
  loads
  [ "$CONFIG_ERROR" = "UI_LANG: one language code, for example en-US" ]
}

@test "a CLASH_API with its route check needs ROUTE_HOSTS, and the other way round" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'ROUTE_HOSTS="www.example.com"'
  loads
  refused "ROUTE_HOSTS is checked through CLASH_API"
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'CLASH_API="http://127.0.0.1:9090/"'
  loads
  [ "$CLASH_API" = http://127.0.0.1:9090 ]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'CLASH_API="127.0.0.1:9090"'
  loads
  refused "CLASH_API: the base URL of the API"
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'CLASH_API="http://127.0.0.1:9090"' 'ROUTE_HOSTS="bad/host"'
  loads
  [ "$CONFIG_ERROR" = "ROUTE_HOSTS: bad/host is not a host name" ]
}

@test "without a proxy the tunnel pattern is there, and it is a pattern" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  loads
  [ "$IF_PATTERN" = '^utun[0-9]+$' ]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'IF_PATTERN=""'
  loads
  [ "$IF_PATTERN" = '^utun[0-9]+$' ]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'IF_PATTERN="^utun["'
  loads
  [ "$CONFIG_ERROR" = "IF_PATTERN: not a regular expression grep understands" ]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'PROXY="socks5://127.0.0.1:1080"' 'IF_PATTERN="^utun["'
  loads
  [ "$LOAD_STATUS" -eq 0 ]
}

@test "the defaults of the languages and of the reputation lookup" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  loads
  [ "$LANGS" = "en-US, en" ]
  [ "$UI_LANG" = en-US ]
  [ "$IP_REPUTATION" = 0 ]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'IP_REPUTATION="yes"'
  loads
  [ "$IP_REPUTATION" = 1 ]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'IP_REPUTATION="maybe"'
  loads
  refused "IP_REPUTATION: 1 to look the exit address up"
}

@test "FIREFOX_BIN has to be an executable file called firefox" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "FIREFOX_BIN=\"$BATS_TEST_TMPDIR/firefox\""
  loads
  refused "FIREFOX_BIN: $BATS_TEST_TMPDIR/firefox is not an executable file"
  printf '#!/bin/bash\n' >"$BATS_TEST_TMPDIR/firefox"
  chmod +x "$BATS_TEST_TMPDIR/firefox"
  loads
  [ "$LOAD_STATUS" -eq 0 ]
  # The guard finds the profile's processes by the name of their executable: one
  # of another name would start the profile, and never be closed.
  cp "$BATS_TEST_TMPDIR/firefox" "$BATS_TEST_TMPDIR/browser"
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "FIREFOX_BIN=\"$BATS_TEST_TMPDIR/browser\""
  loads
  refused "FIREFOX_BIN: the executable has to be called firefox"
}

@test "the exit address matches the pin, or there is no pin" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'EXIT_IP4="198.51.100.7 203.0.113.9"'
  loads
  exit_matches_pin 198.51.100.7
  exit_matches_pin 203.0.113.9
  run exit_matches_pin 192.0.2.1
  [ "$status" -eq 1 ]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  loads
  exit_matches_pin 192.0.2.1
}

@test "nothing of an earlier config survives into the next one" {
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' 'PROXY="socks5://127.0.0.1:1080"' 'EXIT_IP4="198.51.100.7"'
  loads
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  loads
  [ -z "$PROXY" ]
  [ -z "$EXIT_IP4" ]
  [ -n "$IF_PATTERN" ]
}
