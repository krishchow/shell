DESCRIPTION="Brewfile packages"
PLATFORMS="Darwin"

# Apps that are already here but did not come from Homebrew (installed by hand,
# or by IT). brew refuses to install over them, and they are not ours to
# replace, so brew bundle is told to skip them.
_brew_skip_foreign_apps() {
    local token app apps=""
    if command -v jq >/dev/null; then
        while IFS=$'\t' read -r token app; do
            [[ -e "/Applications/$app" || -e "$HOME/Applications/$app" ]] && apps="$apps $token"
        done < <(sed -n 's/^cask "\([^"]*\)".*/\1/p' "$DOTFILES/Brewfile" \
            | xargs brew info --cask --json=v2 2>/dev/null \
            | jq -r '.casks[] | select(.installed == null) | .token as $t
                | .artifacts[] | select(type == "object" and has("app")) | .app[]
                | (if type == "object" then .target else . end) // empty
                | [$t, (split("/") | last)] | @tsv')
    fi
    [[ -z "$apps" ]] || export HOMEBREW_BUNDLE_CASK_SKIP="${HOMEBREW_BUNDLE_CASK_SKIP:-}$apps"
    # The Tailscale app and Homebrew's tailscaled would both run a VPN here.
    if [[ -d /Applications/Tailscale.app ]]; then
        apps="$apps tailscale"
        export HOMEBREW_BUNDLE_BREW_SKIP="${HOMEBREW_BUNDLE_BREW_SKIP:-} tailscale"
    fi
    [[ -z "$apps" ]] || info "Already here, not from Homebrew, left alone:$apps"
}

# --no-upgrade on both: an outdated package is not a missing one. Without it on
# the check, anything with an update available made every `make` re-run the bundle.
_brewfile_satisfied() { brew bundle check --no-upgrade --file="$DOTFILES/Brewfile" &>/dev/null; }

check() {
    brew_on_path || return 1
    _brewfile_satisfied && return 0
    _brew_skip_foreign_apps
    _brewfile_satisfied
}

install() {
    brew_on_path || { INSTALL_SKIPPED=1; warn "Brewfile not installed: Homebrew is missing"; return 0; }
    brew bundle install --file="$DOTFILES/Brewfile" --no-upgrade
}
