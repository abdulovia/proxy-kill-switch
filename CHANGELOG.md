# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-12-15

### Added

- `check`: verifies the exit — the proxy's port, the address by Cloudflare and ipify, the country, the pinned address; without a proxy the default route, IPv6 and the resolver; optional route check through the proxy client's Clash-compatible API; optional lookup of the address at proxycheck.io. Exit status 0, 1 or 2. `--quiet`, `--country`, `--pin`.
- `browser`: a Firefox profile of its own, bound to the proxy, with WebRTC set to proxy-only; starts only when `check` passes. `install-handler` for the links an application opens in the system browser.
- `guard`: a launchd agent that closes the profile when the exit stops matching or the profile's preferences change. `--dry-run`, `--once`, `status`. Reads the config again when its content changes; closes the profile when it becomes unreadable.
- A config that is read and validated, never sourced.
- `install.sh` behind a `Makefile`, tests on `bats-core`, a public audit, CI.

[Unreleased]: https://github.com/abdulovia/proxy-kill-switch/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/abdulovia/proxy-kill-switch/releases/tag/v0.1.0
