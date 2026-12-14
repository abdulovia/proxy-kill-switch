<!-- The claim of this project is that the protected profile uses the exit address that was verified, and no other. If this change could touch that, say how you know it does not. -->

## What this changes

<!-- The part (check, browser, guard, lib, tests, docs) and what is different after it. -->

## Why

<!-- The problem, or the issue this closes: Closes #… -->

## How you know it works

<!-- The tests you ran, and what they printed. For the gate before the profile starts, the guard, or the lines the profile is given: the test that would have failed without this change. -->

## Checklist

- [ ] `make check` passes
- [ ] no address, config, profile, token or personal path in the change (`test/audit-public.sh`)
- [ ] the docs say what changed, where a reader would look for it
