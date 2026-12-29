# Fallback: switch Node to the version the nearest .nvmrc asks for.
#
# A project's own .envrc is the preferred way to do this. direnv runs first, and
# this does nothing when the Node it picked already matches. It covers the rest:
# repos with no .envrc, and new checkouts where `direnv allow` has not been run.

autoload -U add-zsh-hook
add-zsh-hook chpwd _auto_nvmrc
# Also before each prompt: direnv loads the starting directory only then. Costs
# a few file tests when nothing changed.
add-zsh-hook precmd _auto_nvmrc
typeset -g _NVMRC_TRIED=

_auto_nvmrc() {
  (( $+functions[nvm] )) || return 0

  local dir=$PWD
  while [[ ! -f $dir/.nvmrc ]]; do
    [[ $dir == / ]] && return 0
    dir=${dir:h}
  done

  local wanted=${$(<$dir/.nvmrc)//[[:space:]]/}
  wanted=${wanted#v}
  [[ -n $wanted ]] || return 0
  # Already right, whoever set it. nvm itself is slow, so it is not asked.
  if [[ $(whence -p node) == $NVM_DIR/versions/node/v$wanted(|.*)/bin/node ]]; then
    _NVMRC_TRIED=
    return 0
  fi
  # Tried here already: not installed, or an alias (lts/*) the test cannot read.
  [[ $_NVMRC_TRIED == "$dir:$wanted" ]] && return 0
  _NVMRC_TRIED="$dir:$wanted"

  if nvm use --silent >/dev/null 2>&1; then
    # nvm swaps its entry in PATH where it stands, which can be behind Homebrew.
    path=($NVM_BIN ${path:#$NVM_BIN})
  else
    print -u2 -r -- "Node $wanted ($dir/.nvmrc) is not installed. Run: nvm install"
  fi
  return 0
}
