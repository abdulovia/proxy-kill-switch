# How it works

## `check`

One run, from top to bottom. Every line is a verdict: `ok`, `FAIL` (an error), `WARN` (a warning) or `??` (could not be verified). The exit status follows the counts: 0 when there is no error and nothing unverified, 1 on an error, 2 when something could not be verified.

| Section | With a proxy | Without a proxy |
|---|---|---|
| **Proxy** or **Route** | The port of the proxy accepts connections. | The default route's interfaces match `IF_PATTERN`. |
| **Exit address** | Cloudflare's `trace` says the address and its country; ipify has to say the same address; and the address has to be one of those pinned, when there are pinned ones. | The same. |
| **IPv6**, **DNS** | Not checked: the proxy resolves the names and chooses the address family. | IPv6 has to be absent or in the country. The resolver name servers see has to be in the country, or to be a public one whose node can be anywhere. |
| **Routed hosts** | When `CLASH_API` and `ROUTE_HOSTS` are set: a connection is opened through the proxy to every host — the way the proxy speaks, HTTP's `CONNECT` or SOCKS — and held until the client's API has said whether it leaves `direct`. | — |
| **Time zone** | The system's zone against `TIMEZONE`: a warning when they differ. | The same. |
| **Address reputation** | With `IP_REPUTATION="1"`: proxycheck.io on the address. Warnings only. | The same. |

Two services have to agree on the address because a proxy chain can send one request one way and the next another. A request is repeated up to three times: some proxies drop single requests when they switch transport, and a false "there is no exit" costs more than a lost second. An answer that is not an address, or a country that is not two letters, counts as no answer: nothing a service says is printed as it came.

Every request goes through the proxy as the profile's traffic does: with `socks5`, the names are resolved by the proxy (`socks5h` to `curl`), and a proxy's credentials, when `PROXY` carries them, are given to `curl` in its configuration — never on a command line, where another process could read them.

`--quiet` prints what is not `ok`, and the result. `--country XX` takes the country of the exit from the command line for this run. `--pin` writes the verified address into `EXIT_IP4` of the config, without printing it — the pinning itself is a line in the guard's log: the country has to be right, both services have to agree, and nothing else may be wrong. An address that no longer matches the old pin is exactly what `--pin` is for, so the old pin is not compared.

## `browser`

1. The profile's `user.js` is written anew. Firefox reads it at every start and lets it undo whatever was changed in `about:config`, so what the file says is what the profile gets.
2. Processes left from a profile that was killed are removed: they hold the profile's lock, and Firefox would refuse to start.
3. `check --quiet` runs. Anything but exit status 0, and the profile is not opened.
4. When the profile does not run, the lines of the binding are written into its `prefs.js` as well. Firefox writes that file while it runs, and the guard compares it with the lines of the binding (below). After `PROXY` was changed in the config, the file still holds the old lines until Firefox has written the new ones: left as it is, the guard would close the profile at its first moment, for a change nobody made.
5. Firefox starts with `--new-instance --profile <dir>` and `TZ=<TIMEZONE>`. To a profile that is already running, Firefox itself forwards the new addresses — a link from another application opens in the window with the profile's session — and `prefs.js` is not touched: Firefox has it open.

The profile is `profiles/firefox-<COUNTRY>` next to the config. Another country gets another profile.

### The URL handler

`browser install-handler` builds `~/Applications/Proxy Kill Switch Browser.app`: a small application registered with LaunchServices for `http` and `https`, which hands every link to `proxy-kill-switch browser`. An application that signs in through the system browser opens its link in the default browser; make the handler the default browser for the time of such a sign-in, and the link lands in the protected profile. `browser remove-handler` removes it.

A link is a call of `browser`, so it passes the same check: with the exit not confirmed, the profile does not open and the notification says why. `guard status` names the default browser: only while it is the handler do links land in the protected profile.

The handler has the path of the installed command in it. Move the checkout, or install it under another path, and build it again.

