DESCRIPTION="Dock layout"
PLATFORMS="Darwin"

# dock/layout is written by `make dock-freeze` (and `make deepfreeze`) from the
# Dock of the machine it runs on. Apps the layout lists that are not installed on
# this Mac are left out, so it runs after the Brewfile has had its chance to
# install them. Applying it replaces the whole Dock, so it asks first. A "no" is
# remembered until dock/layout changes.
DOCK_LAYOUT="$DOTFILES/dock/layout"
DOCK_DECLINED_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/dock-declined"

check() {
    [[ -f "$DOCK_LAYOUT" ]] || return 0
    "$DOTFILES/scripts/dock-layout" matches "$DOCK_LAYOUT" && return 0
    [[ "$(cat "$DOCK_DECLINED_FILE" 2>/dev/null)" == "$(cksum < "$DOCK_LAYOUT")" ]]
}

install() {
    local answer=""
    if ! { : </dev/tty; } 2>/dev/null; then
        INSTALL_SKIPPED=1
        info "Dock left as it is: no terminal to ask on"
        return 0
    fi
    printf '\n🗂  Replace this Mac'\''s Dock with the saved layout?\n     The current one is backed up under ~/.cache/dotfiles.\n   y to replace, or Enter to keep yours: ' >/dev/tty
    read -r answer </dev/tty || true
    case "$answer" in
        y|Y|yes|Yes|YES) "$DOTFILES/scripts/dock-layout" apply "$DOCK_LAYOUT" ;;
        *)
            INSTALL_SKIPPED=1
            mkdir -p "$(dirname "$DOCK_DECLINED_FILE")" && cksum < "$DOCK_LAYOUT" > "$DOCK_DECLINED_FILE"
            info "Kept your Dock. To use the saved one later: scripts/dock-layout apply dock/layout"
            ;;
    esac
}
