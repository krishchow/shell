# progress.sh — a progress line pinned to the bottom of the terminal.
#
# Source it from a bash script (or use the `progress` command from any shell):
#
#   source "$DOTFILES/scripts/lib/progress.sh"
#   progress_begin 12            # 12 steps in all; 0 when the count is unknown
#   progress_step "Homebrew"     # step 1 of 12 starts now
#   ...                          # run anything; its output scrolls as usual
#   progress_step "Brewfile"
#   ...
#   progress_end                 # put the terminal back (also runs on exit)
#
# While a step runs, the last row of the terminal shows
#
#   ━━━━━━╸─────────────  4/12  Brewfile packages  ·  1:07
#
# with the clock ticking, so a step that prints nothing for minutes still
# shows that it is alive, which step it is and how far along the whole run is.
#
# How: the terminal's scroll region is shrunk by one row (the same thing apt
# does), so everything the script and its commands print scrolls above the
# line, untouched: nothing is captured or piped. A password prompt or a
# command's own progress output therefore still works. A small background loop
# redraws the line once a second.
#
# It draws only when stderr is a terminal that can do it. Piped or redirected
# output, CI, TERM=dumb, a very short window or PROGRESS=plain give no escape
# codes at all: progress_step then prints nothing, as callers already log their
# own steps. NO_COLOR drops the colours and a non-UTF-8 locale gets an ASCII
# bar. Standard VT100 sequences only, so it behaves the same in Terminal,
# iTerm2, Ghostty, kitty, the VS Code terminal and inside tmux.

_PG_ACTIVE=0
_PG_TOTAL=0
_PG_N=0
_PG_LABEL=""
_PG_START=0
_PG_ROWS=0
_PG_COLS=0
_PG_TICKER=""

# Can the pinned line be drawn here?
progress_capable() {
    [[ "${PROGRESS:-}" != plain ]] || return 1
    [[ -t 2 && "${TERM:-dumb}" != dumb ]] || return 1
    _progress_size || return 1
    (( _PG_ROWS >= 8 && _PG_COLS >= 40 ))
}

_progress_size() {
    local size
    size="$(stty size 2>/dev/null </dev/tty)" || return 1
    _PG_ROWS="${size% *}"
    _PG_COLS="${size#* }"
    [[ "$_PG_ROWS" =~ ^[0-9]+$ && "$_PG_COLS" =~ ^[0-9]+$ ]]
}

# The line for the current step, at most _PG_COLS wide.
_progress_line() {
    local elapsed=$(( SECONDS - _PG_START )) width=20
    (( _PG_COLS < 70 )) && width=10
    local clock="" count="" bar="" full="" rest="" head="" label="$_PG_LABEL" room=0
    local f="━" h="╸" e="─" sep="·" on="" dim="" bold="" off=""
    clock="$(printf '%d:%02d' $(( elapsed / 60 )) $(( elapsed % 60 )))"

    case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
        *UTF-8*|*utf8*|*UTF8*|*utf-8*) ;;
        *) f="#" h="#" e="-" sep="|" ;;
    esac
    if [[ -z "${NO_COLOR:-}" ]]; then
        on=$'\e[36m' dim=$'\e[2m' bold=$'\e[1m' off=$'\e[0m'
    fi

    if (( _PG_TOTAL > 0 )); then
        # Finished steps fill the bar; the running one is its leading edge.
        local done_cells=$(( (_PG_N - 1) * width / _PG_TOTAL ))
        printf -v full '%*s' "$done_cells" ''
        printf -v rest '%*s' $(( width - done_cells - 1 )) ''
        head="$h"
        count="$(printf '%*d/%d' "${#_PG_TOTAL}" "$_PG_N" "$_PG_TOTAL")  "
    else
        # Unknown length: a short block that travels along the bar.
        local at=$(( elapsed % (width - 3) ))
        printf -v full '%*s' "$at" ''
        printf -v rest '%*s' $(( width - at - 4 )) ''
        head="$f$f$f$f"
        bar="$dim${full// /$e}$off$on$head$off$dim${rest// /$e}$off"
    fi
    [[ -n "$bar" ]] || bar="$on${full// /$f}$head$off$dim${rest// /$e}$off"

    room=$(( _PG_COLS - width - ${#count} - ${#clock} - 10 ))
    (( room < 4 )) && room=4
    if (( ${#label} > room )); then
        label="${label:0:room-2}"
        [[ "$sep" == "|" ]] && label="${label}.." || label="${label}…"
    fi

    printf ' %s  %s%s%s%s  %s%s  %s%s' "$bar" "$count" "$bold" "$label" "$off" "$dim" "$sep" "$clock" "$off"
}

_progress_draw() {
    # One write, so it cannot be split by whatever else is printing: save the
    # cursor, go to the last row, clear it, draw, put the cursor back.
    printf '\e7\e[%d;1H\e[2K%s\e8' "$_PG_ROWS" "$(_progress_line)" >&2
}

_progress_reserve() {
    # A newline first so the cursor is never on the row being taken away.
    # Setting the region moves the cursor home, hence the save and restore.
    printf '\n\e7\e[1;%dr\e8\e[1A' $(( _PG_ROWS - 1 )) >&2
}

_progress_ticker_stop() {
    [[ -n "$_PG_TICKER" ]] || return 0
    { kill "$_PG_TICKER" && wait "$_PG_TICKER"; } 2>/dev/null || true
    _PG_TICKER=""
}

_progress_ticker_start() {
    _progress_ticker_stop
    (
        trap 'exit 0' TERM
        rows="$_PG_ROWS" cols="$_PG_COLS"
        while sleep 1; do
            # Follow a resized window: move the reserved row with it.
            if _progress_size && [[ "$_PG_ROWS" != "$rows" || "$_PG_COLS" != "$cols" ]]; then
                printf '\e7\e[1;%dr\e8' $(( _PG_ROWS - 1 )) >&2
                rows="$_PG_ROWS" cols="$_PG_COLS"
            fi
            _progress_draw
        done
    ) &
    _PG_TICKER=$!
}

# progress_begin <total-steps>   (0 = unknown)
progress_begin() {
    _PG_TOTAL="${1:-0}"
    _PG_N=0
    progress_capable || return 0
    _PG_ACTIVE=1
    _progress_reserve
    trap 'progress_end' EXIT
    trap 'progress_end; trap - INT; kill -INT $$' INT
    trap 'progress_end; exit 143' TERM
}

# progress_step <label>   the next step starts now
progress_step() {
    _PG_N=$(( _PG_N + 1 ))
    _PG_LABEL="$1"
    _PG_START=$SECONDS
    (( _PG_ACTIVE )) || return 0
    _progress_size || true
    _progress_draw
    _progress_ticker_start
}

# progress_end   give the row back and leave the terminal as it was
progress_end() {
    (( _PG_ACTIVE )) || return 0
    _PG_ACTIVE=0
    _progress_ticker_stop
    _progress_size || true
    printf '\e7\e[r\e[%d;1H\e[2K\e8' "$_PG_ROWS" >&2
    trap - EXIT INT TERM
}
