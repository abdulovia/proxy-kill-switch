#!/bin/bash
# Shared functions of proxy-kill-switch: the config, the requests, the exit
# address, and the Firefox profile that is protected. Sourced with
# `. "$ROOT/lib/pks-common.sh"` — ROOT has to be set first.
# Written for the bash 3.2 macOS ships with, and for its stock tools only:
# curl, dig, route, ps, lsof.

PKS_VERSION="0.1.0"
PKS_NAME="proxy-kill-switch"
PKS_ID="io.github.abdulovia.proxy-kill-switch"

CF_TRACE_URL="https://www.cloudflare.com/cdn-cgi/trace"
IPIFY_URL="https://api.ipify.org"
IPINFO_URL="https://ipinfo.io"
REPUTATION_URL="https://proxycheck.io/v2"
# Answers in TXT with the address of the resolver a query came from.
RESOLVER_PROBE="o-o.myaddr.l.google.com"
PKS_TIMEOUT="${PKS_TIMEOUT:-8}"
DEFAULT_IF_PATTERN='^utun[0-9]+$'

# The config and the profiles live outside the checkout. PKS_CONFIG moves both:
# the profiles are kept next to the config.
CONFIG="${PKS_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/$PKS_NAME/config}"
DATA_DIR="${PKS_DATA_DIR:-$(dirname "$CONFIG")}"
PROFILE_DIR="$DATA_DIR/profiles"
LOG_FILE="${PKS_LOG:-$HOME/Library/Logs/$PKS_NAME/guard.log}"
# The URL handler that leads http(s) links into the profile (`pks browser install-handler`).
BROWSER_ID="$PKS_ID.browser"
HANDLER_NAME="Proxy Kill Switch Browser"

die() { # $1 — exit status, $2 — the message
  printf 'pks: %s\n' "$2" >&2
  exit "$1"
}

log() { # a line of the log: to stdout, and into the log file. Except for the agent of launchd, whose stdout is that file: it says so with PKS_AGENT, and the line is written once
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') $*"
  printf '%s\n' "$line"
  if [ -z "${PKS_AGENT:-}" ] && mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null; then
    # The log names the exit address: it is for this user alone.
    if [ ! -e "$LOG_FILE" ]; then
      if : >"$LOG_FILE"; then chmod 600 "$LOG_FILE" 2>/dev/null || true; fi
    fi
    printf '%s\n' "$line" >>"$LOG_FILE" 2>/dev/null
  fi
  return 0
}

same() { # OK when the two arguments are equal, BAD otherwise
  if [ "$1" = "$2" ]; then echo OK; else echo BAD; fi
}

is_private_ip() { # $1 — an address; status 0 when it is private, link-local or CGNAT
  case "$1" in
    10.* | 127.* | 169.254.* | 192.168.* | 172.16.* | 172.17.* | 172.18.* | 172.19.* | 172.2[0-9].* | 172.30.* | 172.31.* | 100.64.* | 100.6[5-9].* | 100.[7-9][0-9].* | 100.10[0-9].* | 100.11[0-9].* | 100.12[0-7].*) return 0 ;;
    ::1 | fe80* | fc[0-9a-f][0-9a-f]:* | fd[0-9a-f][0-9a-f]:* | ::ffff:10.* | ::ffff:127.* | ::ffff:169.254.* | ::ffff:192.168.* | ::ffff:172.1[6-9].* | ::ffff:172.2[0-9].* | ::ffff:172.30.* | ::ffff:172.31.*) return 0 ;;
    *) return 1 ;;
  esac
}

is_anycast_dns() { # $1 — an address; status 0 when it is a public resolver (its node can be in any country)
  case "$1" in
    # Google
    8.8.8.* | 8.8.4.* | 74.125.* | 172.217.* | 209.85.* | 216.239.* | 64.233.* | 108.177.* | 142.250.* | 172.253.* | 173.194.* | 2001:4860:*) return 0 ;;
    # Cloudflare
    1.1.1.* | 1.0.0.* | 104.16.* | 172.64.* | 108.162.* | 188.114.* | 162.158.* | 198.41.* | 173.245.* | 2606:4700:*) return 0 ;;
    # Quad9
    9.9.9.* | 149.112.* | 2620:fe:*) return 0 ;;
    *) return 1 ;;
  esac
}

