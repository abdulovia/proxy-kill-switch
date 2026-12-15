# `pks check` end to end, against the doubles of the network: the stand-in
# proxy is a local port, curl, dig and route answer from files.

load 'lib/stub'

setup() {
  stub_start
}

teardown() {
  stub_stop
}

allowed() { # the exit is the one that is allowed: Cloudflare and ipify agree on it
  stub_trace trace 198.51.100.7 DE
  stub_answer ipify 198.51.100.7
}

tunnel_config() { # no proxy: the system's route has to be a tunnel
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"'
}

@test "no config: 2, and where it has to be" {
  run "$CHECK"
  [ "$status" -eq 2 ]
  [ "${lines[0]}" = "pks: there is no config at $PKS_CONFIG — copy config.example there and edit it" ]
}

@test "an unknown argument: 2" {
  proxy_config
  run "$CHECK" --yes
  [ "$status" -eq 2 ]
}

@test "--country without a country: 2, and it ends there" {
  run "$CHECK" --country
  [ "$status" -eq 2 ]
  run "$CHECK" --country FR --country
  [ "$status" -eq 2 ]
}

@test "the exit is the one that is allowed: 0, and every public request went through the proxy" {
  standin_start
  proxy_config
  allowed
  run "$CHECK"
  [ "$status" -eq 0 ]
  [[ "$output" == *"pks check: country DE, time zone Europe/Berlin, checking through the proxy"* ]]
  [[ "$output" == *"ok    the proxy port accepts connections"* ]]
  [[ "$output" == *"ok    Cloudflare: 198.51.100.7 (DE)"* ]]
  [[ "$output" == *"ok    ipify: the same address"* ]]
  [[ "$output" == *"Result: fine ("* ]]
  every_public_call_goes_through_the_proxy
}

@test "another country: 1" {
  standin_start
  proxy_config
  stub_trace trace 198.51.100.7 FR
  stub_answer ipify 198.51.100.7
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  Cloudflare: 198.51.100.7 (FR)"* ]]
  [[ "$output" == *"Result: MISMATCH"* ]]
}

@test "another address by the second service: 1" {
  standin_start
  proxy_config
  stub_trace trace 198.51.100.7 DE
  stub_answer ipify 203.0.113.9
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  ipify: 203.0.113.9 — another address"* ]]
}

@test "a service that answers with an error status did not answer: 2" {
  standin_start
  proxy_config
  stub_trace trace 198.51.100.7 DE
  stub_http_error ipify
  stub_answer ipify 'Too many requests' # the body of an error status is no address
  run "$CHECK"
  [ "$status" -eq 2 ]
  [[ "$output" == *"??    ipify did not answer"* ]]
  [[ "$output" == *"Result: UNVERIFIED"* ]]
  [[ "$output" != *"another address"* ]]
}

@test "the proxy not reachable: 1" {
  PORT=9
  proxy_config
  stub_trace trace 198.51.100.7 DE
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  the proxy is not reachable at 127.0.0.1:9 — is the proxy client running?"* ]]
}

@test "the first service silent: 2, unverified" {
  standin_start
  proxy_config
  stub_fail trace
  stub_no_wait
  run "$CHECK"
  [ "$status" -eq 2 ]
  [[ "$output" == *"?    Cloudflare did not answer"* ]]
  [[ "$output" == *"Result: UNVERIFIED"* ]]
}

@test "the second service silent: 2, the address is not confirmed" {
  standin_start
  proxy_config
  stub_trace trace 198.51.100.7 DE
  stub_fail ipify
  stub_no_wait
  run "$CHECK"
  [ "$status" -eq 2 ]
  [[ "$output" == *"?    ipify did not answer"* ]]
}

@test "the pinned address" {
  standin_start
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'EXIT_IP4="192.0.2.44 198.51.100.7"'
  allowed
  run "$CHECK"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok    one of the addresses pinned in the config"* ]]
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'EXIT_IP4="192.0.2.44"'
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  not one of the addresses pinned in the config"* ]]
}

pinned_config() { # a config with a comment and a pin that no longer holds
  config_write '# mine' 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'EXIT_IP4="192.0.2.44"'
}

@test "--pin replaces a pin that no longer holds" {
  standin_start
  pinned_config
  allowed
  run "$CHECK" --pin
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$PKS_CONFIG")" = "# mine" ]
  [ "$(sed -n 5p "$PKS_CONFIG")" = 'EXIT_IP4="198.51.100.7"' ]
  [ "$(stat -f %Lp "$PKS_CONFIG")" = 600 ]
  run "$CHECK"
  [ "$status" -eq 0 ]
}

@test "--pin adds the pin when there was none, and leaves nothing else behind" {
  standin_start
  proxy_config
  allowed
  run "$CHECK" --pin
  [ "$status" -eq 0 ]
  [ "$(tail -n 1 "$PKS_CONFIG")" = 'EXIT_IP4="198.51.100.7"' ]
  [ "$(ls "$(dirname "$PKS_CONFIG")")" = config ]
}

