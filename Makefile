DOTFILES_DIR := $(dir $(realpath $(lastword $(MAKEFILE_LIST))))

DOTFILES  ?= $(HOME)/projects/shell
DRY_RUN   ?= 0

export DOTFILES
export DRY_RUN

.PHONY: install link brew apt terminfo unlink freeze deepfreeze dock-freeze sync-install sync-uninstall launchd-install launchd-uninstall tailscale-restart-install tailscale-restart-uninstall lid-awake-install lid-awake-uninstall sleep-default login rc-check dry-run help

install:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh install
	@echo "✓ Done. Restart your shell or run: source ~/.zshrc"

link:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh link

brew:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh brew

apt:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh apt

terminfo:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh terminfo

unlink:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh unlink

freeze:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh freeze

deepfreeze:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh deepfreeze

dock-freeze:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh dock-freeze

sync-install:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh sync-install

sync-uninstall:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh sync-uninstall

launchd-install:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh launchd-install

launchd-uninstall:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh launchd-uninstall

tailscale-restart-install:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh tailscale-restart-install

tailscale-restart-uninstall:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh tailscale-restart-uninstall

lid-awake-install:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh lid-awake-install

lid-awake-uninstall:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh lid-awake-uninstall

login:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh login

sleep-default:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh sleep-default

rc-check:
	@DOTFILES="$(DOTFILES)" DRY_RUN="$(DRY_RUN)" $(DOTFILES_DIR)scripts/bootstrap.sh rc-check

dry-run:
	@$(MAKE) install DRY_RUN=1

# Looks at what a new shell ends up with. Changes nothing, so DRY_RUN does not apply.
.PHONY: check
check:
	@command -v zsh >/dev/null || { echo "✗ zsh is not installed. Run make install first." >&2; exit 1; }
	@DOTFILES="$(DOTFILES)" $(DOTFILES_DIR)scripts/check-shell

# The checks a pull request needs, run on this machine instead of on hosted
# runners. REPORT=1 also records the result on GitHub as a commit status.
.PHONY: lint verify
lint:
	@$(DOTFILES_DIR)scripts/verify --quick $(if $(filter 1,$(REPORT)),--report)

verify:
	@$(DOTFILES_DIR)scripts/verify $(if $(filter 1,$(REPORT)),--report)

help:
	@echo "make install       Full setup: link + all installers"
	@echo "make link          Bootstrap ~/.zshrc source line"
	@echo "make brew          Install Homebrew + Brewfile packages (macOS)"
	@echo "make apt           Install Aptfile packages + Tailscale (Debian/Ubuntu)"
	@echo "make terminfo      Install Ghostty terminal definition (macOS/Linux)"
	@echo "make unlink        Remove source line from ~/.zshrc"
	@echo "make freeze        Snapshot installed brew packages into Brewfile"
	@echo "make deepfreeze    freeze + runtime versions + git config + shell-rc + launchd agents + Dock"
	@echo "make dock-freeze   Snapshot this Mac's Dock into dock/layout (make install applies it)"
	@echo "make sync-install  Install repo-sync launchd agent (macOS)"
	@echo "make sync-uninstall Uninstall repo-sync launchd agent"
	@echo "make launchd-install   Install custom launchd agents captured under launchd/"
	@echo "make launchd-uninstall Uninstall custom launchd agents captured under launchd/"
	@echo "make tailscale-restart-install   Allow restarting a stale tailscaled without a password (sudo)"
	@echo "make tailscale-restart-uninstall Remove that sudoers rule"
	@echo "make lid-awake-install   Let lid-awake turn sleep off/on without a password (sudo)"
	@echo "make lid-awake-uninstall Remove that sudoers rule"
	@echo "make login         Log in to GitHub and Cloudflare, if not logged in yet"
	@echo "make sleep-default Choose again whether this Mac sleeps normally or stays awake"
	@echo "make rc-check      List what ~/.zshrc and the other home rc files have that this repo lacks"
	@echo "make dry-run       Preview what install would do"
	@echo "make check         Check that a new shell is set up: hooks, PATH, commands"
	@echo "make lint          Syntax checks, shellcheck and a dry run (REPORT=1 records it on GitHub)"
	@echo "make verify        lint, then the real install on a blank Debian in local Docker (REPORT=1 too)"
	@echo ""
	@echo "Targets support DRY_RUN=1:  make link DRY_RUN=1"
	@echo "TRACE=1 prints every command the bootstrap script runs, for debugging it."
