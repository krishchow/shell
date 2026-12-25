DESCRIPTION="tailscale restart rule (sudoers)"
PLATFORMS="Darwin"
REQUIRED_COMMANDS="tailscale"

# `brew upgrade` can't restart the root tailscaled daemon, so scripts/tailscale-sync
# does it (see hooks/brew/after, hooks/tailscale/before, .tailscale.zsh). This
# installs the sudoers rule that lets it do that without a password. It is the
# one installer that asks for sudo: the rule lives in /etc/sudoers.d.
check() {
    [[ -e "$TAILSCALE_SUDOERS" ]]
}

# Non-fatal: without the rule the restart still happens, it just asks for the
# password each time. On success, bring the daemon in step right away.
install() {
    if install_tailscale_restart; then
        "$DOTFILES/scripts/tailscale-sync" || true
    else
        warn "tailscale restart rule not installed — re-run make install, or make tailscale-restart-install"
    fi
}