@test "--pin refuses another country, and the old pin stays" {
  standin_start
  pinned_config
  stub_trace trace 198.51.100.7 FR
  stub_answer ipify 198.51.100.7
  run "$CHECK" --pin
  [ "$status" -eq 1 ]
  [ "$(sed -n 5p "$PKS_CONFIG")" = 'EXIT_IP4="192.0.2.44"' ]
}

@test "--pin refuses an address the second service did not confirm" {
  standin_start
  proxy_config
  stub_trace trace 198.51.100.7 DE
  stub_fail ipify
  stub_no_wait
  run "$CHECK" --pin
  [ "$status" -eq 2 ]
  [[ "$output" == *"not pinned"* ]]
  if grep -q EXIT_IP4 "$PKS_CONFIG"; then return 1; fi
}

@test "the country of the command line wins over the config" {
  standin_start
  proxy_config
  stub_trace trace 198.51.100.7 FR
  stub_answer ipify 198.51.100.7
  run "$CHECK" --country FR
  [ "$status" -eq 0 ]
  [[ "$output" == *"pks check: country FR"* ]]
  run "$CHECK"
  [ "$status" -eq 1 ]
}

@test "--quiet prints the problems and the result, nothing that passed" {
  standin_start
  proxy_config
  stub_trace trace 198.51.100.7 FR
  stub_answer ipify 198.51.100.7
  run "$CHECK" --quiet
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "  FAIL  Cloudflare: 198.51.100.7 (FR)" ]
  if printf '%s\n' "$output" | grep -q '^  ok'; then return 1; fi
  [[ "$output" == *"Result: MISMATCH"* ]]
}

@test "a config readable by others is said, once" {
  standin_start
  proxy_config
  chmod 644 "$PKS_CONFIG"
  allowed
  run "$CHECK"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "pks: $PKS_CONFIG is readable by others (mode 644); chmod 600 is advisable" ]
  run "$CHECK" --quiet
  if printf '%s\n' "$output" | grep -q 'readable by others'; then return 1; fi
}

@test "the reputation lookup is off unless asked for" {
  standin_start
  proxy_config
  allowed
  run "$CHECK"
  [ "$status" -eq 0 ]
  if stub_calls | grep -q proxycheck.io; then return 1; fi
}

@test "asked for, the lookup goes through the proxy and reports what it finds" {
  standin_start
  proxy_config
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'IP_REPUTATION="1"'
  allowed
  stub_answer reputation '{"198.51.100.7": {"proxy": "yes", "risk": 0, "type": "Hosting", "isocode": "DE", "status": "ok"}}'
  run "$CHECK"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok    proxycheck.io: country DE, type Hosting, risk 0"* ]]
  [[ "$output" == *"WARN  a hosting address"* ]]
  [[ "$output" == *"WARN  the address is on proxy and VPN lists"* ]]
  every_public_call_goes_through_the_proxy
}

@test "asked for, a service that stays silent leaves a note and no verdict" {
  standin_start
  proxy_config
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'IP_REPUTATION="1"'
  allowed
  stub_fail reputation
  run "$CHECK"
  [ "$status" -eq 0 ]
  [[ "$output" == *"proxycheck.io did not answer"* ]]
}

@test "through a tunnel: the route, the addresses, the resolver" {
  tunnel_config
  stub_answer route "   interface: utun4"
  allowed
  stub_fail trace6
  stub_answer dig '"203.0.113.53"'
  stub_answer ipinfo DE
  run "$CHECK"
  [ "$status" -eq 0 ]
  [[ "$output" == *"checking by the system route"* ]]
  [[ "$output" == *"ok    the default route goes through a tunnel (utun4)"* ]]
  [[ "$output" == *"ok    no IPv6 exit"* ]]
  [[ "$output" == *"ok    name servers see the resolver 203.0.113.53 (DE)"* ]]
}

@test "through a tunnel: a route outside it is a mismatch" {
  tunnel_config
  stub_answer route "interface: en0"
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  the default route goes outside the tunnel (en0)"* ]]
}

@test "through a tunnel: no default route is unverified" {
  tunnel_config
  allowed
  stub_fail trace6
  stub_answer dig '"203.0.113.53"'
  stub_answer ipinfo DE
  run "$CHECK"
  [ "$status" -eq 2 ]
  [[ "$output" == *"?    there is no default route"* ]]
}

@test "through a tunnel: an IPv6 exit in another country is a mismatch" {
  tunnel_config
  stub_answer route "interface: utun4"
  allowed
  stub_trace trace6 2001:db8::7 FR
  stub_answer dig '"203.0.113.53"'
  stub_answer ipinfo DE
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  Cloudflare: 2001:db8::7 (FR) — IPv6 goes outside the tunnel"* ]]
}

@test "through a tunnel: the resolver in another country" {
  tunnel_config
  stub_answer route "interface: utun4"
  allowed
  stub_answer dig '"203.0.113.53"'
  stub_answer ipinfo FR
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  name servers see the resolver 203.0.113.53 (FR) — DNS leaves outside the tunnel"* ]]
  stub_answer dig '"8.8.8.8"'
  run "$CHECK"
  [ "$status" -eq 0 ]
  [[ "$output" == *"WARN  the resolver 8.8.8.8 is public, its node is in FR, not in DE"* ]]
}

