# Say so, once, when a home rc file gains something this repo does not have.
#
# ~/.zshrc is meant to hold the line that sources this repo and nothing else
# that matters. Installers and quick fixes add lines there anyway, and such a
# line works on this machine and is missing on the next one. The check itself
# is scripts/deepfreeze-shell.sh --check (`make rc-check`); this file decides
# when to run it.
#
# At the first prompt of a shell it compares the modification times of the home
# rc files and .rcignore with the ones it saw last (a few stats, no forks). Only
# when one has changed does it run the check, and print one line if the check
# finds anything. It says nothing again until a file changes again.
#
# Interactive shells only.

[[ -o interactive ]] || return 0

if [[ -z "${DOTFILES:-}" ]]; then
    DOTFILES="$HOME/projects/shell"
fi

_rc_drift_precmd() {
  emulate -L zsh
  add-zsh-hook -d precmd _rc_drift_precmd
  [[ -x $DOTFILES/scripts/deepfreeze-shell.sh ]] || return 0
  zmodload -F zsh/stat b:zstat 2>/dev/null || return 0

  local stamp=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/rc-drift
  local f seen="" note
  local -a mtime
  for f in ~/.zshrc ~/.zprofile ~/.zshenv ~/.bash_profile ~/.bashrc $DOTFILES/.rcignore; do
    mtime=(0)
    [[ -e $f ]] && zstat -A mtime +mtime -- $f 2>/dev/null
    seen+="${f:t}=${mtime[1]} "
  done
  [[ -r $stamp && $(<$stamp) == $seen ]] && return 0

  mkdir -p ${stamp:h} 2>/dev/null && print -r -- $seen >| $stamp
  note=$(DOTFILES=$DOTFILES $DOTFILES/scripts/deepfreeze-shell.sh --check --summary 2>/dev/null) \
    || { [[ -n $note ]] && print -ru2 -- "dotfiles: $note" }
  return 0
}

autoload -U add-zsh-hook
add-zsh-hook precmd _rc_drift_precmd
