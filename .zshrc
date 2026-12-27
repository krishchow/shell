# Auto-detect the directory this file lives in (works wherever the repo is cloned).
# $0 = path to this sourced file, :A = resolve to absolute, :h = dirname
DOTFILES="${0:A:h}"

source "$DOTFILES/.env"
source "$DOTFILES/.path"
source "$DOTFILES/.aliases"
source "$DOTFILES/.history.zsh"
source "$DOTFILES/.git-exclude.zsh"
source "$DOTFILES/.agent-sync.zsh"
source "$DOTFILES/.secrets.zsh"
source "$DOTFILES/.scripts.zsh"
source "$DOTFILES/.tailscale.zsh"
source "$DOTFILES/.tailscale-session.zsh"
source "$DOTFILES/.rc-drift.zsh"
source "$DOTFILES/.hooks.zsh"

# direnv goes last so its prompt hook runs after everything above.
if command -v direnv >/dev/null; then eval "$(direnv hook zsh)"; fi