real_path() { # $1 — a path; prints it with its symlinks resolved (macOS has readlink -f only since 12.3)
  local p="$1" target
  while [ -L "$p" ]; do
    target="$(readlink "$p")"
    case "$target" in
      /*) p="$target" ;;
      *) p="$(dirname "$p")/$target" ;;
    esac
  done
  printf '%s\n' "$p"
}

installed_command() { # the path this checkout is installed under; its own bin/ when it is not
  local p dir bin
  bin="$(cd "$ROOT/bin" 2>/dev/null && pwd)" || bin="$ROOT/bin"
  for p in "$HOME/.local/bin/$PKS_NAME" "$HOME/bin/$PKS_NAME" /usr/local/bin/"$PKS_NAME" /opt/homebrew/bin/"$PKS_NAME"; do
    if [ -e "$p" ]; then
      dir="$(cd "$(dirname "$(real_path "$p")")" 2>/dev/null && pwd)" || continue
      if [ "$dir" = "$bin" ]; then
        printf '%s\n' "$p"
        return 0
      fi
    fi
  done
  printf '%s\n' "$ROOT/bin/$PKS_NAME"
}

# ---- The config ----
#
# The config is read, never sourced. A line is KEY="value", a comment or empty;
# anything else stops the tool, and so does a key that is not on this list: a
# mistyped key would otherwise leave a check quietly off. A value is taken as it
# is written — no quotes inside it, no variables, no commands.
CONFIG_KEYS="COUNTRY TIMEZONE PROXY EXIT_IP4 CLASH_API CLASH_API_SECRET ROUTE_HOSTS IF_PATTERN FIREFOX_BIN LANGS UI_LANG IP_REPUTATION"

# bad MESSAGE notes what is wrong with the config and fails; the check it
# follows returns on it:
#     valid_port "$p" || bad "not a port" || return 1
bad() {
  CONFIG_ERROR="$1"
  return 1
}

valid_ipv4() { # $1 — status 0 for a well-formed IPv4 address
  local IFS=. part
  [ "$#" -eq 1 ] || return 1
  # shellcheck disable=SC2086
  set -- $1
  [ "$#" -eq 4 ] || return 1
  for part in "$@"; do
    case "$part" in '' | *[!0-9]*) return 1 ;; esac
    [ "${#part}" -le 3 ] && [ "$((10#$part))" -le 255 ] || return 1
  done
  return 0
}

valid_port() { # $1 — status 0 for a port number from 1 to 65535
  case "$1" in '' | *[!0-9]*) return 1 ;; esac
  [ "${#1}" -le 5 ] && [ "$((10#$1))" -ge 1 ] && [ "$((10#$1))" -le 65535 ]
}

two_letters() { # $1 — status 0 for two capital letters
  case "$1" in
    [A-Z][A-Z]) return 0 ;;
    *) return 1 ;;
  esac
}

zone_exists() { # $1 — status 0 for the name of a zone under /usr/share/zoneinfo
  case "$1" in
    '' | *..*) return 1 ;;
  esac
  [ -f "/usr/share/zoneinfo/$1" ]
}

no_spaces() { # $1 — status 0 when there is no whitespace in it
  case "$1" in
    *[[:space:]]*) return 1 ;;
  esac
  return 0
}

host_name() { # $1 — status 0 for what a host name is made of
  case "$1" in
    '' | *[!A-Za-z0-9._-]*) return 1 ;;
  esac
  return 0
}

ipv6_literal() { # $1 — status 0 for what an IPv6 address between brackets is made of
  case "$1" in
    '' | *[!0-9A-Fa-f:.]*) return 1 ;;
  esac
  return 0
}

ipv6_address() { # $1 — status 0 for what an IPv6 address is made of: hex digits and colons, at the least one colon
  case "$1" in
    '' | *[!0-9A-Fa-f:.]*) return 1 ;;
  esac
  case "$1" in
    *:*) return 0 ;;
  esac
  return 1
}

is_address() { # $1 — status 0 for an IPv4 or an IPv6 address
  if valid_ipv4 "$1"; then return 0; fi
  ipv6_address "$1"
}

showable() { # $1 — what came over the network: status 0 when it may be shown as it came. Case patterns take no brackets of their own: what is left out here could not be written in it
  case "$1" in
    '' | *[!A-Za-z0-9._:,/+-]*) return 1 ;;
  esac
  return 0
}

lang_codes() { # $1 — status 0 for language codes: letters, digits, hyphen, underscore, commas and spaces between them
  case "$1" in
    *[!a-zA-Z0-9,\ _-]*) return 1 ;;
  esac
  return 0
}

one_lang_code() { # $1 — status 0 for one language code
  case "$1" in
    '' | *[!a-zA-Z_-]*) return 1 ;;
  esac
  return 0
}

is_on() { # $1 — status 0 for a value that switches something on
  case "$1" in
    1 | yes | on | true) return 0 ;;
    *) return 1 ;;
  esac
}

is_off() { # $1 — status 0 for a value that leaves something off
  case "$1" in
    '' | 0 | no | off | false) return 0 ;;
    *) return 1 ;;
  esac
}

one_of() { # $1 — a word; status 0 when one of the other arguments is it
  local w
  for w in "${@:2}"; do
    if [ "$w" = "$1" ]; then return 0; fi
  done
  return 1
}

known_key() { # $1 — status 0 when the config may hold this key
  one_of "$1" $CONFIG_KEYS
}

line_shape() { # $1 — a line of the config; status 0 for KEY="value", otherwise says in SHAPE_ERROR what is wrong
  local key val
  key="${1%%=*}"
  SHAPE_ERROR='expected KEY="value" or a comment'
  case "$key" in
    [A-Z]*) ;;
    *) return 1 ;;
  esac
  case "$key" in
    *[!A-Z0-9_]*) return 1 ;;
  esac
  val="${1#*=}"
  SHAPE_ERROR="the value of $key goes in double quotes"
  case "$val" in
    '"'*) ;;
    *) return 1 ;;
  esac
  SHAPE_ERROR="nothing may follow the closing double quote of $key"
  case "$1" in
    *'"') ;;
    *) return 1 ;;
  esac
  val="${val#\"}"
  val="${val%\"}"
  SHAPE_ERROR="no double quotes inside the value of $key"
  case "$val" in
    *'"'*) return 1 ;;
  esac
  return 0
}

read_config() { # fills CFG_<key> from the file; status 1 with CONFIG_ERROR set
  local line key val k seen=""
  CONFIG_LINE=0
  for k in $CONFIG_KEYS; do printf -v "CFG_$k" '%s' ""; done
  if [ ! -f "$CONFIG" ]; then bad "there is no config at $CONFIG — copy config.example there and edit it" || return 1; fi
  if [ ! -r "$CONFIG" ]; then bad "cannot read $CONFIG" || return 1; fi
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    CONFIG_LINE=$((CONFIG_LINE + 1))
    case "$line" in '' | '#'*) continue ;; esac
    line_shape "$line" || bad "$CONFIG:$CONFIG_LINE: $SHAPE_ERROR" || return 1
    key="${line%%=*}"
    known_key "$key" || bad "$CONFIG:$CONFIG_LINE: unknown key $key — the keys are listed in docs/configuration.md" || return 1
    # Of two lines for one key the second would quietly win over the first.
    case " $seen " in
      *" $key "*) bad "$CONFIG:$CONFIG_LINE: $key is set twice" || return 1 ;;
    esac
    seen="$seen $key"
    val="${line#*=}"
    val="${val#\"}"
    val="${val%\"}"
    printf -v "CFG_$key" '%s' "$val"
  done <"$CONFIG"
  return 0
}

parse_proxy() { # splits PROXY into PROXY_SCHEME, PROXY_USER, PROXY_HOST and PROXY_PORT; status 1 with CONFIG_ERROR set
  local rest
  PROXY_SCHEME=""
  PROXY_USER=""
  PROXY_HOST=""
  PROXY_PORT=""
  PROXY_FOR_CURL=""
  [ -n "$PROXY" ] || return 0
  PROXY_SCHEME="${PROXY%%://*}"
  rest="${PROXY#*://}"
  [ "$rest" != "$PROXY" ] || bad "PROXY: no scheme — write it as scheme://host:port" || return 1
  # An https proxy is not taken: curl would talk TLS to it, and the profile would
  # not — the check would verify another path than the one the profile takes.
  one_of "$PROXY_SCHEME" http socks5 socks5h || bad "PROXY: the scheme is not one of http, socks5 and socks5h — an https proxy cannot be bound to the profile" || return 1
  no_spaces "$PROXY" || bad "PROXY: no spaces in it" || return 1
  rest="${rest%/}"
  case "$rest" in
    *@*)
      # The first @ ends the credentials: a password cannot hold one.
      PROXY_USER="${rest%%@*}"
      rest="${rest#*@}"
      ;;
  esac
  case "$rest" in
    \[*\]*)
      PROXY_HOST="${rest#\[}"
      PROXY_HOST="${PROXY_HOST%%\]*}"
      rest="${rest#*\]}"
      ipv6_literal "$PROXY_HOST" || bad "PROXY: not an IPv6 address between the brackets" || return 1
      ;;
    *)
      PROXY_HOST="${rest%%:*}"
      rest="${rest#"$PROXY_HOST"}"
      host_name "$PROXY_HOST" || bad "PROXY: the host is missing, or has characters a host name does not" || return 1
      ;;
  esac
  case "$rest" in
    '') ;;
    :*)
      PROXY_PORT="${rest#:}"
      valid_port "$PROXY_PORT" || bad "PROXY: $PROXY_PORT is not a port number, or nothing follows the colon" || return 1
      ;;
    *)
      bad "PROXY: something after the host that is not a port"
      return 1
      ;;
  esac
  if [ -z "$PROXY_PORT" ]; then
    case "$PROXY_SCHEME" in
      http) PROXY_PORT=80 ;;
      *) PROXY_PORT=1080 ;;
    esac
  fi
  # curl is given socks5 as socks5h: the proxy resolves the names, as the profile
  # has it. With socks5, curl would ask this computer's own resolver.
  if [ "$PROXY_SCHEME" = socks5 ]; then PROXY_FOR_CURL="socks5h:${PROXY#*:}"; else PROXY_FOR_CURL="$PROXY"; fi
  return 0
}

load_config() { # $1 — a country from the command line, it wins over the config; status 1 with CONFIG_ERROR set
  local a grep_status=0
  read_config || return 1
  COUNTRY="${CFG_COUNTRY:-}"
  if [ -n "${1:-}" ]; then COUNTRY="$1"; fi
  COUNTRY="$(printf '%s' "$COUNTRY" | tr '[:lower:]' '[:upper:]')"
  TIMEZONE="${CFG_TIMEZONE:-}"
  PROXY="${CFG_PROXY:-}"
  EXIT_IP4="${CFG_EXIT_IP4:-}"
  CLASH_API="${CFG_CLASH_API%/}"
  CLASH_API_SECRET="${CFG_CLASH_API_SECRET:-}"
  ROUTE_HOSTS="${CFG_ROUTE_HOSTS:-}"
  FIREFOX_BIN="${CFG_FIREFOX_BIN:-}"
  LANGS="${CFG_LANGS:-en-US, en}"
  UI_LANG="${CFG_UI_LANG:-en-US}"
  IP_REPUTATION="${CFG_IP_REPUTATION:-0}"

  two_letters "$COUNTRY" || bad "COUNTRY is not set to two letters — set it in $CONFIG or pass --country XX" || return 1
  [ -n "$TIMEZONE" ] || bad "TIMEZONE is not set — the zone of the exit, as under /usr/share/zoneinfo, for example Europe/Berlin" || return 1
  zone_exists "$TIMEZONE" || bad "TIMEZONE: no such zone — ls /usr/share/zoneinfo" || return 1
  for a in $EXIT_IP4; do
    valid_ipv4 "$a" || bad "EXIT_IP4: $a is not an IPv4 address" || return 1
  done
  parse_proxy || return 1
  if [ -z "$PROXY" ]; then
    # Without a proxy the exit is wherever the default route leads, so the tunnel
    # check cannot be allowed to be empty: an empty pattern makes every interface
    # pass, and an empty value falls back to the default.
    IF_PATTERN="${CFG_IF_PATTERN:-$DEFAULT_IF_PATTERN}"
    printf 'x\n' | grep -Eq -- "$IF_PATTERN" 2>/dev/null || grep_status=$?
    [ "$grep_status" -ne 2 ] || bad "IF_PATTERN: not a regular expression grep understands" || return 1
  else
    IF_PATTERN=""
  fi
  for a in $ROUTE_HOSTS; do
    host_name "$a" || bad "ROUTE_HOSTS: $a is not a host name" || return 1
  done
  if [ -n "$ROUTE_HOSTS" ]; then
    [ -n "$CLASH_API" ] || bad "ROUTE_HOSTS is checked through CLASH_API, which is not set" || return 1
  fi
  if [ -n "$CLASH_API" ]; then
    case "$CLASH_API" in
      http://* | https://*) ;;
      *) bad "CLASH_API: the base URL of the API, starting with http:// or https://" || return 1 ;;
    esac
    case "$CLASH_API_SECRET" in
      *'"'*) bad "CLASH_API_SECRET: no double quotes in it" || return 1 ;;
    esac
  fi
  if [ -n "$FIREFOX_BIN" ]; then
    { [ -f "$FIREFOX_BIN" ] && [ -x "$FIREFOX_BIN" ]; } || bad "FIREFOX_BIN: $FIREFOX_BIN is not an executable file" || return 1
    # The guard finds the profile's processes by the name of their executable. An
    # executable of another name would start the profile — and never be closed.
    [ "${FIREFOX_BIN##*/}" = firefox ] || bad "FIREFOX_BIN: the executable has to be called firefox — the guard tells the processes of the profile apart by that name" || return 1
  fi
  # The languages go into the profile's preferences inside quotes.
  lang_codes "$LANGS$UI_LANG" || bad "LANGS and UI_LANG: language codes only — letters, digits, hyphen and underscore; LANGS is a comma-separated list" || return 1
  [ -n "$LANGS" ] || bad "LANGS is empty" || return 1
  one_lang_code "$UI_LANG" || bad "UI_LANG: one language code, for example en-US" || return 1
  if is_on "$IP_REPUTATION"; then
    IP_REPUTATION=1
  else
    is_off "$IP_REPUTATION" || bad "IP_REPUTATION: 1 to look the exit address up, 0 or nothing to skip it" || return 1
    IP_REPUTATION=0
  fi
  return 0
}

