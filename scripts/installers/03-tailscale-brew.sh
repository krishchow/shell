DESCRIPTION="Tailscale service"
PLATFORMS="Darwin"
REQUIRED_COMMANDS="tailscale"

# The Brewfile installs tailscale but does not start its daemon. The Tailscale
# app, if that is what this Mac uses, runs its own.
check() { [[ -d /Applications/Tailscale.app ]] || pgrep -x tailscaled >/dev/null; }

install() {
    if sudo_for "Tailscale: starts its background service, now and at every boot, so this Mac can join your tailnet." \
            "$(command -v brew)" services start tailscale; then
        info "Join your tailnet, and accept ssh from your other machines, with: sudo tailscale up --ssh"
    else
        INSTALL_SKIPPED=1
        warn "Tailscale service not started — re-run make install"
    fi
}
