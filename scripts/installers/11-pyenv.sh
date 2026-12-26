DESCRIPTION="pyenv global Python version"
# Nothing pinned, nothing needed.
if [[ -f "$DOTFILES/.python-version" ]]; then REQUIRED_COMMANDS="pyenv"; fi

check() {
    [[ -f "$DOTFILES/.python-version" ]] || return 0
    command -v pyenv &>/dev/null || return 1
    # Any default will do: one chosen on this machine is not ours to change.
    [[ "$(pyenv global)" != system ]]
}

install() {
    local version
    version="$(cat "$DOTFILES/.python-version")"
    # On Linux this compiles Python, which needs a compiler and headers.
    pyenv install --skip-existing "$version" && pyenv global "$version" \
        || { INSTALL_SKIPPED=1; warn "Python $version not installed with pyenv — skipping"; }
}