warn_config_mode() { # the config holds the proxy and the pinned addresses: others should not be able to read it
  local mode
  mode="$(stat -f %Lp "$CONFIG" 2>/dev/null)"
  case "$mode" in
    '' | 400 | 600) ;;
    *) printf 'pks: %s is readable by others (mode %s); chmod 600 is advisable\n' "$CONFIG" "$mode" >&2 ;;
  esac
  return 0
}

# ---- The network ----

# The credentials of the proxy go to curl by its standard input, as a line of
# its configuration. A command line is there for everyone who runs ps.
proxy_option() { # the line of a curl configuration that names the proxy
  printf 'proxy = "%s"\n' "${PROXY_FOR_CURL//\\/\\\\}"
}

# --fail: the body of an error status is no answer — an error page must not pass
# for an address.
fetch() { # $1 — 4, 6 or any; the rest goes to curl. With PROXY in the config the request goes through it
  local fam="$1"
  shift
  if [ -n "$PROXY_USER" ]; then
    proxy_option | curl -s --fail --max-time "$PKS_TIMEOUT" --config - "$@" 2>/dev/null
  elif [ -n "$PROXY" ]; then
    curl -s --fail --max-time "$PKS_TIMEOUT" -x "$PROXY_FOR_CURL" "$@" 2>/dev/null
  else
    case "$fam" in
      4 | 6) curl "-$fam" -s --fail --max-time "$PKS_TIMEOUT" "$@" 2>/dev/null ;;
      *) curl -s --fail --max-time "$PKS_TIMEOUT" "$@" 2>/dev/null ;;
    esac
  fi
}

