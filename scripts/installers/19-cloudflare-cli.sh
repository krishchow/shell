DESCRIPTION="Cloudflare CLI (cf)"

# Cloudflare's own CLI, from npm. Its package also installs the command as
# `cloudflare`, which is the name used here because Cloud Foundry has a `cf` too.

# What the login may do: see accounts and zones, and edit DNS records. Without a
# list, cf asks for every permission it knows, several hundred of them.
CLOUDFLARE_SCOPES="account:read user:read zone:read dns_records:read dns_records:edit"

# The bin directory of the Node version nvm uses by default. 10-nvm.sh may have
# installed it moments ago, in which case it is not on this script's PATH.
_cloudflare_node_bin() {
    [[ -s "$HOME/.nvm/nvm.sh" ]] || return 1
    local node
    node="$(set +eu; \. "$HOME/.nvm/nvm.sh" --no-use; nvm which default 2>/dev/null)" || return 1
    [[ -x "$node" ]] || return 1
    dirname "$node"
}

# Run a command with that Node first on PATH, or as is when there is none.
_with_node() {
    local bin
    if bin="$(_cloudflare_node_bin)"; then
        PATH="$bin:$PATH" "$@"
    else
        "$@"
    fi
}

# `command -v` through a shell, so that it sees the PATH _with_node sets.
_cloudflare_has() { _with_node bash -c 'command -v "$1" >/dev/null' _ "$1"; }

# Lists the saved logins without going online, so being offline does not look
# like being logged out.
_cloudflare_logged_in() {
    _with_node cloudflare auth list 2>/dev/null </dev/null | grep '"default"' >/dev/null
}

check() {
    _cloudflare_has cloudflare || return 1
    login_declined cloudflare || _cloudflare_logged_in
}

# Shows a link and a code to approve, on this device or any other.
_cloudflare_login() {
    local browser=--browser
    # Over ssh, or on Linux without a desktop, there is no browser to open here.
    if [[ -n "${SSH_CONNECTION:-}" ]] \
        || [[ "$(uname -s)" == Linux && -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
        browser=--no-browser
    fi
    # shellcheck disable=SC2086  # one argument per scope
    _with_node cloudflare auth login "$browser" --scopes $CLOUDFLARE_SCOPES || return 1
    _cloudflare_logged_in   # cf exits 0 when the login was not completed, too
}

install() {
    if ! _cloudflare_has cloudflare; then
        if ! _cloudflare_has npm; then
            INSTALL_SKIPPED=1
            warn "Cloudflare CLI not installed: it needs npm — re-run make install once Node is there"
            return 0
        fi
        if ! _with_node npm install --global --no-audit --no-fund cf \
            || ! _with_node cloudflare --version >/dev/null 2>&1; then
            INSTALL_SKIPPED=1
            warn "Cloudflare CLI not installed — re-run make install"
            return 0
        fi
    fi
    if login_declined cloudflare || _cloudflare_logged_in; then return 0; fi
    offer_login cloudflare Cloudflare \
        "Lets the cf command see your accounts and domains, and edit DNS records." \
        _cloudflare_login || true
}
