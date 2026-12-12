# The network

Everything the tool sends, and when. With `PROXY` set, every request to a public service goes through it: the services see the exit address, never this computer's own. Without a proxy they go by the system route — which `check` then verifies to be a tunnel.

## `check` and `guard`

| Request | To | What it tells | When |
|---|---|---|---|
| `GET https://www.cloudflare.com/cdn-cgi/trace` | Cloudflare | The exit address. It is the measurement. | Always: by `check`, by the guard every `PKS_SLOW` seconds. |
| `GET https://api.ipify.org` | ipify | The exit address. The second opinion. | By `check`, after Cloudflare answered. |
| `GET https://ipinfo.io/<address>/country` | ipinfo.io | The address of the resolver a name server saw. | Without a proxy, and only when that address could be learned. |
| `TXT o-o.myaddr.l.google.com` | Google's public DNS | The address of the resolver the query came from. | Without a proxy: it is how the DNS check learns which resolver name servers see. The name is hosted by Google, and the query goes by the system's resolver — which is why it is part of what the tunnel check covers. |
| `GET https://proxycheck.io/v2/<address>?vpn=1&risk=1` | proxycheck.io | The exit address. | Only with `IP_REPUTATION="1"`. Without a key, 100 requests a day. |
| `CONNECT <host>:443` | Through the proxy, to each host of `ROUTE_HOSTS` | Nothing: a tunnel is opened, left open for three seconds, and closed. | Only with `CLASH_API` and `ROUTE_HOSTS` set, so that the client's API has a connection to show. |
| `GET <CLASH_API>/connections` | The proxy client, where `CLASH_API` points — usually this computer | By which route the client sends each of those hosts. | The same round. |

The exit address is what Cloudflare and ipify return, and what the path of the proxycheck.io request carries. That is what these services are for, and the tool would not work without the first two.

The guard's own requests go through the same functions as `check`'s; it makes no request of its own. What else it does on the network is one connection to the port of the proxy every round (`PKS_FAST`, 2 seconds), to see that it is up: nothing is sent over it.

A `PROXY` that names a host instead of an address is resolved by the system's resolver — by the profile as much as by `check`. An address makes no query.

## `browser`

The check before the start (above). Then Firefox: its traffic goes where the profile sends it — through the proxy, or by the system route. What Firefox itself connects to is in [webrtc.md](webrtc.md).

## `browser install-handler`

Nothing over the network. It runs `osacompile`, `codesign` and `lsregister` of macOS, on the computer.

## Turning each one off

| To skip | Do |
|---|---|
| The address reputation | Leave `IP_REPUTATION` out, or `0`. It is off by default. |
| The route check | Leave `CLASH_API` out. |
| The DNS and IPv6 checks | Use a proxy: with `PROXY` set they do not apply. |
| Cloudflare and ipify | Not possible: they are the measurement. |