proxy_alive() { # status 0 when the port of the proxy accepts connections
  [ -n "$PROXY" ] || return 0
  (exec 3<>"/dev/tcp/$PROXY_HOST/$PROXY_PORT") 2>/dev/null
}

api_connections() { # what the proxy client's API says about the connections it has open
  if [ -n "$CLASH_API_SECRET" ]; then
    printf 'header = "Authorization: Bearer %s"\n' "${CLASH_API_SECRET//\\/\\\\}" | curl -s --max-time 3 --config - "$CLASH_API/connections" 2>/dev/null
  else
    curl -s --max-time 3 "$CLASH_API/connections" 2>/dev/null
  fi
}

exit4() { exit_line 4; }
exit6() { exit_line 6; }
# Some proxies drop single requests (a client switching transport), so the echo
# is repeated up to three times: a false "there is no exit" costs more than a
# lost second.
exit_line() { # $1 — 4 or 6; prints "<address> <country>" of the exit, by Cloudflare. An answer that is not an address and two letters is no answer: what comes over the network is shown only once its shape is known
  local body attempt ip loc shape
  for attempt in 1 2 3; do
    if body="$(fetch "$1" "$CF_TRACE_URL")" && [ -n "$body" ]; then
      ip="$(printf '%s\n' "$body" | awk -F= '$1=="ip"{ip=$2} END{print ip}')"
      loc="$(printf '%s\n' "$body" | awk -F= '$1=="loc"{loc=$2} END{print loc}')"
      shape=0
      if [ "$1" = 4 ]; then
        if valid_ipv4 "$ip"; then shape=1; fi
      elif ipv6_address "$ip"; then
        shape=1
      fi
      if [ "$shape" -eq 1 ] && two_letters "$loc"; then
        printf '%s %s\n' "$ip" "$loc"
        return 0
      fi
    fi
    if [ "$attempt" -lt 3 ]; then sleep 1; fi
  done
  return 1
}

