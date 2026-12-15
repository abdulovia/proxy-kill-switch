# The command as it is installed: the dispatcher, with and without a link in
# front of it, and install.sh.

load 'lib/stub'

setup() {
  stub_start
}

teardown() {
  stub_stop
}

@test "help names the commands" {
  run "$ROOT/bin/proxy-kill-switch" help
  [ "$status" -eq 0 ]
  [[ "$output" == *"check [--country XX] [--quiet] [--pin]"* ]]
  [[ "$output" == *"browser [url…]"* ]]
  [[ "$output" == *"browser install-handler | remove-handler"* ]]
  [[ "$output" == *"guard run|status|install|uninstall"* ]]
}

@test "the version" {
  run "$ROOT/bin/proxy-kill-switch" version
  [ "$output" = "proxy-kill-switch 0.1.0" ]
  run "$ROOT/bin/proxy-kill-switch" --version
  [ "$output" = "proxy-kill-switch 0.1.0" ]
}

@test "no command: the usage, and 2" {
  run "$ROOT/bin/proxy-kill-switch"
  [ "$status" -eq 2 ]
  [[ "$output" == "usage: proxy-kill-switch COMMAND"* ]]
}

@test "an unknown command: the usage, and 2" {
  run "$ROOT/bin/proxy-kill-switch" frobnicate
  [ "$status" -eq 2 ]
  [[ "$output" == "usage: proxy-kill-switch COMMAND"* ]]
}

@test "through a link, from a directory with a space in its name" {
  mkdir -p "$BATS_TEST_TMPDIR/with space/bin"
  ln -s "$ROOT/bin/proxy-kill-switch" "$BATS_TEST_TMPDIR/with space/bin/proxy-kill-switch"
  run "$BATS_TEST_TMPDIR/with space/bin/proxy-kill-switch" version
  [ "$status" -eq 0 ]
  [ "$output" = "proxy-kill-switch 0.1.0" ]
  run "$BATS_TEST_TMPDIR/with space/bin/proxy-kill-switch" check
  [ "$status" -eq 2 ]
  [[ "$output" == "pks: there is no config at $PKS_CONFIG"* ]]
}

@test "install.sh puts a link, and takes it back" {
  bindir="$BATS_TEST_TMPDIR/bin"
  run env BINDIR="$bindir" "$ROOT/install.sh"
  [ "$status" -eq 0 ]
  [ "$(readlink "$bindir/proxy-kill-switch")" = "$ROOT/bin/proxy-kill-switch" ]
  [ ! -e "$bindir/pks" ]
  run "$bindir/proxy-kill-switch" version
  [ "$output" = "proxy-kill-switch 0.1.0" ]
  run env BINDIR="$bindir" "$ROOT/install.sh" --short
  [ "$status" -eq 0 ]
  [ "$(readlink "$bindir/pks")" = "$ROOT/bin/proxy-kill-switch" ]
  run "$bindir/pks" version
  [ "$output" = "proxy-kill-switch 0.1.0" ]
  run env BINDIR="$bindir" "$ROOT/install.sh" --remove
  [ "$status" -eq 0 ]
  [ ! -e "$bindir/proxy-kill-switch" ]
  [ ! -e "$bindir/pks" ]
}

@test "install.sh does not replace what is not its own" {
  bindir="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bindir"
  echo keep >"$bindir/proxy-kill-switch"
  run env BINDIR="$bindir" "$ROOT/install.sh" --short
  [ "$status" -eq 1 ]
  [ "$(cat "$bindir/proxy-kill-switch")" = keep ]
  [ ! -e "$bindir/pks" ]
  run env BINDIR="$bindir" "$ROOT/install.sh" --remove
  [ "$(cat "$bindir/proxy-kill-switch")" = keep ]
}

@test "what the guard agent and the handler lead to is the installed command" {
  # shellcheck source=../../lib/pks-common.sh
  . "$ROOT/lib/pks-common.sh"
  home="$BATS_TEST_TMPDIR/home"
  mkdir -p "$home/.local/bin"
  # Before the link: the command of the checkout itself, whichever way this
  # machine has it installed otherwise.
  HOME="$home" run installed_command
  [ "$output" = "$ROOT/bin/proxy-kill-switch" ]
  ln -s "$ROOT/bin/proxy-kill-switch" "$home/.local/bin/proxy-kill-switch"
  HOME="$home" run installed_command
  [ "$output" = "$home/.local/bin/proxy-kill-switch" ]
}