## `guard`

A round, over and over:

1. **Did the config change?** Its content is compared every round, not its time and size: an edit within the same second, to the same size, is seen as well. When it changed, it is read again, and the exit is measured in this round — the country or the pinned addresses may have changed with it. A config that cannot be read names no exit the profile may use: the profile is closed, the state is `offline`, and the guard tries again.
2. **The profile**, every round, and first: while a protected profile runs, whether its `prefs.js` still has the critical lines. The check is local and depends on nothing else — it holds with the proxy's port closed, and through a tunnel. Only the profiles that run are compared, of whatever country: a backup copy, or a profile that is not open, may hold any lines.
3. **The proxy's port**, every round.
4. **The exit address**, every `PKS_SLOW` seconds, and at once after a round that found something locally.

What one round can conclude:

| State | Found | What follows |
|---|---|---|
| `ok` | The exit is in `COUNTRY` and one of the pinned addresses. | Nothing. |
| `offline` | The proxy's port is closed; or the exit does not answer; or there is no default route. | Nothing is closed. The next round comes after 5 seconds. |
| `leak`, by the exit | Another country, or not a pinned address. | The profile is closed. |
| `leak`, by the profile | The `prefs.js` of a running protected profile lacks a critical line, or has it changed. | The profile is closed, and its `prefs.js` is moved aside as `prefs.js.drift-<time>`: Firefox would read it at the next start. |

The profile is compared with the lines the config names now. After `PROXY` was changed, a profile that still runs is bound to the previous one: it is closed, whether or not the new proxy is up already. Through a tunnel only the WebRTC lines are compared: there is no proxy to be bound to.

"Closed" is TERM, two seconds, KILL — to the main process of the profile and its content processes, found by the profile's path in their arguments and open files. The Firefox you browse with is never among them.

`guard status` shows all of it as it is now: the path — the proxy's port, or where the default route goes —, the exit address, the profile's processes, whether its preferences are in place, which browser is the default (a link lands in the protected profile only when it is the handler), and the last lines of the log. With the proxy's port closed there is nothing to ask the network, and the exit says `offline` without a request.

The state is logged when it changes, and shown as a notification. `--dry-run` logs what would be closed and closes nothing. `--once` is one round.

### As an agent

`guard install` writes `~/Library/LaunchAgents/io.github.abdulovia.proxy-kill-switch.guard.plist` and loads it: the guard starts at login and is restarted by launchd when it ends. `guard status` shows what the guard sees now. `guard uninstall` unloads it and removes the plist; the profile stays.

The agent runs the command as it is installed: the link in `~/.local/bin`, or the checkout's own `bin/`. Move the checkout, and run `guard install` again.

### The log

`~/Library/Logs/proxy-kill-switch/guard.log`. Whoever runs the guard, every line goes into the file; run in a terminal, the same lines are printed there as well. The file is readable by its owner alone — it names the exit address —, and `guard install` creates it that way before launchd can: launchd would make it readable by everyone. Under launchd the guard's output is the file itself, and the agent says so with `PKS_AGENT=1`: otherwise every line would be there twice. When the file grows past a megabyte it is copied to `guard.log.1` and starts over. The proxy is named in it without its credentials.

## Where everything is

| What | Where |
|---|---|
| Config | `~/.config/proxy-kill-switch/config` |
| Profiles | `~/.config/proxy-kill-switch/profiles/firefox-<COUNTRY>` |
| Log | `~/Library/Logs/proxy-kill-switch/guard.log` |
| The agent | `~/Library/LaunchAgents/io.github.abdulovia.proxy-kill-switch.guard.plist` |
| The URL handler | `~/Applications/Proxy Kill Switch Browser.app` |

`PKS_CONFIG` names another config file — the profiles live next to it —, `PKS_DATA_DIR` another directory for the profiles, `PKS_LOG` another log: [configuration.md](configuration.md).
