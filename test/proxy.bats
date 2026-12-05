# What PROXY may look like, and what it is split into.

load 'lib/stub'

setup() {
  # shellcheck source=../../lib/pks-common.sh
  . "$ROOT/lib/pks-common.sh"
}

parsed() { # $1 — PROXY; loads a config with nothing but it
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"$1\""
  loads
}

refused_url() { # $1 — PROXY; the tool refuses it
  parsed "$1"
  refused "PROXY:"
}

@test "socks5 by address and port" {
  parsed 'socks5://127.0.0.1:1080'
  [ "$LOAD_STATUS" -eq 0 ]
  [ "$PROXY_SCHEME" = socks5 ]
  [ "$PROXY_HOST" = 127.0.0.1 ]
  [ "$PROXY_PORT" = 1080 ]
  [ -z "$PROXY_USER" ]
  [ "$(masked_proxy)" = socks5://127.0.0.1:1080 ]
}

@test "http by name, the port left out: 80" {
  parsed 'http://proxy.example.com'
  [ "$PROXY_HOST" = proxy.example.com ]
  [ "$PROXY_PORT" = 80 ]
}

@test "socks5h without a port: 1080" {
  parsed 'socks5h://proxy.example.com'
  [ "$PROXY_PORT" = 1080 ]
}

@test "refused: https — curl would talk TLS to the proxy, and the profile would not" {
  refused_url 'https://proxy.example.com'
  [ "$CONFIG_ERROR" = "PROXY: the scheme is not one of http, socks5 and socks5h — an https proxy cannot be bound to the profile" ]
}

@test "a trailing slash is not part of the host" {
  parsed 'http://proxy.example.com/'
  [ "$PROXY_HOST" = proxy.example.com ]
}

@test "credentials are kept apart, and left out of what is shown" {
  parsed 'socks5h://user:secret@proxy.example.com:1080'
  [ "$PROXY_USER" = user:secret ]
  [ "$PROXY_HOST" = proxy.example.com ]
  [ "$PROXY_PORT" = 1080 ]
  [ "$(masked_proxy)" = 'socks5h://***@proxy.example.com:1080' ]
}

@test "IPv6 in brackets" {
  parsed 'http://[2001:db8::1]:3128'
  [ "$PROXY_HOST" = 2001:db8::1 ]
  [ "$PROXY_PORT" = 3128 ]
  parsed 'socks5://[2001:db8::1]'
  [ "$PROXY_HOST" = 2001:db8::1 ]
  [ "$PROXY_PORT" = 1080 ]
}

@test "refused: no scheme" {
  refused_url '127.0.0.1:1080'
  [ "$CONFIG_ERROR" = "PROXY: no scheme — write it as scheme://host:port" ]
}

@test "refused: a scheme that is not one of the three" {
  refused_url 'ftp://proxy.example.com'
  refused_url 'socks4://proxy.example.com'
}

@test "refused: a port that is not one" {
  refused_url 'http://proxy.example.com:99999'
  refused_url 'http://proxy.example.com:abc'
  refused_url 'http://proxy.example.com:'
}

@test "refused: no host" {
  refused_url 'http://:8080'
  refused_url 'http://[]:8080'
}

@test "refused: a path, a space, a character a host name does not have" {
  refused_url 'http://proxy.example.com:8080/path'
  refused_url 'http://proxy.example.com:8080 '
  refused_url 'http://pro xy.example.com'
  refused_url 'http://proxy.example.com;id'
}

@test "refused: credentials that hold @" {
  refused_url 'http://user:p@ss@proxy.example.com'
}

@test "the proxy lines of the profile follow the scheme" {
  parsed 'socks5://127.0.0.1:1080'
  run proxy_prefs
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = 'user_pref("network.proxy.type", 1);' ]
  [ "${lines[2]}" = 'user_pref("network.proxy.socks", "127.0.0.1");' ]
  [ "${lines[3]}" = 'user_pref("network.proxy.socks_port", 1080);' ]
  parsed 'http://proxy.example.com:3128'
  run proxy_prefs
  [ "$status" -eq 0 ]
  [ "${lines[2]}" = 'user_pref("network.proxy.http", "proxy.example.com");' ]
  [ "${lines[4]}" = 'user_pref("network.proxy.ssl", "proxy.example.com");' ]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
  loads
  run proxy_prefs
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