echo_ip() { # the exit address by a second echo (ipify); up to three attempts
  local body attempt
  for attempt in 1 2 3; do
    if body="$(fetch 4 "$IPIFY_URL")" && [ -n "$body" ]; then
      printf '%s' "$body"
      return 0
    fi
    if [ "$attempt" -lt 3 ]; then sleep 1; fi
  done
  return 1
}

ip_country() { # $1 — an address; its country by ipinfo.io, or nothing
  local r
  r="$(fetch any "$IPINFO_URL/$1/country")" || return 1
  printf '%s' "$r" | tr -d '[:space:]'
}

resolver_ip() { # the address of the resolver name servers see this computer ask from; empty when unknown
  local r
  r="$(dig +time=3 +tries=1 +short TXT "$RESOLVER_PROBE" 2>/dev/null | head -n 1)" || return 1
  printf '%s' "$r" | tr -d '"' | awk '{print $1}'
}

system_resolvers() { # the addresses of the system's resolvers, space-separated
  awk '/^nameserver/{print $2}' /etc/resolv.conf 2>/dev/null | tr '\n' ' ' | sed 's/ *$//'
}

system_tz() { readlink /etc/localtime 2>/dev/null | sed 's|.*/zoneinfo/||'; }

default_ifaces() { # the interfaces of the default routes, IPv4 and IPv6, space-separated
  local v4 v6
  v4="$(route -n get default 2>/dev/null | awk '/interface:/{print $2}')"
  v6="$(route -n get -inet6 default 2>/dev/null | awk '/interface:/{print $2}')"
  printf '%s %s\n' "$v4" "$v6" | sed 's/^ *//; s/ *$//'
}

