# Security

proxy-kill-switch exists for one claim: **the protected profile uses the exit address that was verified, and no other.** A report that shows otherwise is the most valuable report there is.

## The model

- The computer runs macOS; the proxy, or the tunnel, is the user's own and is trusted for where it sends the traffic.
- What must not happen: the protected profile reaching a site from this computer's own address, or from an address that was not verified — because the proxy is down, because the chain fell back to another exit, because WebRTC went around the proxy, or because the profile's settings were changed.
- The guard polls. It is not a firewall, and it does not claim to be one.

## What is guaranteed

- **The profile does not start without a verified exit.** `browser` runs `check` first and refuses everything but a clean result: the proxy's port open, the country right, two services agreeing on the address, the address one of the pinned ones when there are any.
- **The profile has no path but the proxy's.** Its proxy setting has no fallback to a direct connection, DNS goes by the proxy, and WebRTC is proxy-only ([webrtc.md](webrtc.md)).
- **A changed exit closes the profile.** Within `PKS_SLOW` seconds of the change (30 by default) the guard measures the exit, and on another country or address it closes the profile. A profile with changed `prefs.js` is closed within `PKS_FAST` seconds (2 by default) — as soon as it runs, in both modes, and with the proxy's port closed as well.
- **A config that becomes unreadable closes the profile**, and keeps it closed until the config can be read again.
- **Credentials of the proxy do not reach the log, the status, the profile, or a command line.** They are replaced by `***` wherever the proxy is named, they are given to `curl` in its configuration to read, and `browser` refuses a proxy that has them.
- **What the network says is not shown as it came.** An answer that is not an address, a country that is not two letters, a route's name with other characters than a name's own: none of them reaches the terminal, and none counts as a verification.

## What is not guaranteed

- **The time between two rounds.** The guard measures every 2 and every 30 seconds; in between, traffic flows unchecked. If the proxy falls back to another exit right after a measurement, the profile sends from that exit for up to 30 seconds.
- **`offline` is an inference.** When the proxy's port is closed the guard leaves a profile that is in order alone, inferring that a profile bound to the proxy has nowhere to send to. That holds for the pages; whether this Firefox version's internal services try a direct connection is not measured.
- **UDP, outside of Firefox's WebRTC.** Nothing is filtered at the level of packets.
- **Other applications.** Only the profile is protected. Anything else on the computer goes where the system goes.
- **The browser beyond the address.** Fonts, GPU, screen, timing: a page can read them, and this tool does not change them. It changes what has to agree with the exit — the address, the zone, the languages.
- **The proxy's operator**, who sees where the traffic goes.

## The hard guarantee

Between two rounds nothing is checked; a rule that lets the profile's processes reach nothing but the proxy checks always. Two open-source tools do that on macOS:

- [LuLu](https://github.com/objective-see/LuLu) (Objective-See): the firewall. A rule for Firefox's processes that allows the proxy's address and port, and denies the rest.
- [ProxyBridge](https://github.com/InterceptSuite/ProxyBridge): routes an application's TCP and UDP into a SOCKS5 proxy at the level of the system — WebRTC included, for any application.

Either is a complement, not a replacement for the exit check: a firewall does not notice a proxy chain falling back to another exit.

## Out of scope

Making traffic look like something else, for a provider's anti-fraud systems. The tool keeps the applications it protects on the exit that was verified; what a service makes of that exit, and of the browser, is that service's own decision.

## Reporting

See [SECURITY.md](../SECURITY.md). Never include your real address, your config or your profile in a report.
