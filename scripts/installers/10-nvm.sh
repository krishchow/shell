DESCRIPTION="nvm (Node Version Manager)"

check() {
    [[ -s "$HOME/.nvm/nvm.sh" ]] || return 1
    [[ -f "$DOTFILES/.nvmrc" ]] || return 0
    local wanted dir
    wanted="$(tr -d '[:space:]' < "$DOTFILES/.nvmrc")"
    # Not a version number (lts/*, say): finding out takes nvm itself, so skip it.
    [[ "$wanted" =~ ^v?[0-9] ]] || return 0
    for dir in "$HOME/.nvm/versions/node/v${wanted#v}" "$HOME/.nvm/versions/node/v${wanted#v}".*; do
        [[ -d "$dir" ]] && return 0
    done
    return 1
}

install() {
    if [[ ! -s "$HOME/.nvm/nvm.sh" ]]; then
        curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash
    fi
    if [[ -f "$DOTFILES/.nvmrc" ]]; then
        # nvm is not written for `set -eu`, so it runs in a subshell without it.
        # --no-use: loading nvm next to an .nvmrc otherwise tries to switch to
        # that version, and fails because it is what we are about to install.
        (
            set +eu
            \. "$HOME/.nvm/nvm.sh" --no-use
            # Makes it the default only when there is no default yet.
            nvm install "$(cat "$DOTFILES/.nvmrc")" || exit 1
            if [[ "$(nvm version default)" != "$(nvm version "$(cat "$DOTFILES/.nvmrc")")" ]]; then
                info "Kept your default Node, $(nvm version default). To switch: nvm alias default $(cat "$DOTFILES/.nvmrc")"
            fi
        ) || { INSTALL_SKIPPED=1; warn "Node $(cat "$DOTFILES/.nvmrc") not installed — re-run make install"; }
    fi
}