ifaces_are_tunnel() { # $1 — interfaces, space-separated; status 0 when every one matches IF_PATTERN
  local i
  [ -n "$IF_PATTERN" ] || return 0
  for i in $1; do
    printf '%s\n' "$i" | grep -Eq -- "$IF_PATTERN" || return 1
  done
  return 0
}

exit_matches_pin() { # $1 — the exit address; status 0 when it is one of the pinned ones, or nothing is pinned
  [ -n "$EXIT_IP4" ] || return 0
  case " $EXIT_IP4 " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

masked_proxy() { # PROXY without its credentials, for the log and the status
  if [ -n "$PROXY_USER" ]; then
    printf '%s://***@%s\n' "$PROXY_SCHEME" "${PROXY#*@}"
  else
    printf '%s\n' "$PROXY"
  fi
}

# ---- The protected profile ----

# Firefox processes are told apart by the executable behind the comm field (it
# has no arguments, so the spaces in "Firefox Developer Edition.app" do not get
# in the way), and of all Firefox processes those are taken that work with a
# protected profile. The user's own Firefox is never among them.
firefox_pids() { # $1 — firefox (the main process) or plugin-container (its children): PIDs, comma-separated
  ps -axo pid=,comm= | awk -v name="$1" '{
    p = $0; sub(/^ *[0-9]+ +/, "", p)
    if (substr(p, length(p) - length(name)) == "/" name) print $1 }' | tr '\n' ',' | sed 's/,$//'
}

