# The requests as the real curl makes them, to a proxy that is really there: a
# stand-in on a local port that notes what it is asked and answers just enough
# for curl to go on. It speaks HTTP and SOCKS5, the two ways the tool talks to a
# proxy, and asks for the password when there is one. Nothing leaves this
# computer: the exit itself cannot answer through it, so only the route check
# comes out whole.

load 'lib/stub'

setup() {
  command -v python3 >/dev/null 2>&1 || skip "needs python3"
  stub_start
  # The double of curl notes the arguments, and is the real curl after that.
  cat >"$STUB_DIR/bin/curl" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >>"$STUB_DIR/curl-args"
exec /usr/bin/curl "\$@"
EOF
  chmod +x "$STUB_DIR/bin/curl"
  python3 -I "$BATS_TEST_DIRNAME/lib/probe-proxy.py" "$STUB_DIR/probe" >"$STUB_DIR/probe.port" &
  PROBE_PID=$!
  PROBE_PORT=""
  n=0
  while [ -z "$PROBE_PORT" ]; do
    sleep 0.1
    PROBE_PORT="$(cat "$STUB_DIR/probe.port" 2>/dev/null)"
    n=$((n + 1))
    if [ "$n" -ge 50 ]; then skip "the stand-in proxy did not start"; fi
  done
}

teardown() {
  if [ -n "${PROBE_PID:-}" ]; then
    kill "$PROBE_PID" 2>/dev/null
    wait "$PROBE_PID" 2>/dev/null || true
  fi
  stub_stop
}

probe_config() { # $1 — PROXY; the client's API is the stand-in as well
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"$1\"" "CLASH_API=\"http://127.0.0.1:$PROBE_PORT\"" 'ROUTE_HOSTS="a.example.com"'
}

on_no_command_line() { # $1 — what may not be among the arguments curl was given
  if grep -q -F -- "$1" "$STUB_DIR/curl-args"; then
    echo "on a command line: $1"
    return 1
  fi
}

@test "a SOCKS5 proxy with a password: curl asks for it the SOCKS way, and it is on no command line" {
  needs_jq
  probe_config "socks5://user:secret@127.0.0.1:$PROBE_PORT"
  run "$CHECK"
  [[ "$output" == *"ok    all 1 hosts leave through the proxy"* ]]
  on_no_command_line secret
  # The proxy was asked for the host by name, and got the password.
  grep -a -q "a.example.com" "$STUB_DIR/probe"
  grep -a -q "secret" "$STUB_DIR/probe"
  # Every request gives curl its configuration to read; none gives it the password in an argument.
  run grep -c -- "--config " "$STUB_DIR/curl-args"
  [ "$output" -ge 3 ]
}

@test "an HTTP proxy with a password: it goes in a header of the CONNECT request, and on no command line" {
  needs_jq
  probe_config "http://user:secret@127.0.0.1:$PROBE_PORT"
  run "$CHECK"
  [[ "$output" == *"ok    all 1 hosts leave through the proxy"* ]]
  on_no_command_line secret
  grep -a -q "CONNECT a.example.com:443 HTTP/1.1" "$STUB_DIR/probe"
  grep -a -q "Proxy-Authorization: Basic $(printf 'user:secret' | base64)" "$STUB_DIR/probe"
}

@test "an HTTP proxy without a password: CONNECT, the proxy on the command line, no header" {
  needs_jq
  probe_config "http://127.0.0.1:$PROBE_PORT"
  run "$CHECK"
  [[ "$output" == *"ok    all 1 hosts leave through the proxy"* ]]
  grep -a -q "CONNECT a.example.com:443 HTTP/1.1" "$STUB_DIR/probe"
  if grep -a -q "Proxy-Authorization" "$STUB_DIR/probe"; then return 1; fi
  run grep -c -F -- " -x http://127.0.0.1:$PROBE_PORT " "$STUB_DIR/curl-args"
  [ "$output" -ge 3 ]
}
