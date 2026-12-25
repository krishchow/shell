DESCRIPTION="Dock layout"
PLATFORMS="Darwin"

# dock/layout is written by `make dock-freeze` (and `make deepfreeze`) from the
# Dock of the machine it runs on; this makes the Dock here match it. Apps the
# layout lists that are not installed on this Mac are left out, so it runs
# after the Brewfile has had its chance to install them.
DOCK_LAYOUT="$DOTFILES/dock/layout"

check() {
    [[ -f "$DOCK_LAYOUT" ]] || return 0
    "$DOTFILES/scripts/dock-layout" matches "$DOCK_LAYOUT"
}

install() {
    "$DOTFILES/scripts/dock-layout" apply "$DOCK_LAYOUT"
}
