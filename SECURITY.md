# Security policy

proxy-kill-switch exists for one claim: the protected profile uses the exit address that was verified, and no other. A report that shows otherwise is the most valuable report there is.

## Supported versions

| Version | Supported |
|---|---|
| 0.1.x | yes |
| older | no |

## Reporting a vulnerability

Use GitHub's private vulnerability reporting for this repository (the **Report a vulnerability** button under *Security*). Please do not open a public issue for a vulnerability.

What helps most: the version (`proxy-kill-switch version`), the macOS version, the kind of proxy (not its address or credentials), the exact steps, and what `check` and `guard status` printed. **Never include your real address, your config or your profile.** Addresses are best replaced in a report the way the documentation replaces them: with those of the documentation ranges.

## What is in scope

- Any way for the protected profile to reach the network from an address other than the verified one: a path around the proxy, a fallback when it is down, a change of exit the guard does not notice.
- `browser` starting the profile without a verified exit.
- The guard leaving the profile open on a leak, or stopping without saying so.
- A credential of the proxy reaching a log, a status output, a command line, or the profile.
- A line of the config that is executed instead of read.

## What is out of scope

- The proxy or the tunnel: they are the user's own.
- Traffic between two of the guard's rounds: the guard polls, and [the security model](docs/security.md) says so and names the tools for the hard guarantee.
- What a site can learn from the browser beyond the address.
- Making traffic look like something else, for a provider's anti-fraud systems: [out of scope](docs/security.md).

## Response

A report is acknowledged within seven days, and a fix or an assessment within thirty, as a rule. Reporters are credited in the release notes unless they prefer not to be.
