DESCRIPTION="pyenv global Python version"
REQUIRED_COMMANDS="pyenv"

check() {
    [[ -f "$DOTFILES/.python-version" ]] || return 0
    command -v pyenv &>/dev/null || return 1
    [[ "$(pyenv global)" == "$(cat "$DOTFILES/.python-version")" ]]
}

install() {
    local version
    version="$(cat "$DOTFILES/.python-version")"
    # On Linux this compiles Python, which needs a compiler and headers.
    pyenv install --skip-existing "$version" && pyenv global "$version" \
        || warn "Python $version not installed with pyenv — skipping"
}
