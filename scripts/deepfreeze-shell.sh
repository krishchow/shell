#!/usr/bin/env bash
# deepfreeze-shell.sh             move new alias and PATH lines from the home rc
#                                 files into .aliases and .path; report the rest
# deepfreeze-shell.sh --check     change nothing; list what the repo lacks, and
#                                 exit 1 if there is anything
# deepfreeze-shell.sh --check --summary
#                                 the same answer as one line (nothing when clean)
#
# The rule this keeps: ~/.zshrc and the other home rc files hold the line that
# sources this repo, and nothing else that matters. A line that exists only
# there works on this machine and is missing on the next one.
#
# Every entry in those files (a line, or a whole if/case/loop/function block)
# is one of:
#   covered   the repo's shell files have the same line: safe to delete here
#   ignored   .rcignore lists it: meant to stay on this machine
#   drift     neither. Move it into the repo, or list it in .rcignore
#
# .env is never read or written. An export that lives there cannot be seen as
# covered: delete it from the home rc file, or list it in .rcignore.

set -euo pipefail

DOTFILES="${DOTFILES:-$HOME/projects/shell}"
DRY_RUN="${DRY_RUN:-0}"
DATE_TAG="$(date +%Y-%m-%d)"
CHECK=0
SUMMARY=0
for arg in "$@"; do
    case "$arg" in
        --check)   CHECK=1 ;;
        --summary) SUMMARY=1 ;;
        *) echo "usage: deepfreeze-shell.sh [--check [--summary]]" >&2; exit 64 ;;
    esac
done
# A check never writes, whatever DRY_RUN says.
[[ "$CHECK" == "1" ]] && DRY_RUN=1

info() { echo "→ $*"; }
ok()   { echo "✓ $*"; }
dry()  { echo "  [DRY-RUN] would: $*"; }

RC_FILES=("$HOME/.zshrc" "$HOME/.zprofile" "$HOME/.zshenv" "$HOME/.bash_profile" "$HOME/.bashrc")
IGNORE_FILE="$DOTFILES/.rcignore"
PATH_TOKEN_RE='[A-Za-z0-9_/.{}$-]*/[A-Za-z0-9_/.{}$-]*'

# Kept in variables: bash 3.2 and later bashes read a regex written in place
# differently, and agree on one that comes from a variable.
RE_ALIAS='^alias [A-Za-z0-9_-]+='
RE_PATH='(^|[[:space:];])(export[[:space:]]+)?PATH='
RE_EXPORT='^export[[:space:]]+([A-Za-z_][A-Za-z0-9_]*)='
RE_OPEN='^(if|for|while|until|case|select)[[:space:]]'
RE_BRACE='\{$'
RE_CLOSE='^(fi|done|esac|\})([[:space:];&|]|$)'
RE_CLOSE_END=';[[:space:]]*(fi|done|esac)$'
TILDE='~'

NEW_PATH_HEADER_WRITTEN=0
NEW_ALIAS_HEADER_WRITTEN=0

REPORT_NEW=""
REPORT_DRIFT=""
REPORT_DUP=""
DRIFT_COUNT=0
DRIFT_FILES=""
IGNORED_COUNT=0

# What the repo's shell loads, without comments. .env is left out on purpose.
REPO_LINES="$(
    for f in "$DOTFILES/.zshrc" "$DOTFILES/.path" "$DOTFILES/.aliases" "$DOTFILES"/.*.zsh; do
        if [[ -f "$f" ]]; then grep -v '^[[:space:]]*#' "$f" || true; fi
    done
)"

# The text entries to ignore, one per line.
IGNORES=""
if [[ -f "$IGNORE_FILE" ]]; then
    IGNORES="$(sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "$IGNORE_FILE" | grep -v -e '^#' -e '^$' || true)"
fi

trim() { printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'; }

# A line without its trailing comment, when that comment holds no quotes (so
# a # inside a string is left alone).
strip_comment() { printf '%s' "$1" | sed -E "s/[[:space:]]+#[^\"']*\$//"; }

in_repo() { [[ -n "$1" ]] && grep -qF -- "$1" <<< "$REPO_LINES"; }

# True when .rcignore names any line of this entry.
is_ignored() {
    local entry="$1" pattern
    [[ -n "$IGNORES" ]] || return 1
    while IFS= read -r pattern; do
        if [[ -n "$pattern" && "$entry" == *"$pattern"* ]]; then return 0; fi
    done <<< "$IGNORES"
    return 1
}

# True when every line of a block is in the repo.
block_in_repo() {
    local line
    while IFS= read -r line; do
        in_repo "$(strip_comment "$line")" || return 1
    done <<< "$1"
}

# Never show a value: it may be a token.
display() {
    local first="${1%%$'\n'*}" count
    if [[ ! "$first" =~ $RE_PATH && "$first" =~ $RE_EXPORT ]]; then
        first="${BASH_REMATCH[0]}…"
    fi
    count="$(grep -c '' <<< "$1")"
    if (( count > 1 )); then first="$first  … ($count lines)"; fi
    printf '%s' "$first"
}

short() { printf '%s' "${1/#$HOME/$TILDE}"; }

add_drift() {
    local entry="$1" rc="$2" note="${3:-}"
    DRIFT_COUNT=$((DRIFT_COUNT + 1))
    REPORT_DRIFT="${REPORT_DRIFT}  $(display "$entry")  ($(short "$rc")${note:+; $note})
"
    case " $DRIFT_FILES " in
        *" $(short "$rc") "*) ;;
        *) DRIFT_FILES="${DRIFT_FILES:+$DRIFT_FILES }$(short "$rc")" ;;
    esac
}

