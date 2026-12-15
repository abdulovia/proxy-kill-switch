# Contributing

proxy-kill-switch is small on purpose: three commands and a library, in the bash macOS ships with. Contributions that keep it that way are welcome.

## Development setup

```
git clone https://github.com/abdulovia/proxy-kill-switch.git
cd proxy-kill-switch
brew install shellcheck shfmt bats-core
make check
```

To use the tool you need a proxy; to work on the code you do not. The tests need `bats-core` and the tools of macOS; some need `jq` or `python3` as well, and are skipped without. The network is stood in for by doubles, and the proxy by a local port.

## Tests

| Command | What it needs | What it proves |
|---|---|---|
| `test/lint.sh` | shellcheck, shfmt | every script clean at shellcheck's strictest level; formatted; nothing only a newer bash than 3.2 can do; the executable bits; nothing personal or secret in what would be published |
| `bats test` | bats-core, macOS; `jq` and `python3` for some | the config, the proxy URL, the profile's preferences on their own; `check`, `guard` and `browser` end to end against the doubles; `test/proxy-real.bats` the requests as the real `curl` makes them, to a stand-in proxy that speaks HTTP and SOCKS5. CI runs them under the bash macOS ships with |

`make check` runs both. In CI, lint runs on Linux and the tests on macOS: the tests use the tools of macOS.

The doubles are in `test/lib/stub.bash`: `curl`, `dig` and `route` answer from files, `ps` and `lsof` report a `sleep` as the Firefox of the protected profile, and `/usr/bin/nc` keeps a port open for the proxy. `test/lib/probe-proxy.py` is a small proxy on a local port for the tests that let the real `curl` run: it notes what it is asked, and answers just enough for `curl` to go on. Nothing a test runs reaches the network, and nothing a test closes is anything but a process the test started.

## What to follow

- **The security claim comes first.** A change that touches the gate before the profile starts, the guard, or the lines the profile is given needs a test that would have failed without it, and a line in [docs/security.md](docs/security.md) if it changes how something works.
- **No secrets, no personal data.** `test/audit-public.sh` runs in CI and fails on a home path, a public address, a key, an e-mail address, a date that is not written `2026-01-31`, and a script other than Latin outside the Russian README. Never commit a config, a profile, an address of your own, or a capture. The documentation uses the documentation ranges: `192.0.2.0/24`, `198.51.100.0/24`, `203.0.113.0/24`, `2001:db8::/32`.
- **bash 3.2 is the floor** (what macOS ships): no `mapfile`, no associative arrays, no negative array subscripts — in the tests as well, since CI runs them under that bash — and `${arr[@]+"${arr[@]}"}` for an array that may be empty. Shellcheck enforces the rest; the lint looks for the subscripts.
- **No statement that is meant to fail.** The library is called from the tests under errexit: a command whose status is examined goes into an `if`, behind `||`, or into a `case` — never bare.
- **The config is read, never sourced.** A new setting is a key on `CONFIG_KEYS`, a line in `config.example`, and a row in [docs/configuration.md](docs/configuration.md).
- **Commit messages** name the part and say what changed: `check: …`, `browser: …`, `guard: …`, `lib: …`, `test: …`, `docs: …`, `ci: …`, and `chore:` for what belongs to no part. One change per commit.
- **English** in code and comments, with the why next to the what. The README is translated; the code is not.
- **What a service answers is data, not text to print.** A value that came from the network reaches the terminal through `showable`, or not at all; the tests have one case for each answer that is not what the service was asked for.

## Pull requests

1. Open an issue first for anything larger than a fix: the design is small, and a change in it is worth a word before the code.
2. Fork, branch from `main`, make your change with its test.
3. `make check` passes locally.
4. The pull request template asks what the change is for and how you know it works.

## Documentation

[README.md](README.md) is the source; [README.ru.md](README.ru.md) follows it. A translation states the release it follows; when the English README changes, update the translation in the same pull request when you can, or leave a note that it lags. The other documents are in English only.

## Questions and reports

[Issues](https://github.com/abdulovia/proxy-kill-switch/issues) for bugs and features. A vulnerability goes to [SECURITY.md](SECURITY.md), never to a public issue.