@test "the route check: a host that leaves directly fails the check" {
  needs_jq
  standin_start
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'CLASH_API="http://127.0.0.1:9090"' 'ROUTE_HOSTS="a.example.com b.example.com"'
  allowed
  stub_answer connections '{"connections":[{"metadata":{"host":"a.example.com"},"chains":["proxy","exit"]},{"metadata":{"host":"b.example.com"},"chains":["direct"]}]}'
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  b.example.com leaves by direct"* ]]
}

@test "the route check: every host through the proxy" {
  needs_jq
  standin_start
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'CLASH_API="http://127.0.0.1:9090"' 'ROUTE_HOSTS="a.example.com"'
  allowed
  stub_answer connections '{"connections":[{"metadata":{"host":"a.example.com"},"chains":["proxy","exit"]}]}'
  run "$CHECK"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok    all 1 hosts leave through the proxy"* ]]
}

@test "the route check: an API that stays silent is a mismatch" {
  standin_start
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'CLASH_API="http://127.0.0.1:9090"' 'ROUTE_HOSTS="a.example.com"'
  allowed
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  the API at http://127.0.0.1:9090 did not answer"* ]]
}

@test "the credentials of the proxy are on no command line: curl gets them by its configuration" {
  standin_start
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://user:secret@127.0.0.1:$PORT\""
  allowed
  run "$CHECK"
  [ "$status" -eq 0 ]
  # Every public request names the proxy — in the configuration, never among the arguments.
  every_public_call_goes_through_the_proxy
  if sed 's/ config:.*//' "$STUB_DIR/calls" | grep -q secret; then return 1; fi
  run grep -c 'config:proxy = "socks5h://user:secret@127.0.0.1:'"$PORT"'"' "$STUB_DIR/calls"
  [ "$output" -ge 2 ]
}

@test "the secret of the API is on no command line either" {
  needs_jq
  standin_start
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" "CLASH_API=\"http://127.0.0.1:9090\"" 'CLASH_API_SECRET="s3cr3t"' 'ROUTE_HOSTS="a.example.com"'
  allowed
  stub_answer connections '{"connections":[{"metadata":{"host":"a.example.com"},"chains":["proxy"]}]}'
  run "$CHECK"
  [ "$status" -eq 0 ]
  if sed 's/ config:.*//' "$STUB_DIR/calls" | grep -q s3cr3t; then return 1; fi
  run grep -c 'config:header = "Authorization: Bearer s3cr3t"' "$STUB_DIR/calls"
  [ "$output" -ge 1 ]
}

@test "an answer that is not an address is no answer, and is not shown" {
  standin_start
  proxy_config
  stub_answer trace 'ip=not-an-address
loc=DE'
  stub_no_wait
  run "$CHECK"
  [ "$status" -eq 2 ]
  [[ "$output" == *"?    Cloudflare did not answer"* ]]
  [[ "$output" != *not-an-address* ]]
}

@test "the second service answering with what is not an address is a mismatch, and it is not shown" {
  standin_start
  proxy_config
  stub_trace trace 198.51.100.7 DE
  stub_answer ipify '<script>'
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  ipify answers with what is not an address"* ]]
  [[ "$output" != *"<script>"* ]]
}

@test "what the reputation service says is shown only when its shape is known" {
  standin_start
  proxy_config
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'IP_REPUTATION="1"'
  allowed
  stub_answer reputation "$(printf '{"198.51.100.7": {"proxy": "no", "risk": "x", "type": "Ho\033[2Jsting", "isocode": "D1", "status": "ok"}}')"
  run "$CHECK"
  [ "$status" -eq 0 ]
  [[ "$output" == *"WARN  proxycheck.io: country another place, not in DE (another geolocation database); type not told, risk not told"* ]]
  if printf '%s' "$output" | grep -q 'sting'; then return 1; fi
}

@test "through a tunnel: a resolver that is not an address is not shown" {
  tunnel_config
  stub_answer route "interface: utun4"
  allowed
  stub_fail trace6
  stub_answer dig '"not-an-address"'
  run "$CHECK"
  [[ "$output" != *not-an-address* ]]
}

@test "the route check: a route's name that cannot be shown is not shown" {
  needs_jq
  standin_start
  config_write 'COUNTRY="DE"' 'TIMEZONE="Europe/Berlin"' "PROXY=\"socks5://127.0.0.1:$PORT\"" 'CLASH_API="http://127.0.0.1:9090"' 'ROUTE_HOSTS="a.example.com"'
  allowed
  stub_answer connections '{"connections":[{"metadata":{"host":"a.example.com"},"chains":["direct \u001b[2Jx"]}]}'
  run "$CHECK"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  a.example.com leaves by a route that cannot be shown"* ]]
  if printf '%s' "$output" | grep -q '2J'; then return 1; fi
}