add_dup() { REPORT_DUP="${REPORT_DUP}  $(display "$1")  ($(short "$2"))
"; }

# Extracts path-like tokens (segments containing "/") from a line and checks
# whether every one already appears in .path — literally, or with the live
# $HOME value normalized back to the "$HOME" variable form (rc files tend to
# have $HOME expanded to a literal path; .path tends to use the variable).
is_duplicate_path() {
    local line="$1" token normalized found_any=0
    while IFS= read -r token; do
        [[ -z "$token" ]] && continue
        found_any=1
        normalized="${token//$HOME/\$HOME}"
        if grep -qF "$token" "$DOTFILES/.path" 2>/dev/null; then
            continue
        elif [[ "$normalized" != "$token" ]] && grep -qF "$normalized" "$DOTFILES/.path" 2>/dev/null; then
            continue
        else
            return 1
        fi
    done < <(grep -oE "$PATH_TOKEN_RE" <<< "$line" || true)
    [[ "$found_any" == "1" ]]
}

migrate_path_line() {
    local line="$1" comment="$2" src="$3"
    if [[ "$DRY_RUN" == "1" ]]; then
        [[ "$CHECK" == "1" ]] || dry "append PATH line to .path: $line (from $src)"
        return
    fi
    if [[ "$NEW_PATH_HEADER_WRITTEN" == "0" ]]; then
        { echo ""; echo "# --- deepfreeze: migrated from $src on $DATE_TAG ---"; } >> "$DOTFILES/.path"
        NEW_PATH_HEADER_WRITTEN=1
    fi
    [[ -n "$comment" ]] && printf '%s\n' "$comment" >> "$DOTFILES/.path"
    echo "$line" >> "$DOTFILES/.path"
}

migrate_alias_line() {
    local line="$1" comment="$2" src="$3"
    if [[ "$DRY_RUN" == "1" ]]; then
        [[ "$CHECK" == "1" ]] || dry "append alias line to .aliases: $line (from $src)"
        return
    fi
    if [[ "$NEW_ALIAS_HEADER_WRITTEN" == "0" ]]; then
        { echo ""; echo "# --- deepfreeze: migrated from $src on $DATE_TAG ---"; } >> "$DOTFILES/.aliases"
        NEW_ALIAS_HEADER_WRITTEN=1
    fi
    [[ -n "$comment" ]] && printf '%s\n' "$comment" >> "$DOTFILES/.aliases"
    echo "$line" >> "$DOTFILES/.aliases"
}

# One line that stands on its own.
handle_line() {
    local line="$1" comment="$2" rc="$3" name
    # The line that sources this repo.
    [[ "$line" == *"$DOTFILES"* ]] && return 0
    if is_ignored "$line"; then
        IGNORED_COUNT=$((IGNORED_COUNT + 1))
        return 0
    fi

    if [[ "$line" =~ $RE_ALIAS ]]; then
        name="$(printf '%s' "$line" | sed -E 's/^alias ([A-Za-z0-9_-]+)=.*/\1/')"
        if grep -qE "^alias ${name}=" "$DOTFILES/.aliases" 2>/dev/null; then
            add_dup "$line" "$rc"
        elif [[ "$CHECK" == "1" ]]; then
            add_drift "$line" "$rc" "make deepfreeze moves it into .aliases"
        else
            migrate_alias_line "$line" "$comment" "$rc"
            REPORT_NEW="${REPORT_NEW}  $line  ($(short "$rc") -> .aliases)
"
        fi
    elif [[ "$line" =~ $RE_PATH ]]; then
        if is_duplicate_path "$line" || in_repo "$(strip_comment "$line")"; then
            add_dup "$line" "$rc"
        elif [[ "$CHECK" == "1" ]]; then
            add_drift "$line" "$rc" "make deepfreeze moves it into .path"
        else
            migrate_path_line "$line" "$comment" "$rc"
            REPORT_NEW="${REPORT_NEW}  $line  ($(short "$rc") -> .path)
"
        fi
    elif [[ "$line" =~ $RE_EXPORT ]]; then
        # Covered when the repo exports that name, whatever the value.
        if in_repo "$(strip_comment "$line")" || in_repo "export ${BASH_REMATCH[1]}="; then
            add_dup "$line" "$rc"
        else
            add_drift "$line" "$rc"
        fi
    elif in_repo "$(strip_comment "$line")"; then
        add_dup "$line" "$rc"
    else
        add_drift "$line" "$rc"
    fi
}

# A whole if/case/loop/function. Its lines are never moved one by one: a case
# arm or a `fi` on its own in .path would break it.
handle_block() {
    local block="$1" rc="$2"
    [[ "$block" == *"$DOTFILES"* ]] && return 0
    if is_ignored "$block"; then
        IGNORED_COUNT=$((IGNORED_COUNT + 1))
    elif block_in_repo "$block"; then
        add_dup "$block" "$rc"
    else
        add_drift "$block" "$rc"
    fi
}

if [[ "$CHECK" != "1" ]]; then
    info "Scanning shell rc files for un-migrated additions..."
fi

for rc in "${RC_FILES[@]}"; do
    [[ -f "$rc" ]] || continue

    prev_comment=""
    depth=0
    block=""
    while IFS= read -r raw_line || [[ -n "$raw_line" ]]; do
        line="$(trim "$raw_line")"

        if [[ -z "$line" ]]; then
            (( depth > 0 )) || prev_comment=""
            continue
        fi
        if [[ "$line" == \#* ]]; then
            (( depth > 0 )) || prev_comment="${prev_comment:+$prev_comment$'\n'}$line"
            continue
        fi

        # How this line changes the nesting. Counts the keyword that starts a
        # line and the one that ends it, which is how rc files are written.
        opens=0; closes=0
        code="$(strip_comment "$line")"
        if [[ "$code" =~ $RE_OPEN ]]; then opens=1; fi
        if [[ "$code" =~ $RE_BRACE ]]; then opens=$((opens + 1)); fi
        if [[ "$code" =~ $RE_CLOSE ]]; then closes=1; fi
        if [[ "$code" =~ $RE_CLOSE_END ]]; then closes=$((closes + 1)); fi

        if (( depth == 0 && opens <= closes )); then
            handle_line "$line" "$prev_comment" "$rc"
            prev_comment=""
            continue
        fi

        block="${block:+$block$'\n'}$line"
        depth=$((depth + opens - closes))
        if (( depth <= 0 )); then
            handle_block "$block" "$rc"
            block=""; depth=0; prev_comment=""
        fi
    done < "$rc"
    # A block the file never closed.
    if [[ -n "$block" ]]; then handle_block "$block" "$rc"; fi
done

entries() { if (( $1 == 1 )); then echo "1 entry"; else echo "$1 entries"; fi; }

if [[ "$CHECK" == "1" ]]; then
    if (( DRIFT_COUNT == 0 )); then
        [[ "$SUMMARY" == "1" ]] || ok "Home rc files hold nothing the repo lacks"
        exit 0
    fi
    files="${DRIFT_FILES// /, }"
    if [[ "$SUMMARY" == "1" ]]; then
        echo "$(entries "$DRIFT_COUNT") in $files not in dotfiles, so a new machine would lack them. To see them: deepfreeze-shell.sh --check"
    else
        echo "$(entries "$DRIFT_COUNT") in $files not in dotfiles:"
        printf '%s' "$REPORT_DRIFT"
        echo ""
        echo "A new machine will not have these. For each one, either move it into the"
        echo "repo (.path, .aliases, a .zsh file; a secret goes in secrets/.env) and delete"
        echo "it here, or list it in .rcignore if it belongs on this machine only."
    fi
    exit 1
fi

echo ""
if [[ -n "$REPORT_NEW" ]]; then
    echo "New additions migrated into .path / .aliases:"
    printf '%s' "$REPORT_NEW"
else
    echo "No new PATH/alias additions found."
fi

if [[ -n "$REPORT_DRIFT" ]]; then
    echo ""
    echo "Not in the repo, and not moved automatically ($(entries "$DRIFT_COUNT")). Move each into the"
    echo "repo by hand (a secret goes in secrets/.env), or list it in .rcignore:"
    printf '%s' "$REPORT_DRIFT"
fi

if [[ -n "$REPORT_DUP" ]]; then
    echo ""
    echo "Already covered by dotfiles — safe to remove manually from the source files:"
    printf '%s' "$REPORT_DUP"
fi

if (( IGNORED_COUNT > 0 )); then
    echo ""
    echo "Left alone because .rcignore lists them: $(entries "$IGNORED_COUNT")"
fi

echo ""
ok "Shell-rc scan complete"
