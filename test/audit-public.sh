#!/usr/bin/env bash
# Looks through the files that would be published for anything personal or
# secret: home paths, public addresses, keys, fingerprints, e-mail addresses.
# And for what does not belong in this repository: a date written the personal
# way, and a script other than the Russian README. Prints where and what kind,
# never the value. Exit code 1 when something is found.
#
# Placeholders are known and skipped: documentation ranges (192.0.2.0/24,
# 198.51.100.0/24, 203.0.113.0/24, 2001:db8::/32), the nil and all-f UUIDs,
# runs of one repeated character, and the well-known resolvers the tool talks
# to on purpose. This script itself is not audited: its patterns match them.
#
# What must not be in the repository and is not said here goes into a file of
# its own, one literal string per line; PKS_AUDIT_DENY_FILE names it. The
# strings are looked for in the files and, in a git checkout, in the whole
# history — and are never printed. With PKS_AUDIT_IDENTITY=1 every author of
# every commit has to be a noreply address of the code host.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
TMPDIR="${TMPDIR:-/tmp}" # not set on every Linux
in_git=0
if git rev-parse --git-dir >/dev/null 2>&1; then
  in_git=1
  list=$(
    git ls-files
    git ls-files --others --exclude-standard
  )
else
  list=$(find . -path ./.git -prune -o -type f -print | sed 's|^\./||')
fi
files=()
while IFS= read -r f; do
  [ -n "$f" ] && [ "$f" != "test/audit-public.sh" ] && files+=("$f")
done <<<"$list"
# Nothing here may wait on a terminal: an empty list is an error, not a grep on stdin.
exec </dev/null
[ "${#files[@]}" -gt 0 ] || {
  echo "no files to audit" >&2
  exit 1
}

PLACEHOLDER='(.)\1{30}' # thirty-one or more identical characters in a row
NIL_UUID='(00000000|ffffffff)-(0000|ffff)-(0000|ffff)-(0000|ffff)-(0000|ffff){3}|00000000-0000-4000-8000-000000000000'
# The well-known resolvers lib/pks-common.sh names, to tell a public one from a private.
KNOWN_SERVICE_IPS='1\.1\.1\.1|1\.0\.0\.1|8\.8\.8\.8|8\.8\.4\.4|9\.9\.9\.9'
KNOWN_SERVICE_V6='2001:0?[dD][bB]8|2001:4860|2606:4700|2620:fe'
# Where the one vendor the DNS check talks to may be named.
VENDOR_FILES='^(lib/pks-common\.sh|docs/network\.md):'
# The one file that is not in English — and the one line of the English README
# that names it in its own language, the way a language switch is written.
RUSSIAN='^(README\.ru\.md):|:English \| \[Русский\]\(README\.ru\.md\)$'

found=0
report() { # LABEL FILE:LINE
  printf '  %-24s %s\n' "$1" "$2"
  found=$((found + 1))
}
lines() { # LABEL, then file:line on stdin
  local label="$1" l
  while IFS= read -r l; do [ -n "$l" ] && report "$label" "$l"; done
}
hits() { # LABEL REGEX [EXCLUDE-REGEX] — the exclusion is applied to file:line:content
  local label="$1" re="$2" ex="${3:-}" loc
  loc=$(grep -nIE "$re" "${files[@]}" 2>/dev/null)
  [ -n "$ex" ] && loc=$(printf '%s\n' "$loc" | grep -vE "$ex")
  lines "$label" <<<"$(printf '%s\n' "$loc" | cut -d: -f1,2 | sort -u)"
}

echo "auditing ${#files[@]} files"

hits "home path" '(/Users/|/home/)[A-Za-z0-9._-]+' '/home/dev'

