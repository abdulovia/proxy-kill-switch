# Troubleshooting

## `pks: there is no config at …`

Copy `config.example` to the path the message names, and `chmod 600` it.

## `pks: …/config:3: unknown key TIMZNE`

A key is misspelled, or not one of [configuration.md](configuration.md). The tool stops rather than run with a check it does not know about. The line number is in the message.

## `pks: …/config:3: COUNTRY is set twice`

Two lines set the same key. The tool stops rather than take the last one: the first may be the one you meant.

## `pks: PROXY: the scheme is not one of http, socks5 and socks5h`

`PROXY` names an `https` proxy, or a scheme the tool does not know. The profile can be bound to an `http`, `socks5` or `socks5h` proxy; a local client that offers the same proxy that way is how to use one.

## `pks: FIREFOX_BIN: the executable has to be called firefox`

`FIREFOX_BIN` points at a browser of another name — a fork, or a wrapper. The guard finds the processes of the profile by the name `firefox`; with another name the profile would start, and never be closed. Firefox, ESR, Developer Edition and Nightly carry that name: point `FIREFOX_BIN` at `Contents/MacOS/firefox` inside the bundle.

## `pks: PROXY carries credentials, and Firefox cannot use them`

Firefox takes the proxy's host and port from its settings, and no password. Point `PROXY` at a local proxy that needs none; `check` and the guard accept credentials, `browser` does not.

## `FAIL  the proxy is not reachable at 127.0.0.1:1080`

The proxy client is not running, or listens on another port or address. `PROXY` names the port the client offers on this computer, not the port of a server elsewhere.

## `Result: UNVERIFIED` — `Cloudflare did not answer`

The proxy is up and does not pass the request: the chain behind it is down, or the client's rules send this request somewhere that does not answer. `check` says so rather than assume an exit.

## `FAIL  ipify: 203.0.113.9 — another address`

Two services see two different addresses: the proxy sends requests by more than one path. That is a mismatch on purpose — a profile that can appear from two addresses is not pinned to either.

## `FAIL  not one of the addresses pinned in the config`

The exit address changed. When that is expected, pin the new one: `proxy-kill-switch check --pin`. The guard reads the config again on its own; its next log line says `config read again`.

## The guard closes the profile at once: `the proxy, or the WebRTC proxy-only mode, of the profile is switched off`

Something wrote the profile's `prefs.js`: an extension, `about:config`, a sync. The guard moved the file aside (`prefs.js.drift-<time>`) and the next start writes `user.js` anew. Check the moved file for what changed before you delete it.

## `Firefox is already running, but is not responding`

A process of the profile survived — after a crash, or after the guard closed it from above — and holds the profile's lock. `proxy-kill-switch guard status` lists the profile's processes; `browser` removes the orphans itself on the next start.

## `the config cannot be read` in the guard's log

The guard read the config again and found it broken. It closed the profile and tries every five seconds; the line before it in the log says what is wrong with the file.

## A warning about the time zone

`the system is in America/New_York, the exit in Europe/Berlin` — the system and the exit are in different zones. The protected profile reports the exit's zone, so this is a warning and not an error. Other applications on the computer still report the system's.

## `proxycheck.io did not answer (without a key: 100 requests a day)`

The reputation lookup is on and the service is out of free requests, or down. The address is not rated; nothing else is affected. Leave `IP_REPUTATION` out to skip the lookup.

## `the route check needs jq`

`ROUTE_HOSTS` is set. `brew install jq`, or leave `ROUTE_HOSTS` and `CLASH_API` out.

## Where the log is, and what the guard would close

The guard's log is `~/Library/Logs/proxy-kill-switch/guard.log`, whoever runs the guard: under launchd the lines go there; in a terminal they also go to the terminal. `proxy-kill-switch guard status` shows its last lines, and what the guard sees now. To see what the guard would close, without closing anything: `proxy-kill-switch guard run --once --dry-run`.