# Every protected profile lives in PROFILE_DIR/firefox-<country>.
PROFILE_MARK="$PROFILE_DIR/firefox-"

profile_main_pids() { # PIDs of the main processes of the protected profile, space-separated
  local pids pid found=""
  # A Firefox started from a command line begins in two steps: the process with
  # the arguments (the profile path among them) lives a fraction of a second, and
  # the real main process gets ppid 1 and no arguments. So the main process is
  # known by the profile's open files, not by its arguments.
  pids="$(firefox_pids firefox)"
  [ -n "$pids" ] || return 0
  for pid in $(ps -o pid=,command= -p "$pids" 2>/dev/null | awk -v dir="$PROFILE_MARK" 'index($0, " " dir) > 0 {print $1}'); do
    found="$found$pid "
  done
  for pid in ${pids//,/ }; do
    case " $found " in
      *" $pid "*) continue ;;
    esac
    if lsof -nP -p "$pid" 2>/dev/null | grep -q -- "$PROFILE_MARK"; then
      found="$found$pid "
    fi
  done
  printf '%s' "$found" | sed 's/ *$//'
}

profile_children_pids() { # PIDs of the profile's child processes: plugin-container with the profile path in its arguments (Firefox 163 hands it the profile that way; checked on the running processes)
  local pids
  pids="$(firefox_pids plugin-container)"
  [ -n "$pids" ] || return 0
  ps -o pid=,command= -p "$pids" 2>/dev/null | awk -v dir="$PROFILE_MARK" 'index($0, " " dir) > 0 {print $1}' | tr '\n' ' ' | sed 's/ *$//'
}

profile_browser_pids() { # PIDs of all the processes of the protected profile: the main one and its children
  printf '%s %s' "$(profile_main_pids)" "$(profile_children_pids)" | sed 's/^ *//; s/ *$//'
}

profile_browser_running() { # status 0 while a protected profile runs
  [ -n "$(profile_main_pids)" ]
}

profile_runs() { # status 0 while the profile of the country of the config runs
  case " $(running_profile_names | tr '\n' ' ')" in
    *" $COUNTRY "*) return 0 ;;
  esac
  return 1
}

# The proxy lines of the profile's user.js: the same ones go into the file
# (libexec/pks-browser) and into the guard's comparison. Without them the
# profile connects from this computer's own address. share_proxy_settings is a
# checkbox in the interface only: HTTP and SOCKS are set explicitly.
proxy_prefs() { # prints nothing when PROXY is not set
  [ -n "$PROXY" ] || return 0
  echo 'user_pref("network.proxy.type", 1);'
  echo 'user_pref("network.proxy.no_proxies_on", "localhost, 127.0.0.1");'
  case "$PROXY_SCHEME" in
    socks*)
      printf 'user_pref("network.proxy.socks", "%s");\nuser_pref("network.proxy.socks_port", %s);\n' "$PROXY_HOST" "$PROXY_PORT"
      echo 'user_pref("network.proxy.socks_version", 5);'
      echo 'user_pref("network.proxy.socks_remote_dns", true);'
      ;;
    *)
      printf 'user_pref("network.proxy.http", "%s");\nuser_pref("network.proxy.http_port", %s);\n' "$PROXY_HOST" "$PROXY_PORT"
      printf 'user_pref("network.proxy.ssl", "%s");\nuser_pref("network.proxy.ssl_port", %s);\n' "$PROXY_HOST" "$PROXY_PORT"
      ;;
  esac
}

