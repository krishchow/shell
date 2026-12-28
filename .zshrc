# Auto-detect the directory this file lives in (works wherever the repo is cloned).
# $0 = path to this sourced file, :A = resolve to absolute, :h = dirname
DOTFILES="${0:A:h}"

source "$DOTFILES/.env"
source "$DOTFILES/.path"
source "$DOTFILES/.aliases"
source "$DOTFILES/.history.zsh"
source "$DOTFILES/.nvmrc.zsh"
source "$DOTFILES/.git-exclude.zsh"
source "$DOTFILES/.agent-sync.zsh"
source "$DOTFILES/.secrets.zsh"
source "$DOTFILES/.scripts.zsh"
source "$DOTFILES/.tailscale.zsh"
source "$DOTFILES/.tailscale-session.zsh"
source "$DOTFILES/.rc-drift.zsh"
source "$DOTFILES/.hooks.zsh"

# direnv loads a project's .envrc on cd and at each prompt. Where this line
# sits does not set the order: direnv puts its hook at the front of the precmd
# and chpwd lists, so it runs before the hooks above.
if command -v direnv >/dev/null; then eval "$(direnv hook zsh)"; fi
