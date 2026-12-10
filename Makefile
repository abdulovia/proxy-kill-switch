# What the commands are, and what checks them.
PREFIX ?= $(HOME)/.local
BINDIR ?= $(PREFIX)/bin

.PHONY: help check lint test audit install install-short uninstall
help:
	@echo "make check           lint and test"
	@echo "make lint           shellcheck at its strictest, shfmt, the executable bits, the public audit"
	@echo "make test           the bats tests"
	@echo "make audit          nothing personal or secret in what would be published"
	@echo "make install        a link to the command in $(BINDIR)"
	@echo "make install-short  the same, and pks"
	@echo "make uninstall      the links that lead to this checkout"

check: lint test

lint:
	test/lint.sh

test:
	bats test

audit:
	test/audit-public.sh

install:
	BINDIR="$(BINDIR)" ./install.sh

install-short:
	BINDIR="$(BINDIR)" ./install.sh --short

uninstall:
	BINDIR="$(BINDIR)" ./install.sh --remove
