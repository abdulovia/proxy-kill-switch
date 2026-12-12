# Configuration

## Where

`~/.config/proxy-kill-switch/config`, or `$XDG_CONFIG_HOME/proxy-kill-switch/config` when `XDG_CONFIG_HOME` is set. `PKS_CONFIG` names another file for one run. The profiles live next to the config, in `profiles/`; `PKS_DATA_DIR` moves them.

Make the file readable by you alone: `chmod 600`. It holds the proxy and the pinned addresses, and `check` says so when others can read it.

## How it is read

The file is read, never sourced. That has three consequences:

- A line is `KEY="value"`, a comment (`#` at the start of the line) or empty. Nothing else is accepted, and nothing may follow the closing quote.
- A value is taken as it is written: no variables, no commands, no escapes. It cannot hold a double quote. A line ending from Windows is fine.
- A key that is not in the table below stops the tool, by name and line number. A mistyped key would otherwise leave a check quietly off. So does a key that is set twice: of two lines, one would quietly win.

The same lines go for `config.example`: it is a valid config as it is.

## The keys

| Key | Required | Default | What it is |
|---|---|---|---|
| `COUNTRY` | yes | — | The country the exit address has to be in, two letters. Given in lower case on the command line (`--country fr`), it is read in capitals. |
| `TIMEZONE` | yes | — | The zone of the exit, as under `/usr/share/zoneinfo`, for example `Europe/Berlin`. The profile reports it to sites. |
| `PROXY` | no | empty | The proxy the profile is bound to: `http`, `socks5` or `socks5h`, as `scheme://host:port`. Empty: no proxy, and the default route has to be a tunnel. |
| `EXIT_IP4` | no | empty | The pinned exit address, one or several separated by spaces. `check --pin` writes it. Empty: every address in `COUNTRY` passes. |
| `IF_PATTERN` | no | `^utun[0-9]+$` | Without a proxy: the regular expression the interfaces of the default route have to match. `utun` is what the VPN clients of macOS create. An empty value falls back to the default — the check cannot be allowed to match nothing. |
| `CLASH_API` | no | empty | The base URL of the proxy client's Clash-compatible API, for example `http://127.0.0.1:9090`. sing-box and mihomo have one. |
| `CLASH_API_SECRET` | no | empty | The secret the API wants, when it wants one. |
| `ROUTE_HOSTS` | no | empty | Host names, separated by spaces, whose route `check` compares through the API: none of them may leave `direct`. Needs `CLASH_API` and `jq`. |
| `FIREFOX_BIN` | no | — | The executable of Firefox, when it is not one of the three the tool looks for: `/Applications/Firefox.app`, `/Applications/Firefox Developer Edition.app`, `~/Applications/Firefox.app`. It has to be called `firefox`: the guard finds the processes of the profile by that name. |
| `LANGS` | no | `en-US, en` | What sites are offered as languages: language codes, comma-separated. Goes into `intl.accept_languages`. |
| `UI_LANG` | no | `en-US` | The language of the profile's interface: one code. Goes into `intl.locale.requested`. |
| `IP_REPUTATION` | no | off | `1` to have `check` look the exit address up at proxycheck.io: its type (hosting or not) and whether it is on proxy and VPN lists. |

### `PROXY`

`socks5://127.0.0.1:1080`, `http://127.0.0.1:7890`, `socks5h://[2001:db8::1]:1080`, `http://[2001:db8::1]:3128`.

- The port may be left out: 80 for `http`, 1080 otherwise.
- `https` is not taken. `curl` would talk TLS to such a proxy, and the profile would not — Firefox's proxy settings have a host and a port — so the check would verify another path than the one the profile takes. A local client that offers the same proxy as `http` or `socks5` is the way to use one.
- Credentials (`user:password@`) are accepted for `check` and the guard, and never printed: both show `***` in their place. **`browser` refuses them**: Firefox cannot take credentials from its proxy settings. Point `PROXY` at a local proxy that needs none.
- The first `@` ends the credentials: a password cannot hold one.
- The host is resolved by the system when `PROXY` names one instead of an address — by the profile as much as by `check`. An address makes no query.
- With a proxy, every request of `check` to a public service goes through it — [network.md](network.md).

### Without a proxy

With `PROXY` empty the exit is wherever the default route leads. `check` and `guard` then verify that route (`IF_PATTERN`), the addresses over IPv4 and IPv6, and which resolver name servers see. Nothing is bound to anything: an application started outside the profile goes where the system goes.

## The time zone and the languages

The profile reports `TIMEZONE`, `LANGS` and `UI_LANG`, not what the system has: what a site sees of the profile has to agree with the exit. `check` warns when the system is in another zone than the exit — a warning, not an error, because the profile overrides it for its own window.

## For one run

| Variable | What it does |
|---|---|
| `PKS_CONFIG` | Another config file. |
| `PKS_DATA_DIR` | Another directory for the profiles. |
| `PKS_LOG` | Another log for the guard. |
| `PKS_TIMEOUT` | Seconds for one request; 8. |
| `PKS_FAST`, `PKS_SLOW` | The guard's periods in seconds: the local checks every 2, the exit address every 30. |
