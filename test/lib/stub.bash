# Test doubles of the network: curl, dig and route answer from files, and a
# local port stands in for the proxy. Nothing a test runs reaches the network.
#
# A test file's setup() calls stub_start; its teardown() calls stub_stop.
# The commands and the variables below are used by the test files that load this.

# shellcheck disable=SC2034
ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
[ ! -x /usr/bin/nc ] || NC=/usr/bin/nc
export PKS_CONFIG="$BATS_TEST_TMPDIR/config/proxy-kill-switch/config"
export PKS_LOG="$BATS_TEST_TMPDIR/logs/guard.log"
CHECK="$ROOT/libexec/pks-check"
GUARD="$ROOT/libexec/pks-guard"
BROWSER="$ROOT/libexec/pks-browser"
STUB_DIR=""
STANDIN_PID=""
PORT=""

stub_start() { # makes the doubles and puts them first on the PATH
  STUB_DIR="$BATS_TEST_TMPDIR/stub"
  export STUB_DIR
  mkdir -p "$STUB_DIR/bin" "$STUB_DIR/out" "$STUB_DIR/fail" "$STUB_DIR/http_error"
  cat >"$STUB_DIR/bin/curl" <<'EOF'
#!/bin/bash
# Answers from $STUB_DIR/out/<name>, by the last argument: the URL.
# What curl is given by its configuration — a proxy with credentials, the
# secret of an API — is read where curl reads it, and noted after the arguments.
config=""
args=()
while [ $# -gt 0 ]; do
  if [ "$1" = --config ]; then
    if [ "$2" = - ]; then config="$(cat)"; else config="$(cat "$2")"; fi
    shift 2
  else
    args+=("$1")
    shift
  fi
done
printf '%s\n' "${args[*]}${config:+ config:$(printf '%s' "$config" | tr '\n' ' ')}" >>"$STUB_DIR/calls"
set -- ${args[@]+"${args[@]}"}
eval "url=\${$#}"
name=other
case "$url" in
  https://www.cloudflare.com/cdn-cgi/trace) name=trace ;;
  https://api.ipify.org) name=ipify ;;
  https://ipinfo.io/*) name=ipinfo ;;
  https://proxycheck.io/v2/*) name=reputation ;;
  */connections) name=connections ;;
esac
case " $* " in
  *" -6 "*)
    if [ -e "$STUB_DIR/fail/trace6" ]; then exit 7; fi
    if [ -f "$STUB_DIR/out/trace6" ]; then name=trace6; fi ;;
esac
if [ -e "$STUB_DIR/fail/$name" ]; then exit 7; fi
# An error status: to curl --fail that is no answer — no body, status 22.
case " $* " in
  *" --fail "*)
    if [ -e "$STUB_DIR/http_error/$name" ]; then exit 22; fi ;;
esac
if [ -f "$STUB_DIR/out/$name" ]; then cat "$STUB_DIR/out/$name"; fi
exit 0
EOF
  cat >"$STUB_DIR/bin/dig" <<'EOF'
#!/bin/bash
if [ -e "$STUB_DIR/fail/dig" ]; then exit 9; fi
if [ -f "$STUB_DIR/out/dig" ]; then cat "$STUB_DIR/out/dig"; fi
exit 0
EOF
  cat >"$STUB_DIR/bin/route" <<'EOF'
#!/bin/bash
case " $* " in
  *" -inet6 "*) [ ! -f "$STUB_DIR/out/route6" ] || cat "$STUB_DIR/out/route6" ;;
  *) [ ! -f "$STUB_DIR/out/route" ] || cat "$STUB_DIR/out/route" ;;
esac
exit 0
EOF
  # No notification reaches the desktop of whoever runs the tests, and the
  # default browser is "unknown" wherever the machine would have one.
  printf '#!/bin/bash\nexit 0\n' >"$STUB_DIR/bin/osascript"
  chmod +x "$STUB_DIR/bin/curl" "$STUB_DIR/bin/dig" "$STUB_DIR/bin/route" "$STUB_DIR/bin/osascript"
  export PATH="$STUB_DIR/bin:$PATH"
}

