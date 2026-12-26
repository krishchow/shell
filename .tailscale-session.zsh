# Keep the choice local to zsh. The daemon's active profile is machine-wide.
# The caller supplies the hook runner so CLI invocations still get tailscale-sync.
_tailscale_session() {
  emulate -L zsh
  local runner=$1
  shift
  local profiles current choice row REPLY
  local -a rows ids labels
  case $1 in
    switch)
      if (( $# > 1 )); then
        "$runner" tailscale "$@" || return $?
        [[ $2 == -* ]] && return 0
        # Remember the resolved ID even when the user supplied a nickname.
        typeset -g _TS_PROFILE=$(command tailscale switch --list --json | jq -r '.[] | select(.selected) | .id')
        return 0
      fi ;;
    login|logout)
      "$runner" tailscale "$@" || return $?
      unset _TS_PROFILE
      return 0 ;;
    -*|help|version|completion|update)
      "$runner" tailscale "$@"
      return $? ;;
  esac

  if [[ $2 == --help || $2 == -h ]]; then
    "$runner" tailscale "$@"
    return $?
  fi

  # On Linux, listing profiles takes root or operator rights. Without them there
  # is nothing to pick from: run the command as is.
  if [[ $OSTYPE != darwin* ]] && ! command tailscale switch --list --json &>/dev/null; then
    "$runner" tailscale "$@"
    return $?
  fi

  profiles=$("$runner" tailscale switch --list --json) || return $?
  local entries
  entries=$(jq -r '.[] | [.id, .selected, ([.tailnet, .account, .nickname]
    | map(select(. != null and . != "")) | join("  "))] | @tsv' <<< "$profiles") || return 1
  rows=("${(@f)entries}")
  local id active label
  local index=1
  for row in "${rows[@]}"; do
    [[ -n $row ]] || continue
    IFS=$'\t' read -r id active label <<< "$row"
    ids+=("$id")
    labels+=("$label")
    if [[ $active == true ]]; then
      current=$id
      labels[-1]+='  • active'
      index=$#ids
    elif [[ $id == ${_TS_PROFILE:-} ]]; then
      labels[-1]+='  • this shell'
    fi
  done

  if [[ $1 == switch || -z $current || $current != ${_TS_PROFILE:-} ]]; then
    labels+=('+ Log in to another tailnet')
    _tailscale_menu "$index" "${labels[@]}" >&2 || return $?
    choice=${ids[REPLY]}
    if [[ -z $choice ]]; then
      "$runner" tailscale login >&2 || return $?
      choice=$(command tailscale switch --list --json | jq -er '.[] | select(.selected) | .id') || return 1
    elif [[ $choice != $current ]]; then
      "$runner" tailscale switch "$choice" >&2 || return $?
    fi
    typeset -g _TS_PROFILE=$choice
  fi
  [[ $1 == switch ]] || "$runner" tailscale "$@"
}

_tailscale_menu() {
  emulate -L zsh
  local -i pos=$1 i
  shift
  local key
  print -r -- 'Tailnet  ·  switches this Mac  ·  ↑/↓ move  ↵ select  q cancel'
  while true; do
    for (( i=1; i <= $#; i++ )); do
      print -n -- '\e[2K'
      (( i == pos )) && print -n -- '\e[36m❯ ' || print -n -- '  '
      print -rn -- "${argv[i][1,$(( COLUMNS > 4 ? COLUMNS - 4 : 72 ))]}"
      print -- '\e[0m'
    done
    read -rsk1 key || return 130
    if [[ $key == $'\e' ]]; then
      read -rst 0.15 -k1 key && [[ $key == '[' || $key == O ]] && read -rsk1 key || return 130
    fi
    case $key in
      A|k) (( pos = (pos + $# - 2) % $# + 1 )) ;;
      B|j) (( pos = pos % $# + 1 )) ;;
      $'\n'|$'\r') REPLY=$pos; return 0 ;;
      q) return 130 ;;
    esac
    print -n -- "\e[${#}A"
  done
}
