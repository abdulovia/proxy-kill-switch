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

## `pks: Firefox was not found — set FIREFOX_BIN in …/config to its executable`

Firefox is looked for as `Firefox.app` and `Firefox Developer Edition.app` in `/Applications`, and as `Firefox.app` in `~/Applications`. Another place, or ESR and Nightly: name the executable in `FIREFOX_BIN`, as above.

## `pks: the exit is not confirmed — make 'pks check' pass first`

`browser` refused to open the profile: `check` did not exit 0, and what it found is on the lines above the message. The profile starts from a verified exit only — this is the tool working, not failing. `proxy-kill-switch check` says which line is not `ok`.

## `pks: PROXY carries credentials, and Firefox cannot use them`

Firefox takes the proxy's host and port from its settings, and no password. Point `PROXY` at a local proxy that needs none; `check` and the guard accept credentials, `browser` does not.

## `FAIL  the proxy is not reachable at 127.0.0.1:1080`

The proxy client is not running, or listens on another port or address. `PROXY` names the port the client offers on this computer, not the port of a server elsewhere.

## `FAIL  the default route goes outside the tunnel (en0)`

Without a proxy, `check` demands that the system's default route go through a tunnel: a VPN client's interface, `utun` by default. The VPN is down, or it uses an interface of another name — then name it in `IF_PATTERN`. The exit address is measured as well, and says where the traffic really leaves.

## `Result: UNVERIFIED` — `Cloudflare did not answer`

The proxy is up and does not pass the request: the chain behind it is down, or the client's rules send this request somewhere that does not answer. `check` says so rather than assume an exit.

## `FAIL  ipify: 203.0.113.9 — another address`

Two services see two different addresses: the proxy sends requests by more than one path. That is a mismatch on purpose — a profile that can appear from two addresses is not pinned to either.

## `FAIL  not one of the addresses pinned in the config`

The exit address changed. When that is expected, pin the new one: `proxy-kill-switch check --pin`. The guard reads the config again on its own; its next log line says `config read again`.

## `FAIL  ipify answers with what is not an address — the exit is not confirmed by a second service`

The second service answered, but with something else: a captive page of the proxy, or a filter's answer in its place. The exit is not confirmed, and `check` does not print what came back. Run `proxy-kill-switch check` again; when it stays, the proxy, or something behind it, puts its own answer in place of ipify's.

## `FAIL  a.example.com leaves by a route that cannot be shown`

The route check: the proxy client's API says the connection to the host does not leave through the proxy, and names the route with characters the tool does not print. Which route it is, the client's own interface shows. It is a mismatch: the host's traffic does not go where the check demands.

## `FAIL  a.example.com: the API shows no connection through the proxy`

The route check: the connection to the host was opened through the proxy, and the client's API does not list it. The client may have finished it at once, or the host is sent by a rule the API shows differently. One host is one line; a host the proxy reaches reliably keeps the check exact.

## The guard closes the profile at once: `the profile's proxy, or its WebRTC proxy-only mode, is switched off`

Two causes, and the log's line before it tells which.

`config read again` — `PROXY` was changed in the config while the profile ran. The profile was bound to the previous proxy, and the guard compares what it runs with against the proxy the config names now. Start it again: `proxy-kill-switch browser` writes the new lines into the profile before Firefox starts.

No such line — something else wrote the profile's `prefs.js`: an extension, `about:config`, a sync. The guard moved the file aside (`prefs.js.drift-<time>`) and the next start writes `user.js` anew. Check the moved file for what changed before you delete it.

## The guard closes the profile right after the config was edited

The guard reads the config again as soon as its content changes, and measures the exit in that round. A new `COUNTRY`, or new pinned addresses, can make the exit a mismatch — `leak`, by the exit — and the profile is closed, as after any change of the exit. When the edit was meant for the exit as it is, `proxy-kill-switch check` says which line fails.

## `Firefox is already running, but is not responding`

A process of the profile survived — after a crash, or after the guard closed it from above — and holds the profile's lock. `proxy-kill-switch guard status` lists the profile's processes; `browser` removes the orphans itself on the next start.

## `config unreadable` in the guard's log

The guard read the config again and found it broken. It closed the profile and tries every five seconds; the log line says what is wrong with the file, in the words `proxy-kill-switch check` would use.

## A warning about the time zone

`the system is in America/New_York, the exit in Europe/Berlin` — the system and the exit are in different zones. The protected profile reports the exit's zone, so this is a warning and not an error. Other applications on the computer still report the system's.

## `proxycheck.io did not answer (without a key: 100 requests a day)`

The reputation lookup is on and the service is out of free requests, or down. The address is not rated; nothing else is affected. Leave `IP_REPUTATION` out to skip the lookup.

## `the route check needs jq`

`ROUTE_HOSTS` is set. `brew install jq`, or leave `ROUTE_HOSTS` and `CLASH_API` out.

## Links still open in your own browser

The handler is built, and the default browser is another one: `proxy-kill-switch guard status` says which in its `Browser:` line. System Settings → Desktop & Dock → Default web browser → Proxy Kill Switch Browser. Put your own browser back afterwards: every `http` and `https` link goes to the protected profile while the handler is the default.

## `launchd: the agent is not loaded`

`guard status` finds no agent: it was not installed, or `guard uninstall` removed it. Meanwhile the guard runs only while `proxy-kill-switch guard run` runs in a terminal. `proxy-kill-switch guard install` loads it again.

## Where the log is, and what the guard would close

The guard's log is `~/Library/Logs/proxy-kill-switch/guard.log`, whoever runs the guard: under launchd the lines go there; in a terminal they also go to the terminal. The file is readable by its owner alone — it names the exit address. `proxy-kill-switch guard status` shows its last lines, and what the guard sees now. To see what the guard would close, without closing anything: `proxy-kill-switch guard run --once --dry-run`.
