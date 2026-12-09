#!/bin/bash
# Puts a link to the command into BINDIR (by default ~/.local/bin), and takes
# it back. Nothing is copied: the checkout stays where it is.
#
#   ./install.sh            the link proxy-kill-switch
#   ./install.sh --short    the same, and pks
#   ./install.sh --remove   the links that lead to this checkout
#
# BINDIR=/some/bin ./install.sh puts them elsewhere.
set -u
ROOT="$(cd "$(dirname "$0")" && pwd)"
BINDIR="${BINDIR:-$HOME/.local/bin}"
NAME=proxy-kill-switch
LINKS=("$NAME")
MODE=install

usage() {
  echo "usage: ./install.sh [--short | --remove]"
  echo "BINDIR=$BINDIR"
}

case "${1:-}" in
  "") ;;
  --short) LINKS+=("pks") ;;
  --remove)
    MODE=remove
    LINKS+=("pks")
    ;;
  -h | --help)
    usage; exit 0
    ;;
  *)
    usage >&2; exit 2
    ;;
esac

links_to_here() { # $1 — a path; status 0 when it is a link to this checkout's command
  [ -L "$1" ] && [ "$(readlink "$1")" = "$ROOT/bin/$NAME" ]
}

for link in "${LINKS[@]}"; do
  target="$BINDIR/$link"
  if [ "$MODE" = remove ]; then
    if links_to_here "$target"; then
      rm -f "$target" || exit 1
      echo "removed: $target"
    else
      echo "not a link to this checkout, left alone: $target"
    fi
    continue
  fi
  # Something else of that name is not replaced.
  if [ -e "$target" ] && ! links_to_here "$target"; then
    printf 'install: %s exists and is not a link to this checkout — not touching it\n' "$target" >&2
    exit 1
  fi
  mkdir -p "$BINDIR" || exit 1
  ln -sfn "$ROOT/bin/$NAME" "$target" || exit 1
  echo "installed: $target"
done

if [ "$MODE" = install ]; then
  case ":$PATH:" in
    *":$BINDIR:"*) ;;
    *) echo "note: $BINDIR is not on the PATH" ;;
  esac
fi
