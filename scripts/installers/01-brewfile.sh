DESCRIPTION="Brewfile packages"
PLATFORMS="Darwin"
# --no-upgrade on both: an outdated package is not a missing one. Without it on
# the check, anything with an update available made every `make` re-run the bundle.
check() { brew bundle check --no-upgrade --file="$DOTFILES/Brewfile" &>/dev/null; }
install() { brew bundle install --file="$DOTFILES/Brewfile" --no-upgrade; }
