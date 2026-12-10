#!/usr/bin/env bash
# What runs on every push: shellcheck at its strictest, shfmt, what bash 3.2
# cannot do, the executable bits, and the public audit. Needs shellcheck, shfmt
# and, for nothing here but the tests, bats.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
rc=0

scripts=(bin/proxy-kill-switch libexec/pks-check libexec/pks-guard libexec/pks-browser install.sh test/audit-public.sh test/lib/stub.bash)
tests=(test/*.bats)

for tool in shellcheck shfmt; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "LINT: $tool is not installed (brew install shellcheck shfmt)" >&2
    exit 1
  fi
done

# shellcheck follows the source into the library: the lib is not linted on its
# own, a variable it defines is used by one of the commands.
echo "== shellcheck"
shellcheck -x -S style "${scripts[@]}" || rc=1

echo "== shfmt"
shfmt -d "${scripts[@]}" "${tests[@]}" || rc=1

# The tests run under the bash macOS ships with, where a developer's shell may
# have a newer one: what only the newer bash can do is looked for.
echo "== bash 3.2"
if grep -nE '\[[[:space:]]*-[0-9]+\]' "${scripts[@]}" "${tests[@]}"; then
  echo "  bash 3.2 has no negative array subscripts: \${a[\${#a[@]}-1]} is the last element"
  rc=1
fi

echo "== the executable bits"
for f in bin/* libexec/* install.sh test/*.sh; do
  [ -x "$f" ] || {
    echo "  not executable: $f"
    rc=1
  }
done

echo "== the public audit"
test/audit-public.sh || rc=1

echo "LINT: $([ "$rc" -eq 0 ] && echo passed || echo failed)"
exit "$rc"
