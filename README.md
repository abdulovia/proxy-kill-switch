# proxy-kill-switch

A fail-closed kill switch for a proxy on macOS. Firefox gets a profile of its own that starts only when the exit address is verified — the right country, the pinned address — and is closed the moment the exit changes. Plain bash, no dependencies.

A browser with a proxy configured is not fail-closed by itself. It starts whether or not the proxy is up. WebRTC can offer the computer's own address by STUN, outside the proxy. And a proxy chain can fall back to another exit without anything on screen changing. This tool makes the wrong exit something you cannot miss: nothing protected starts without a verified exit, and a background guard closes it when the exit stops matching.

## How it works

| Command | What it does |
|---|---|
| `proxy-kill-switch check` | Verifies the exit: the proxy port, the exit address by two independent services, the country, the pinned address. Without a proxy also the default route, IPv6 and the resolver. |
| `proxy-kill-switch browser` | Firefox in a profile of its own, bound to the proxy, WebRTC set to proxy-only. Starts only when `check` passes. |
| `proxy-kill-switch guard` | A launchd agent: the local checks every 2 seconds, the exit address every 30. Closes the profile on a leak. `--dry-run` watches without closing. |

```
$ proxy-kill-switch check
pks check: country DE, time zone Europe/Berlin, checking through the proxy

Proxy
  ok    the proxy port accepts connections

Exit address
  ok    Cloudflare: 198.51.100.7 (DE)
  ok    ipify: the same address
  ok    one of the addresses pinned in the config
  —     The proxy resolves the names and chooses the address family: this computer's own resolver and route are no part of it

Time zone
  ok    system: Europe/Berlin

Result: fine (0 errors, 0 warnings, 0 unverified)
```

`check` exits 0 when the exit is fine, 1 on a mismatch, 2 when it could not be verified. `browser` refuses to start on anything but 0.

The guard keeps one of three states:

| State | When | What it does |
|---|---|---|
| `ok` | The exit is in the configured country and one of the pinned addresses. | Nothing. |
| `offline` | The proxy port is closed, or the exit does not answer. | Nothing: a profile bound to the proxy has nowhere to send to. |
| `leak` | The exit is in another country or not a pinned address; or the running profile's `prefs.js` lost its proxy or WebRTC lines. | Closes the profile; with changed preferences, moves `prefs.js` aside. |

Details: [docs/how-it-works.md](docs/how-it-works.md). What the guard sees and does is in `~/Library/Logs/proxy-kill-switch/guard.log`; `proxy-kill-switch guard status` shows it as it is now.

## Requirements

macOS, with the bash 3.2 it ships with, `curl` and [Firefox](https://www.mozilla.org/firefox/). `jq` only for the optional route check. Written for the system's own tools: nothing else is installed.

## Install

```
git clone https://github.com/abdulovia/proxy-kill-switch.git
cd proxy-kill-switch
make install
```

`make install` puts a link in `~/.local/bin`. `make install-short` adds `pks` as a short name. Nothing is copied: the checkout stays where it is, and `make uninstall` takes the links back.

## Quick start

1. A config, readable by you alone:

   ```
   mkdir -p ~/.config/proxy-kill-switch
   cp config.example ~/.config/proxy-kill-switch/config
   chmod 600 ~/.config/proxy-kill-switch/config
   ```

2. In it, three lines: the country the exit has to be in, its time zone, and the proxy. A local proxy is bound to `PROXY`; an empty `PROXY` means the system's route has to be a tunnel.

   ```
   COUNTRY="DE"
   TIMEZONE="Europe/Berlin"
   PROXY="socks5://127.0.0.1:1080"
   ```

3. Verify the exit, then pin the address:

   ```
   proxy-kill-switch check
   proxy-kill-switch check --pin
   ```

4. Open the protected profile:

   ```
   proxy-kill-switch browser
   ```

5. Keep it closed on a leak, from now on:

   ```
   proxy-kill-switch guard install
   ```

The profile is new and separate from the Firefox you browse with: no history, no cookies, no extensions, no session to restore.

## Configuration

A line of the config is `KEY="value"`; the file is read, never sourced. Every key: [docs/configuration.md](docs/configuration.md).

| Key | What it is |
|---|---|
| `COUNTRY`, `TIMEZONE` | Required. The country of the exit, two letters; its zone, as under `/usr/share/zoneinfo`. |
| `PROXY` | The proxy the profile is bound to: `http`, `socks5` or `socks5h`, without credentials. Empty: no proxy. |
| `EXIT_IP4` | The pinned exit address, as `check --pin` writes it. Empty: every address in `COUNTRY` passes. |
| `IP_REPUTATION` | `1` to have `check` look the address up at proxycheck.io: hosting, proxy and VPN lists. Off by default. |
| `CLASH_API`, `ROUTE_HOSTS` | Optional: the proxy client's Clash-compatible API, and the hosts whose route through it `check` compares. |
| `LANGS`, `UI_LANG` | What sites are offered as languages, and the language of the interface. |
| `FIREFOX_BIN` | Where Firefox is, when the tool does not find it: an executable called `firefox`. |

Variables for one run: `PKS_CONFIG` (another config file), `PKS_LOG` (another log), `PKS_TIMEOUT` (seconds, one request), `PKS_FAST` and `PKS_SLOW` (the guard's periods).

## What it does not do

- **It is not a firewall.** Between two rounds the traffic flows unchecked: 2 seconds locally, 30 for the exit address. A rule that lets the profile reach nothing but the proxy is the hard guarantee; [docs/security.md](docs/security.md) names the tools for it.
- **It is for Firefox, on macOS.** Other applications are not protected. Firefox here is the browser whose executable is called `firefox` — Firefox, ESR, Developer Edition, Nightly — because that is how the guard finds the profile's processes. A browser of another name is refused, not left unprotected.
- **It does not change what a site can learn from the browser beyond the address**, and it does not change where you are. Which service allows which country or address is that service's own policy.
- **The proxy's operator sees where the traffic goes.**

What the profile changes about the browser: [docs/webrtc.md](docs/webrtc.md). The threat model: [docs/security.md](docs/security.md).

## The network

`check` and `guard` talk to Cloudflare and ipify for the exit address; without a proxy also to ipinfo.io and to a name hosted by Google for the DNS check; with `IP_REPUTATION="1"` to proxycheck.io. With a proxy, every one of these requests goes through it. The list: [docs/network.md](docs/network.md).

## Related projects

- [vpn-kill-switch/killswitch](https://github.com/vpn-kill-switch/killswitch) — a kill switch for VPN clients on macOS. This tool is for a proxy, and for one browser profile.
- [InterceptSuite/ProxyBridge](https://github.com/InterceptSuite/ProxyBridge) routes an application's TCP and UDP into a SOCKS5 proxy at the level of the system; [objective-see/LuLu](https://github.com/objective-see/LuLu) is a firewall. Either closes what a guard that polls cannot.
- [pyllyukko/user.js](https://github.com/pyllyukko/user.js) — a hardened configuration for Firefox. This tool writes the few lines that matter for the exit.

## Development

```
make check     # shellcheck at its strictest, shfmt, the public audit, the tests
```

The tests need `bats-core` (`brew install bats-core`), and nothing else: the network is stood in for by doubles. [CONTRIBUTING.md](CONTRIBUTING.md) has the rest.

## License

[MIT](LICENSE)
