# Keep tailscaled in step with the tailscale CLI after a Homebrew upgrade.
#
# The work is in scripts/tailscale-sync, which the command hooks call right
# after any `brew` command and right before any `tailscale` command (see
# hooks/brew/after and hooks/tailscale/before). This file covers what those
# cannot see: an upgrade that happened somewhere else while this shell was
# open. A precmd hook compares the keg symlink with the stamp tailscale-sync
# keeps (one realpath, no forks, so it costs nothing per prompt) and runs
# tailscale-sync once when they differ.
#
# From a prompt it only restarts the daemon when nothing is connected over the
# tailnet and no password is needed; otherwise it says so in one line.
#
# Interactive macOS shells only.

[[ -o interactive && $OSTYPE == darwin* ]] || return 0

if [[ -z "${DOTFILES:-}" ]]; then
    DOTFILES="$HOME/projects/shell"
fi

typeset -g _TS_KEG_LINK=""
() {
  local p
  for p in /opt/homebrew/opt/tailscale /usr/local/opt/tailscale; do
    [[ -e $p ]] && { _TS_KEG_LINK=$p; return }
  done
}
[[ -n $_TS_KEG_LINK ]] || return 0

typeset -g _TS_STAMP="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/tailscale-daemon-keg"
typeset -g _TS_SEEN=""

_tailscale_precmd() {
  local keg=${_TS_KEG_LINK:A}
  [[ $keg == $_TS_SEEN ]] && return 0
  _TS_SEEN=$keg   # once per shell per keg, whatever the outcome
  [[ -r $_TS_STAMP && $(<$_TS_STAMP) == $keg ]] && return 0
  "$DOTFILES/scripts/tailscale-sync" --if-idle --no-prompt
  return 0
}

# Restart tailscaled now, whatever is connected.
tailscale-restart() {
  "$DOTFILES/scripts/tailscale-sync" --force
}

autoload -U add-zsh-hook
add-zsh-hook precmd _tailscale_precmd
