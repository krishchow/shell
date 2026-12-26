DESCRIPTION="Tailscale (apt)"
PLATFORMS="Linux"
REQUIRED_COMMANDS="apt-get curl"

# Debian does not package Tailscale, so this adds Tailscale's own signed apt
# repository, as https://tailscale.com/download/linux does. After that it is
# upgraded with everything else by apt. On a Mac it comes from the Brewfile.
check() { command -v tailscale &>/dev/null; }

_tailscale_apt() {
    local id codename base tmp rc=0
    id="$(. /etc/os-release && echo "${ID:-}")"
    codename="$(. /etc/os-release && echo "${VERSION_CODENAME:-}")"
    base="https://pkgs.tailscale.com/stable/$id/$codename"
    tmp="$(mktemp -d)"
    if curl -fsSL "$base.noarmor.gpg" -o "$tmp/key" && curl -fsSL "$base.tailscale-keyring.list" -o "$tmp/list"; then
        sudo_for "Tailscale: adds Tailscale's signing key and apt repository, then installs it. The first of four steps." \
            install -m 0644 "$tmp/key" /usr/share/keyrings/tailscale-archive-keyring.gpg \
            && sudo_for "Tailscale: adds its apt repository." \
                install -m 0644 "$tmp/list" /etc/apt/sources.list.d/tailscale.list \
            && sudo_for "Tailscale: refreshes the package lists." apt-get update -q \
            && sudo_for "Tailscale: installs the package." \
                env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=60 install -y -q tailscale \
            || rc=1
    else
        warn "Tailscale has no apt repository for $id $codename"
        rc=1
    fi
    rm -rf "$tmp"
    return "$rc"
}

install() {
    if _tailscale_apt; then
        info "Join your tailnet, and accept ssh from your other machines, with: sudo tailscale up --ssh"
    else
        INSTALL_SKIPPED=1
        warn "Tailscale not installed — re-run make install"
    fi
}
