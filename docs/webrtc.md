# WebRTC in the protected profile

A proxy setting in a browser covers what the browser sends over TCP and what it resolves over the proxy's protocol. It does not cover WebRTC: to find a path to the other end, a page's `RTCPeerConnection` asks the STUN servers of the public internet over UDP, and the answers carry the addresses of this computer — the one the proxy was meant to hide. A browser "behind a proxy" that has WebRTC on is not behind a proxy as far as those servers are concerned.

## What the profile does

WebRTC stays on, and works through the proxy only. Three lines of `user.js`:

```
user_pref("media.peerconnection.ice.proxy_only_if_behind_proxy", true);
user_pref("media.peerconnection.ice.default_address_only", true);
user_pref("media.peerconnection.ice.no_host", true);
```

Behind a proxy, Firefox then opens no UDP socket for ICE: STUN does not leave outside the proxy, and a page that collects ICE candidates gets none. `RTCPeerConnection` is there for a page that needs it.

Verified with Firefox 162, behind a SOCKS5 proxy: `RTCPeerConnection` is defined, and a page that gathers candidates for three public STUN servers ends up with none — two runs out of two.

WebRTC is not switched off altogether (`media.peerconnection.enabled = false`): a page that needs `RTCPeerConnection` for a call would find none, and a browser without it is itself something a page can tell.

These three lines, and with `PROXY` set the lines of the proxy below, are what the guard compares the `prefs.js` of a running profile with. A profile whose `user.js` was written with them but whose `prefs.js` lost them, or has them changed, is closed. Through a tunnel, with no proxy, only these three count.

## What else the profile sets

| Lines | Why |
|---|---|
| `network.proxy.type`, the proxy host and port, `socks_remote_dns` (with `PROXY`) | The profile is bound to the proxy. `share_proxy_settings` is a checkbox in the interface and sets nothing by itself: HTTP and SOCKS are set explicitly. |
| `network.trr.mode = 5`, `doh-rollout.enabled = false` | No DNS over HTTPS of Firefox's own choosing: names are resolved on the path the profile is bound to. |
| `network.captive-portal-service.enabled = false`, `network.connectivity-service.enabled = false` | No connectivity probes of Firefox's own. |
| `geo.enabled = false` | Sites are not told where the computer is. |
| `intl.accept_languages`, `intl.locale.requested`, `browser.search.region` | The exit's languages and region, from the config — not the system's. |
| Home page, new-tab page, suggestions, telemetry | Off: the profile is for what must not see this computer's address. |

## What is not covered

- **Firefox's own services.** With the proxy's port closed, pages do not load. Whether this Firefox version's internal services still try to reach anything directly is not something this tool measures; a firewall rule for the profile's processes is what closes that ([security.md](security.md)).
- **The browser's other signals.** Fonts, the GPU, the screen, the time it takes: a page can read them. The profile changes what has to agree with the exit — the address, the zone, the languages — and nothing else.
- **Chromium.** Chromium-based browsers take `--webrtc-ip-handling-policy=disable_non_proxied_udp` for the same effect. The variant with `--force-` in front is read by headless shell and by tests only: a browser started with it leaks as if it had no flag. This tool does not manage a Chromium profile.

## Checking it

In the protected profile, open a page that lists the browser's WebRTC candidates (BrowserLeaks keeps one). What to expect: `RTCPeerConnection` is present, and the list of candidates is empty.