critical_prefs() { # without these the profile connects from this computer's own address
  # WebRTC "only through a proxy": without these three lines (or with WebRTC
  # switched off) the profile either offers this computer's own address by STUN,
  # or looks like a browser built to hide.
  echo 'user_pref("media.peerconnection.ice.proxy_only_if_behind_proxy", true);'
  echo 'user_pref("media.peerconnection.ice.default_address_only", true);'
  echo 'user_pref("media.peerconnection.ice.no_host", true);'
  proxy_prefs
}

running_profile_names() { # the protected profiles that run now — the part after firefox- of each, one a line. A profile is told by its path, in the arguments of a process or among its open files
  local pids
  pids="$(firefox_pids firefox)"
  [ -n "$pids" ] || return 0
  {
    ps -o pid=,command= -p "$pids" 2>/dev/null
    lsof -nP -p "$pids" 2>/dev/null
  } | awk -v mark="$PROFILE_MARK" '{
    i = index($0, mark)
    if (i) { rest = substr($0, i + length(mark)); sub(/[^A-Za-z0-9._-].*$/, "", rest); if (rest != "") print rest } }' | sort -u
  return 0
}

# What a running Firefox has written to prefs.js. user.js is not compared: it
# sets the preferences at start only (and is written anew by every launch), so
# it says nothing about the running instance. Only the profiles that run are
# read: a backup copy, or the profile of a country no longer used, may hold
# other lines and is not what the guard protects.
DRIFT_PROFILES="" # the running protected profiles whose prefs.js lacks, or has changed, a critical line
prefs_drift() { # status 0 when the prefs.js of a protected profile that runs lacks, or has changed, a critical line; DRIFT_PROFILES then names those profiles
  local c f want name got
  DRIFT_PROFILES=""
  for c in $(running_profile_names); do
    f="$PROFILE_DIR/firefox-$c/prefs.js"
    [ -f "$f" ] || continue
    while IFS= read -r want; do
      name="${want#user_pref(\"}"
      name="${name%%\",*}"
      got="$(grep -F -- "user_pref(\"$name\"," "$f" | tail -n 1)"
      if [ "$got" != "$want" ]; then
        DRIFT_PROFILES="$DRIFT_PROFILES$c "
        break
      fi
    done <<<"$(critical_prefs)"
  done
  [ -n "$DRIFT_PROFILES" ]
}

# ---- macOS ----

# Which browser opens an https link only LaunchServices knows: on recent macOS
# the LSHandlers entry in the preferences does not say. The query starts nothing.
default_browser_id() { # the bundle id of the default browser; empty when it cannot be told
  local app
  command -v osascript >/dev/null 2>&1 || return 0
  app="$(osascript -l JavaScript -e 'ObjC.import("AppKit"); const u = $.NSWorkspace.sharedWorkspace.URLForApplicationToOpenURL($.NSURL.URLWithString("https://www.example.com/")); u.isNil() ? "" : ObjC.unwrap(u.path)' 2>/dev/null)"
  if [ -n "$app" ]; then defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null; fi
  return 0
}

bundle_display_name() { # $1 — a bundle id; the name of the application, or the id itself
  local p
  p="$(mdfind "kMDItemCFBundleIdentifier == '$1'" 2>/dev/null | head -n 1)"
  if [ -n "$p" ]; then basename "$p" .app; else printf '%s' "$1"; fi
}

kill_pids() { # $1 — PIDs, space-separated: TERM, two seconds, then KILL to those still there
  local pids="$1"
  [ -n "$pids" ] || return 0
  # shellcheck disable=SC2086
  kill $pids 2>/dev/null
  sleep 2
  # shellcheck disable=SC2086
  kill -9 $pids 2>/dev/null
  return 0
}

notify() { # $1 — title, $2 — text; System Events is not waited for
  command -v osascript >/dev/null 2>&1 || return 0
  local title text
  # shellcheck disable=SC1003
  title="$(printf '%s' "$1" | tr -d '"\\')"
  # shellcheck disable=SC1003
  text="$(printf '%s' "$2" | tr -d '"\\')"
  osascript -e "display notification \"$text\" with title \"$title\"" >/dev/null 2>&1 &
  return 0
}