# Public IPv4: everything outside private, loopback, link-local, multicast,
# documentation-only ranges and the well-known resolvers.
ips=$(grep -nIEo '\b([0-9]{1,3}\.){3}[0-9]{1,3}\b' "${files[@]}" 2>/dev/null |
  grep -vE ':(10|127|169\.254|172\.(1[6-9]|2[0-9]|3[01])|192\.168|192\.0\.2|198\.51\.100|203\.0\.113|22[4-9]|23[0-9]|255)\.[0-9.]*$' |
  grep -vE ":($KNOWN_SERVICE_IPS|0\.0\.0\.0)$" | cut -d: -f1,2 | sort -u)
lines "public IPv4" <<<"$ips"

# 2000::/3: the first group is four hex digits starting with 2 or 3
v6=$(grep -nIEo '\b[23][0-9a-f]{3}(:[0-9a-f]{0,4}){1,7}\b' "${files[@]}" 2>/dev/null |
  grep -vE ":($KNOWN_SERVICE_V6)[0-9a-f:]*$" | cut -d: -f1,2 | sort -u)
lines "global IPv6" <<<"$v6"

hits "UUID" '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}' "$NIL_UUID"
hits "base64url key (43)" '\b[A-Za-z0-9_-]{43}\b' "sha512-|\"integrity\"|$PLACEHOLDER"
hits "host key fingerprint" 'SHA256:[A-Za-z0-9+/]{43}' "$PLACEHOLDER"
hits "e-mail address" '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' 'example\.(com|org|net)|users\.noreply\.github\.com'
hits "private key block" 'BEGIN [A-Z ]*PRIVATE KEY'

# What does not belong here: dates are written the one way, 2026-01-31; the code
# is in English; the name of a service the tool talks to is where it talks to it.
hits "a service's name outside its place" '\bgoogle\b' "$VENDOR_FILES"
hits "a date not written 2026-01-31" '\b[0-9]{1,2}\.[0-9]{1,2}\.20[0-9]{2}\b'
# Cyrillic is two bytes, D0 or D1 followed by 80 to BF.
LC_ALL=C hits "a script not Latin" $'[\xd0\xd1][\x80-\xbf]' "$RUSSIAN"

if [ -n "${PKS_AUDIT_IDENTITY:-}" ] && [ "$in_git" -eq 1 ] && git rev-parse --verify HEAD >/dev/null 2>&1; then
  while IFS= read -r who; do
    case "$who" in
      *' <'*'>'*) ;;
      *) continue ;;
    esac
    email="${who#* <}"
    email="${email%>}"
    case "$email" in
      *@users.noreply.github.com) ;;
      *) report "a commit by a real address" "in the history: git log --format='%an <%ae>'" ;;
    esac
  done <<<"$(git log --all --format='%an <%ae>%n%cn <%ce>' | sort -u)"
fi

if [ -n "${PKS_AUDIT_DENY_FILE:-}" ]; then
  if [ ! -f "$PKS_AUDIT_DENY_FILE" ]; then
    echo "PKS_AUDIT_DENY_FILE: there is no such file" >&2
    exit 2
  fi
  tmp="$(mktemp "${TMPDIR%/}/pks-audit.XXXXXX")"
  tmp2="$(mktemp "${TMPDIR%/}/pks-audit.XXXXXX")"
  grep -vE '^[[:space:]]*(#|$)' "$PKS_AUDIT_DENY_FILE" >"$tmp" || true
  if [ -s "$tmp" ]; then
    grep -nIF -f "$tmp" "${files[@]}" 2>/dev/null | cut -d: -f1,2 | sort -u >"$tmp2"
    lines "a private string" <"$tmp2"
    if [ "$in_git" -eq 1 ]; then
      n="$(git log -p --all 2>/dev/null | grep -cF -f "$tmp" || true)"
      n="${n:-0}"
      if [ "$n" -gt 0 ]; then report "a private string, history" "$n line(s)"; fi
    fi
  fi
  rm -f "$tmp" "$tmp2"
fi

if [ "$found" -eq 0 ]; then echo "CLEAN: nothing personal or secret found"; else echo "FOUND: $found location(s) to review"; fi
exit $((found > 0 ? 1 : 0))