stub_no_wait() { # the retries of a request stop sleeping
  printf '#!/bin/bash\nexit 0\n' >"$STUB_DIR/bin/sleep"
  chmod +x "$STUB_DIR/bin/sleep"
}

stub_answer() { # $1 — name, $2 — what the double answers
  printf '%s\n' "$2" >"$STUB_DIR/out/$1"
}
stub_fail() { # $1 — the name that stops answering
  : >"$STUB_DIR/fail/$1"
}
stub_http_error() { # $1 — the name whose service answers with an error status
  : >"$STUB_DIR/http_error/$1"
}
stub_calls() { cat "$STUB_DIR/calls" 2>/dev/null; }
stub_called() { # status 0 when curl was called with what matches the grep expression
  [ -f "$STUB_DIR/calls" ] && grep -q -- "$1" "$STUB_DIR/calls"
}
stub_trace() { # $1 — trace or trace6, $2 — address, $3 — country: Cloudflare's answer
  stub_answer "$1" "$(printf 'h=www.cloudflare.com\nip=%s\nloc=%s\nts=0.0' "$2" "$3")"
}

config_write() { # each argument a line of the config
  mkdir -p "$(dirname "$PKS_CONFIG")"
  printf '%s\n' "$@" >"$PKS_CONFIG"
  chmod 600 "$PKS_CONFIG"
}

loads() { # load_config with its arguments, inside a test: the status in LOAD_STATUS, the reason in CONFIG_ERROR
  LOAD_STATUS=0
  load_config "$@" || LOAD_STATUS=$?
}

refused() { # $1 — what CONFIG_ERROR has to start with after loads
  [ "$LOAD_STATUS" -eq 1 ]
  case "$CONFIG_ERROR" in
    "$1"*) ;;
    *)
      echo "another reason: $CONFIG_ERROR"
      return 1
      ;;
  esac
}

needs_jq() { # the route check is the one thing that needs jq
  command -v jq >/dev/null 2>&1 || skip "needs jq"
}

proxy_config() { # a config bound to the stand-in proxy: country DE, the exit in Europe/Berlin
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\""
}

standin_start() { # the stand-in proxy: a local port that accepts connections
  local n=0
  while :; do
    PORT=$((20000 + RANDOM % 20000))
    # The nc of the system: a netcat from Homebrew listens by another syntax.
    "${NC:-nc}" -l -k 127.0.0.1 "$PORT" >/dev/null 2>&1 &
    STANDIN_PID=$!
    sleep 0.2
    if kill -0 "$STANDIN_PID" 2>/dev/null; then return 0; fi
    n=$((n + 1))
    if [ "$n" -ge 10 ]; then return 1; fi
  done
}

stub_stop() {
  if [ -n "$STANDIN_PID" ]; then
    kill "$STANDIN_PID" 2>/dev/null
    # The listener ends by the signal: that is the 143 wait reports.
    wait "$STANDIN_PID" 2>/dev/null || true
  fi
}

every_public_call_goes_through_the_proxy() { # status 1 when a request to a public service did not use -x
  local line seen=0
  while IFS= read -r line; do
    case "$line" in
      *www.cloudflare.com* | *api.ipify.org* | *ipinfo.io* | *proxycheck.io*) ;;
      *) continue ;;
    esac
    seen=$((seen + 1))
    # Either on the command line, or — with credentials — in the configuration curl reads.
    case "$line" in
      *" -x socks5h://"* | *'proxy = "socks5h://'*) ;;
      *)
        echo "without the proxy: $line"; return 1
        ;;
    esac
  done < <(stub_calls)
  [ "$seen" -ge 2 ]
}
