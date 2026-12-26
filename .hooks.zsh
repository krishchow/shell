# Command hooks: run scripts before or after a command.
#
# Hooks are executables under $DOTFILES/hooks/<command>/ (see scripts/with-hooks
# for the layout and the rules). This file is only the zsh adapter: for every
# command that has hooks it defines a shell function of the same name that runs
# the command through with-hooks.
#
# The functions are self-contained on purpose (no helper functions, no
# variables, absolute paths baked in). Agent harnesses that snapshot this
# shell's functions carry them over, minus anything whose name starts with an
# underscore and minus all variables, so a hook fires for a command an agent
# runs as well.
#
# Cost per call of a hooked command: one array match. with-hooks is only
# started when a hooked subcommand is among the arguments, or when the command
# has a hook that covers every run.

if [[ -z "${DOTFILES:-}" ]]; then
    DOTFILES="$HOME/projects/shell"
fi

typeset -gaU _HOOKED_COMMANDS

() {
  setopt localoptions extendedglob
  local runner=$DOTFILES/scripts/with-hooks cmddir dir cmd
  [[ -x $runner ]] || return 0
  for cmddir in $DOTFILES/hooks/*(N/); do
    cmd=${cmddir:t}
    [[ $cmd == [[:alnum:]_.+-]## ]] || continue
    # Not on this machine (brew on Linux, say): nothing to wrap.
    (( $+commands[$cmd] )) || continue
    # Leave a function somebody else defined alone (re-sourcing replaces our own).
    (( $+functions[$cmd] && ! ${_HOOKED_COMMANDS[(I)$cmd]} )) && continue

    local -aU subs=()
    local -a scripts
    local every=0
    for dir in $cmddir/(before|after)(|-*)(N/); do
      scripts=($dir/*(N*))
      (( $#scripts )) || continue
      case ${dir:t} in
        before|after) every=1 ;;
        *) subs+=(${${dir:t}#*-}) ;;
      esac
    done

    if [[ $cmd == tailscale ]] && (( every )); then
      # Snapshots without the interactive picker still run the normal hooks.
      eval "function tailscale {
  if [[ -o interactive && -t 0 && -t 2 ]] && (( \$+functions[_tailscale_session] )); then
    _tailscale_session ${(q)runner} \"\$@\"
  else
    ${(q)runner} tailscale \"\$@\"
  fi
}"
    elif (( every )); then
      eval "function $cmd { ${(q)runner} $cmd \"\$@\" }"
    elif (( $#subs )); then
      eval "function $cmd {
  if (( \${argv[(I)(${(j:|:)${(@b)subs}})]} )); then
    ${(q)runner} $cmd \"\$@\"
  else
    command $cmd \"\$@\"
  fi
}"
    else
      continue
    fi
    _HOOKED_COMMANDS+=($cmd)
  done
}
