DESCRIPTION="tfenv Terraform versions"
REQUIRED_COMMANDS="tfenv"

# Pins live at the repo root and are written by `make deepfreeze`:
# .tfenv-versions lists every version to install, .terraform-version is the
# global default. tfenv itself comes from the Brewfile.
_tfenv_wanted() {
    cat "$DOTFILES/.tfenv-versions" "$DOTFILES/.terraform-version" 2>/dev/null | grep -E '^[0-9]' | sort -u
}

# The default outside any project: resolved from / so that a .terraform-version
# in the current directory (this repo has one) does not shadow it.
_tfenv_global() {
    (cd / && unset TFENV_TERRAFORM_VERSION && tfenv version-name 2>/dev/null) || true
}

check() {
    local wanted installed version
    wanted="$(_tfenv_wanted)"
    [[ -n "$wanted" ]] || return 0
    installed="$(tfenv list 2>/dev/null || true)"
    for version in $wanted; do
        grep -qE "^[* ]+${version//./\\.}( |$)" <<<"$installed" || return 1
    done
    [[ ! -f "$DOTFILES/.terraform-version" ]] \
        || [[ -n "$(_tfenv_global)" ]]   # one chosen on this machine is not ours to change
}

install() {
    local version
    for version in $(_tfenv_wanted); do
        tfenv install "$version"   # no-op when already installed
    done
    if [[ -f "$DOTFILES/.terraform-version" && -z "$(_tfenv_global)" ]]; then
        tfenv use "$(cat "$DOTFILES/.terraform-version")"
    fi
}
