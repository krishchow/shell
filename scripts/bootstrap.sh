#!/usr/bin/env bash
set -euo pipefail
# TRACE=1 prints every command as it runs (bash -x), for debugging this script.
[[ "${TRACE:-0}" == "1" ]] && set -x

DOTFILES="${DOTFILES:-$HOME/projects/shell}"
ZSHRC="$HOME/.zshrc"
SOURCE_LINE="source \"$DOTFILES/.zshrc\""
DRY_RUN="${DRY_RUN:-0}"

# Progress line pinned to the bottom of the terminal while steps run
# (scripts/lib/progress.sh). Without the file the calls do nothing.
if [[ -r "$DOTFILES/scripts/lib/progress.sh" ]]; then
    source "$DOTFILES/scripts/lib/progress.sh"
else
    progress_begin() { :; }
    progress_step() { :; }
    progress_end() { :; }
fi

# ────────────────────────────── logging ──────────────────────────────

info()   { echo "→ $*"; }
ok()     { echo "✓ $*"; }
warn()   { echo "⚠ $*" >&2; }
err()    { echo "✗ $*" >&2; }
dry()    { echo "  [DRY-RUN] would: $*"; }

run() {
    if [[ "$DRY_RUN" == "1" ]]; then
        dry "$*"
        return 0
    fi
    "$@"
}

# Run a command with sudo, saying first what the password is for and exactly
# what will run with it. sudo's own prompt is a bare "Password:", which explains
# nothing in the middle of install output. Silent when sudo won't need to ask.
#   sudo_for "<why, in a sentence or two>" <command> [args...]
sudo_for() {
    local reason="$1"; shift
    # Already root (a container, say), where sudo is often not even installed.
    if (( EUID == 0 )); then "$@"; return; fi
    if ! sudo -n true 2>/dev/null; then
        {
            echo ""
            echo "🔑 Your password is needed for one step (sudo):"
            echo "$reason" | fold -s -w 76 | sed 's/^/     /'
            echo "   It runs:  sudo $*"
            echo "   To skip:  press Enter with no password. The rest carries on."
            echo ""
        } >&2
    fi
    sudo -p "   Password for %u: " "$@"
}

# Offer to log in to a service during make install. Never fatal: a skipped or
# failed login leaves the rest of the setup running.
#   offer_login <key> <service> "<what it is for>" <command> [args...]
# Answering "no" is remembered under <key>, so later installs don't ask again;
# an installer's check() reads that with login_declined. `make login` asks again.
LOGINS_DECLINED_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/logins-declined"

login_declined() { grep -qxF "$1" "$LOGINS_DECLINED_FILE" 2>/dev/null; }

offer_login() {
    local key="$1" service="$2" reason="$3" answer="" rc=0 saved_trap
    shift 3
    INSTALL_SKIPPED=1   # until it works
    if ! { : </dev/tty; } 2>/dev/null; then
        info "Not logged in to $service, and no terminal to do it from. Later: make login"
        return 1
    fi
    {
        echo ""
        echo "🔑 Log in to $service?"
        echo "$reason" | fold -s -w 76 | sed 's/^/     /'
        printf '   Enter to log in, or n to skip: '
    } >/dev/tty
    read -r answer </dev/tty || return 1
    case "$answer" in
        n|N|no|No|NO)
            mkdir -p "$(dirname "$LOGINS_DECLINED_FILE")" && echo "$key" >> "$LOGINS_DECLINED_FILE"
            info "Skipped. To log in later: make login"
            return 1
            ;;
    esac
    # Ctrl-C gives up on the login only, not on the rest of the install.
    saved_trap="$(trap -p INT)"   # the progress line has one
    trap : INT
    "$@" </dev/tty || rc=$?
    trap - INT
    eval "$saved_trap"
    if (( rc == 0 )); then INSTALL_SKIPPED=0; else warn "Not logged in to $service. To try again: make login"; fi
    return "$rc"
}

# ────────────────────────────── zshrc bootstrap ──────────────────────────────

bootstrap_zshrc() {
    info "Bootstrapping ~/.zshrc..."

    if grep -Fq "$SOURCE_LINE" "$ZSHRC" 2>/dev/null; then
        ok "Source line already present in ~/.zshrc"
        return 0
    fi

    if [[ -f "$ZSHRC" ]] && [[ -s "$ZSHRC" ]]; then
        run cp "$ZSHRC" "$HOME/.zshrc.bak.$(date +%s)"
        ok "Backed up existing ~/.zshrc"
    fi

    run bash -c "echo '$SOURCE_LINE' >> \"$ZSHRC\""
    ok "Added source line to ~/.zshrc"
}

unlink_zshrc() {
    info "Removing source line from ~/.zshrc..."

    if [[ ! -f "$ZSHRC" ]]; then
        ok "~/.zshrc does not exist"
        return 0
    fi

    if ! grep -Fq "$SOURCE_LINE" "$ZSHRC"; then
        ok "Source line not found in ~/.zshrc"
        return 0
    fi

    if [[ "$DRY_RUN" == "1" ]]; then
        dry "grep -Fv '$SOURCE_LINE' $ZSHRC > $ZSHRC.tmp && mv $ZSHRC.tmp $ZSHRC"
        return 0
    fi

    # grep exits 1 when nothing is left, i.e. the source line was the only line.
    { grep -Fv "$SOURCE_LINE" "$ZSHRC" || [[ $? -eq 1 ]]; } > "$ZSHRC.tmp"
    mv "$ZSHRC.tmp" "$ZSHRC"
    ok "Removed source line from ~/.zshrc"
}

# ────────────────────────────── installers ──────────────────────────────

# Homebrew may be installed without being on PATH: a new shell that has not
# loaded .path yet, or a script started by something else.
brew_on_path() {
    local prefix
    command -v brew &>/dev/null && return 0
    for prefix in /opt/homebrew /usr/local; do
        if [[ -x "$prefix/bin/brew" ]]; then
            eval "$("$prefix/bin/brew" shellenv)"
            return 0
        fi
    done
    return 1
}

# Names as one line: "a, b, c".
_join_lines() { paste -sd, - <<<"${1%$'\n'}" | sed 's/,/, /g'; }

# One line when ~/.zshrc or another home rc file has something the repo does
# not (scripts/deepfreeze-shell.sh --check). Never fatal.
rc_drift_note() {
    local note
    note="$("$DOTFILES/scripts/deepfreeze-shell.sh" --check --summary 2>/dev/null)" || {
        [[ -z "$note" ]] || warn "$note"
    }
}

# Runs every installer, or those matching the globs given, in one pass with one
# summary. A machine may be blank, set up already, or half set up by something
# else, so each installer's check() asks whether the result is there, whoever
# made it, and install() only adds what is missing. One that fails does not stop
# the others; the summary lists it.
#   run_installers [glob...]
run_installers() {
    local dir="$DOTFILES/scripts/installers"
    if [[ ! -d "$dir" ]]; then
        return 0
    fi
    local full=0
    if (( $# == 0 )); then full=1; set -- '*.sh'; fi

    local platform installer name dependency missing rc saved_trap interrupted glob
    local present=0 added="" needs_you="" failed=""
    local -a installers=()
    platform="$(uname -s)"
    for glob in "$@"; do
        for installer in "$dir/"$glob; do
            if [[ -f "$installer" ]]; then installers+=("$installer"); fi
        done
    done
    progress_begin "${#installers[@]}"
    # The ${x[@]+...} form: bash 3.2 treats an empty array as unset under `set -u`.
    for installer in ${installers[@]+"${installers[@]}"}; do
        unset DESCRIPTION PLATFORMS REQUIRED_COMMANDS check install 2>/dev/null || true
        source "$installer"
        name="${DESCRIPTION:-$(basename "$installer")}"
        progress_step "$name"
        if [[ -n "${PLATFORMS:-}" && " $PLATFORMS " != *" $platform "* ]]; then
            info "Skipping $name on $platform"
            continue
        fi
        missing=""
        for dependency in ${REQUIRED_COMMANDS:-}; do
            command -v "$dependency" >/dev/null || missing="$missing $dependency"
        done
        if [[ -n "$missing" ]]; then
            warn "Skipping $name: it needs$missing, not found here"
            needs_you+="$name (needs$missing)"$'\n'
            continue
        fi
        if ! declare -f install &>/dev/null; then
            warn "Installer $installer has no install() function, skipping"
            continue
        fi
        if declare -f check &>/dev/null && check; then
            ok "$name already installed"
            present=$((present + 1))
            continue
        fi

        info "Installing $name..."
        if [[ "$DRY_RUN" == "1" ]]; then
            dry "install"
            added+="$name"$'\n'
            continue
        fi
        # In a subshell with `set -e`, so a failing step ends this installer
        # only. (Not in an `if` or `||`: bash ignores `set -e` inside those.)
        # An install() that gives up without failing sets INSTALL_SKIPPED.
        interrupted=0
        saved_trap="$(trap -p INT)"
        trap 'interrupted=1' INT
        set +e
        ( set -e; INSTALL_SKIPPED=0; install; (( INSTALL_SKIPPED == 0 )) || exit 75 )
        rc=$?
        set -e
        trap - INT
        eval "$saved_trap"
        # Ctrl-C stops everything, unless the installer dealt with it (a login).
        if (( interrupted && rc != 75 && rc != 0 )); then
            kill -INT $$
        fi
        case "$rc" in
            0)  ok "$name installed"; added+="$name"$'\n' ;;
            75) needs_you+="$name"$'\n' ;;
            *)  err "$name failed (exit $rc) — carrying on with the rest"; failed+="$name"$'\n' ;;
        esac
    done
    progress_end

    echo ""
    (( present == 0 )) || ok "Already set up: $present"
    if [[ -n "$added" ]]; then
        if [[ "$DRY_RUN" == "1" ]]; then info "Would add: $(_join_lines "$added")"
        else ok "Added: $(_join_lines "$added")"; fi
    fi
    [[ -z "$needs_you" ]] || warn "Not done, see above: $(_join_lines "$needs_you")"
    # A full install also says whether the home rc files hold anything this
    # repo lacks: such a line works here and is missing on the next machine.
    if (( full )); then rc_drift_note; fi
    if [[ -n "$failed" ]]; then
        err "Failed, see above: $(_join_lines "$failed")"
        return 1
    fi
}

# ────────────────────────────── brewfile freeze ──────────────────────────────

freeze_brewfile() {
    local brewfile="$DOTFILES/Brewfile"
    local ignore_file="$DOTFILES/.brewignore"
    local tmpfile
    tmpfile="$(mktemp)"

    info "Freezing installed packages to Brewfile..."

    if [[ "$DRY_RUN" == "1" ]]; then
        dry "brew bundle dump --force --no-describe --no-mas --no-vscode --file=$brewfile (respecting .brewignore)"
        rm -f "$tmpfile"
        return 0
    fi

    brew bundle dump --force --no-describe --no-mas --no-vscode --file="$tmpfile"

    if [[ -f "$ignore_file" ]]; then
        local pattern_file
        pattern_file="$(mktemp)"
        grep -Ev '^[[:space:]]*(#|$)' "$ignore_file" | sed 's/^/"/; s/$/"/' > "$pattern_file"
        grep -vFf "$pattern_file" "$tmpfile" > "$tmpfile.filtered" || true
        mv "$tmpfile.filtered" "$tmpfile"
        rm -f "$pattern_file"
        ok "Applied exclusions from .brewignore"
    fi

    mv "$tmpfile" "$brewfile"
    ok "Brewfile updated with current package state"
}

# ────────────────────────────── runtime version freeze ──────────────────────────────

freeze_runtime_versions() {
    info "Freezing runtime version pins..."

    if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
        set +u
        \. "$HOME/.nvm/nvm.sh" 2>/dev/null || true
        set -u
        local node_version
        node_version="$(nvm version default 2>/dev/null || true)"
        if [[ -n "$node_version" && "$node_version" != "N/A" ]]; then
            if [[ "$DRY_RUN" == "1" ]]; then
                dry "write $node_version to $DOTFILES/.nvmrc"
            else
                echo "$node_version" > "$DOTFILES/.nvmrc"
                ok "Pinned nvm default version: $node_version"
            fi
        else
            info "No nvm default alias set — skipping .nvmrc"
        fi
    fi

    if command -v pyenv &>/dev/null; then
        local py_version
        py_version="$(pyenv global 2>/dev/null || true)"
        if [[ -n "$py_version" && "$py_version" != "system" ]]; then
            if [[ "$DRY_RUN" == "1" ]]; then
                dry "write $py_version to $DOTFILES/.python-version"
            else
                echo "$py_version" > "$DOTFILES/.python-version"
                ok "Pinned pyenv global version: $py_version"
            fi
        else
            info "pyenv global is 'system' or unset — nothing to pin"
        fi
    fi

    if command -v tfenv &>/dev/null; then
        # Every installed version goes to .tfenv-versions; the default is
        # resolved from / so this repo's own .terraform-version can't shadow it.
        local tf_versions tf_default
        tf_versions="$(tfenv list 2>/dev/null | sed -E 's/^[* ]+//; s/ .*//' | grep -E '^[0-9]' || true)"
        tf_default="$(cd / && unset TFENV_TERRAFORM_VERSION && tfenv version-name 2>/dev/null || true)"
        if [[ -n "$tf_versions" ]]; then
            if [[ "$DRY_RUN" == "1" ]]; then
                dry "write $(echo $tf_versions) to $DOTFILES/.tfenv-versions"
            else
                echo "$tf_versions" > "$DOTFILES/.tfenv-versions"
                ok "Pinned tfenv installed versions: $(echo $tf_versions)"
            fi
        else
            info "No tfenv versions installed — skipping .tfenv-versions"
        fi
        if [[ "$tf_default" =~ ^[0-9] ]]; then
            if [[ "$DRY_RUN" == "1" ]]; then
                dry "write $tf_default to $DOTFILES/.terraform-version"
            else
                echo "$tf_default" > "$DOTFILES/.terraform-version"
                ok "Pinned tfenv default version: $tf_default"
            fi
        else
            info "No tfenv default version set — skipping .terraform-version"
        fi
    fi
}

# ────────────────────────────── dock freeze ──────────────────────────────

freeze_dock() {
    local layout="$DOTFILES/dock/layout"

    [[ "$(uname -s)" == Darwin ]] || return 0
    info "Freezing the Dock layout..."

    if [[ "$DRY_RUN" == "1" ]]; then
        dry "write this Mac's Dock (apps, folders, settings) to $layout"
        return 0
    fi

    mkdir -p "$(dirname "$layout")"
    {
        echo "# Dock layout: apps left to right, then folders, then settings."
        echo "# Written by \`make dock-freeze\` / \`make deepfreeze\`, applied by \`make install\`."
        echo "# Format: scripts/dock-layout."
        "$DOTFILES/scripts/dock-layout" snapshot
    } > "$layout"
    ok "Dock layout written to dock/layout ($(grep -c '^app ' "$layout") apps)"
}

# ────────────────────────────── git config freeze ──────────────────────────────

freeze_git_config() {
    local extra="$DOTFILES/git/gitconfig"

    info "Freezing global git config extras..."

    if [[ "$DRY_RUN" == "1" ]]; then
        dry "capture git config --global --list (excluding user.*/github.user/filter.lfs.*/credential-shaped keys) into $extra"
        return 0
    fi

    mkdir -p "$(dirname "$extra")"
    touch "$extra"

    local added=0 skipped=0
    local key
    while IFS= read -r key; do
        [[ -z "$key" ]] && continue
        case "$key" in
            user.*|github.user|filter.lfs.*|credential.*|url.*.insteadof|include.*|includeif.*) continue ;;
        esac
        if [[ "$key" =~ (token|secret|credential|password) ]]; then
            skipped=$((skipped + 1))
            continue
        fi

        local -a values=()
        local value has_secret=0
        while IFS= read -r value; do
            [[ -z "$value" ]] && continue
            if [[ "$value" =~ (token|secret|password) ]]; then
                skipped=$((skipped + 1))
                has_secret=1
                continue
            fi
            values+=("$value")
        done < <(git config --global --get-all "$key" 2>/dev/null || true)

        # Re-sync this key's values so stale/replaced entries (e.g. core.editor
        # changing vim -> nvim) don't linger as duplicate lines.
        (( has_secret )) && continue
        local existing
        existing="$(git config --file "$extra" --get-all "$key" 2>/dev/null || true)"
        local desired
        desired="$(printf '%s\n' "${values[@]}")"
        if [[ "$existing" != "$desired" ]]; then
            git config --file "$extra" --unset-all "$key" 2>/dev/null || true
            for value in "${values[@]}"; do
                git config --file "$extra" --add "$key" "$value"
            done
            added=$((added + 1))
        fi
    done < <(git config --global --name-only --list 2>/dev/null | sort -u)

    if (( added > 0 )); then
        ok "Added $added new git config entr$([[ $added -eq 1 ]] && echo y || echo ies) to git/gitconfig"
    else
        ok "git/gitconfig already up to date"
    fi
    if (( skipped > 0 )); then
        warn "Skipped $skipped credential/token/secret-shaped git config entr$([[ $skipped -eq 1 ]] && echo y || echo ies) — review manually if needed"
    fi
}

# ────────────────────────────── custom launchd agents ──────────────────────────────

LAUNCHD_VENDOR_PREFIXES=(com.apple. com.google. com.microsoft. com.docker. com.adobe. com.oracle. com.jetbrains. org.mozilla. com.1password.)

freeze_launchd_agents() {
    local src_dir="$HOME/Library/LaunchAgents"
    local dst_dir="$DOTFILES/launchd"

    info "Freezing custom launchd agents..."

    if [[ ! -d "$src_dir" ]]; then
        ok "No LaunchAgents directory found"
        return 0
    fi

    local found=0
    local plist
    for plist in "$src_dir/"*.plist; do
        [[ -f "$plist" ]] || continue
        local label
        label="$(basename "$plist" .plist)"

        local prefix skip=0
        for prefix in "${LAUNCHD_VENDOR_PREFIXES[@]}"; do
            if [[ "$label" == "$prefix"* ]]; then
                skip=1
                break
            fi
        done
        (( skip )) && continue

        grep -qF "$DOTFILES" "$plist" 2>/dev/null && continue

        found=$((found + 1))
        local dst="$dst_dir/${label}.plist.template"
        if [[ "$DRY_RUN" == "1" ]]; then
            dry "capture $plist -> $dst (templated)"
            continue
        fi
        mkdir -p "$dst_dir"
        sed "s|$HOME|__HOME__|g" "$plist" > "$dst"
        ok "Captured $label -> launchd/${label}.plist.template"
    done

    if (( found == 0 )); then
        ok "No new custom launchd agents found"
    fi
}

install_launchd_agents() {
    local dir="$DOTFILES/launchd"

    info "Installing custom launchd agents..."

    if [[ ! -d "$dir" ]]; then
        ok "No custom launchd agents to install"
        return 0
    fi

    local log_dir="$HOME/logs"
    [[ -d "$log_dir" ]] || run mkdir -p "$log_dir"

    local template found=0
    for template in "$dir/"*.plist.template; do
        [[ -f "$template" ]] || continue
        found=1
        local label
        label="$(basename "$template" .plist.template)"
        local plist_dst="$HOME/Library/LaunchAgents/${label}.plist"

        info "Installing $label launchd agent..."
        if [[ -f "$plist_dst" ]] || [[ -L "$plist_dst" ]]; then
            if launchctl list 2>/dev/null | grep -q "$label"; then
                run launchctl unload "$plist_dst"
            fi
            run rm -f "$plist_dst"
        fi

        if [[ "$DRY_RUN" == "1" ]]; then
            dry "sed 's|__HOME__|$HOME|g; s|__DOTFILES__|$DOTFILES|g' $template > $plist_dst"
            dry "launchctl load $plist_dst"
        else
            sed "s|__HOME__|$HOME|g; s|__DOTFILES__|$DOTFILES|g" "$template" > "$plist_dst"
            launchctl load "$plist_dst"
        fi
        ok "$label agent installed and loaded"
    done

    (( found )) || ok "No custom launchd agents to install"
}

uninstall_launchd_agents() {
    local dir="$DOTFILES/launchd"

    info "Uninstalling custom launchd agents..."

    if [[ ! -d "$dir" ]]; then
        ok "No custom launchd agents installed"
        return 0
    fi

    local template found=0
    for template in "$dir/"*.plist.template; do
        [[ -f "$template" ]] || continue
        found=1
        local label
        label="$(basename "$template" .plist.template)"
        local plist_dst="$HOME/Library/LaunchAgents/${label}.plist"

        if [[ -f "$plist_dst" ]] || [[ -L "$plist_dst" ]]; then
            if launchctl list 2>/dev/null | grep -q "$label"; then
                run launchctl unload "$plist_dst"
            fi
            run rm -f "$plist_dst"
            ok "$label agent uninstalled"
        fi
    done

    (( found )) || ok "No custom launchd agents to uninstall"
}

# ────────────────────────────── repo-sync launchd agent ──────────────────────────────

install_sync() {
    local template="$DOTFILES/repo-sync/repo-sync.plist.template"
    local plist_dst="$HOME/Library/LaunchAgents/com.repo-sync.plist"
    local log_dir="$HOME/logs"

    info "Installing repo-sync launchd agent..."

    if [[ ! -d "$log_dir" ]]; then
        run mkdir -p "$log_dir"
    fi

    if [[ -f "$plist_dst" ]] || [[ -L "$plist_dst" ]]; then
        if launchctl list 2>/dev/null | grep -q "com.repo-sync"; then
            info "Unloading existing agent..."
            run launchctl unload "$plist_dst"
        fi
        run rm -f "$plist_dst"
    fi

    if [[ "$DRY_RUN" == "1" ]]; then
        dry "sed 's|__HOME__|$HOME|g; s|__DOTFILES__|$DOTFILES|g' $template > $plist_dst"
        dry "launchctl load $plist_dst"
    else
        sed "s|__HOME__|$HOME|g; s|__DOTFILES__|$DOTFILES|g" "$template" > "$plist_dst"
        launchctl load "$plist_dst"
    fi
    ok "Repo-sync agent installed and loaded (runs every hour)"
}

uninstall_sync() {
    local plist_dst="$HOME/Library/LaunchAgents/com.repo-sync.plist"

    info "Uninstalling repo-sync launchd agent..."

    if [[ -f "$plist_dst" ]] || [[ -L "$plist_dst" ]]; then
        if launchctl list 2>/dev/null | grep -q "com.repo-sync"; then
            run launchctl unload "$plist_dst"
        fi
        run rm -f "$plist_dst"
        ok "Repo-sync agent uninstalled"
    else
        ok "Repo-sync agent not installed"
    fi
}

# ────────────────────────────── tailscale restart rule ──────────────────────────────

# .tailscale.zsh restarts tailscaled when a brew upgrade leaves the old daemon
# running. The daemon is a root launchd service, so doing that without a
# password prompt needs a sudoers rule for exactly that one command.
TAILSCALE_SUDOERS="/etc/sudoers.d/dotfiles-tailscale-restart"

install_tailscale_restart() {
    info "Installing the tailscale restart sudoers rule..."

    # Both names Homebrew has used for the daemon's launchd label, so the rule
    # holds whichever one this machine has, and can be installed before the
    # service is first started.
    local kickstart="/bin/launchctl kickstart -k system"
    local rule
    rule="$(id -un) ALL=(root) NOPASSWD: $kickstart/sh.brew.tailscale, $kickstart/homebrew.mxcl.tailscale"

    if [[ "$DRY_RUN" == "1" ]]; then
        dry "write '$rule' to $TAILSCALE_SUDOERS (root:wheel 0440, checked with visudo)"
        return 0
    fi

    local tmpfile
    tmpfile="$(mktemp)"
    {
        echo "# Managed by $DOTFILES (make install / make tailscale-restart-install)."
        echo "# Lets scripts/tailscale-sync restart tailscaled without a password after a brew upgrade."
        echo "$rule"
    } > "$tmpfile"

    # A sudoers file with a syntax error locks sudo out entirely: check first.
    if ! visudo -cf "$tmpfile" >/dev/null; then
        rm -f "$tmpfile"
        err "Generated sudoers rule failed visudo's check — nothing installed"
        return 1
    fi

    if ! sudo_for "Tailscale: after a brew upgrade the old tailscaled keeps running, and every tailscale command warns 'client version != tailscaled server version'. Restarting it takes root. This writes one sudoers file that lets $(id -un) run that single restart command without a password, so it is fixed automatically from now on. It grants nothing else." \
            install -m 0440 -o root -g wheel "$tmpfile" "$TAILSCALE_SUDOERS"; then
        rm -f "$tmpfile"
        warn "Skipped: $TAILSCALE_SUDOERS was not written"
        return 1
    fi
    rm -f "$tmpfile"
    ok "Installed $TAILSCALE_SUDOERS — a stale tailscaled is now restarted without asking"
}

uninstall_tailscale_restart() {
    info "Removing the tailscale restart sudoers rule..."

    if [[ ! -e "$TAILSCALE_SUDOERS" ]]; then
        ok "Sudoers rule not installed"
        return 0
    fi

    run sudo_for "Removes the sudoers file that lets $(id -un) restart tailscaled without a password." rm -f "$TAILSCALE_SUDOERS"
    ok "Removed $TAILSCALE_SUDOERS"
}

# ────────────────────────────── lid-awake rule ──────────────────────────────

# scripts/lid-awake turns system sleep off and on, which takes root. Opt-in, not
# part of make install: without the rule lid-awake just asks for the password.
LID_AWAKE_SUDOERS="/etc/sudoers.d/dotfiles-lid-awake"

install_lid_awake() {
    info "Installing the lid-awake sudoers rule..."

    local pmset="/usr/bin/pmset -a disablesleep"
    local rule
    rule="$(id -un) ALL=(root) NOPASSWD: $pmset 0, $pmset 1"

    if [[ "$DRY_RUN" == "1" ]]; then
        dry "write '$rule' to $LID_AWAKE_SUDOERS (root:wheel 0440, checked with visudo)"
        return 0
    fi

    local tmpfile
    tmpfile="$(mktemp)"
    {
        echo "# Managed by $DOTFILES (make lid-awake-install)."
        echo "# Lets scripts/lid-awake turn system sleep off and on without a password."
        echo "$rule"
    } > "$tmpfile"

    # A sudoers file with a syntax error locks sudo out entirely: check first.
    if ! visudo -cf "$tmpfile" >/dev/null; then
        rm -f "$tmpfile"
        err "Generated sudoers rule failed visudo's check — nothing installed"
        return 1
    fi

    if ! sudo_for "lid-awake: turning system sleep off or on takes root. This writes one sudoers file that lets $(id -un) run 'pmset -a disablesleep 0' and 'pmset -a disablesleep 1' without a password, so 'lid-awake run' can always turn sleep back on. It grants nothing else." \
            install -m 0440 -o root -g wheel "$tmpfile" "$LID_AWAKE_SUDOERS"; then
        rm -f "$tmpfile"
        warn "Skipped: $LID_AWAKE_SUDOERS was not written"
        return 1
    fi
    rm -f "$tmpfile"
    ok "Installed $LID_AWAKE_SUDOERS — lid-awake no longer asks for a password"
}

uninstall_lid_awake() {
    info "Removing the lid-awake sudoers rule..."

    if [[ ! -e "$LID_AWAKE_SUDOERS" ]]; then
        ok "Sudoers rule not installed"
        return 0
    fi

    run sudo_for "Removes the sudoers file that lets $(id -un) turn system sleep off and on without a password." rm -f "$LID_AWAKE_SUDOERS"
    [[ "$DRY_RUN" == "1" ]] || ok "Removed $LID_AWAKE_SUDOERS"
}

# ────────────────────────────── sleep default ──────────────────────────────

# Records that this Mac's owner has chosen, and what. Per machine, so not tracked.
SLEEP_DEFAULT_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/sleep-default"

configure_sleep_default() {
    if [[ "$DRY_RUN" == "1" ]]; then
        dry "ask whether this Mac sleeps normally or stays awake with the lid closed"
        return 0
    fi

    local current=normal answer choice value
    grep -qE 'SleepDisabled[[:space:]]+1' <<<"$(/usr/bin/pmset -g)" && current=awake

    if ! { : </dev/tty; } 2>/dev/null; then
        info "No terminal to ask on: sleep setting left as it is ($current)"
        return 1
    fi
    {
        echo ""
        echo "💤 How should this Mac sleep by default?"
        echo "     1) normal  sleeps when idle or when the lid closes"
        echo "     2) awake   never sleeps, even with the lid closed (hot and"
        echo "                draining in a bag; best for a Mac used as a server)"
        echo "   For one-off jobs, choose normal and use: lid-awake run -- <command>"
    } >/dev/tty
    while :; do
        printf '   1, 2, or Enter to keep the current setting (%s): ' "$current" >/dev/tty
        read -r answer </dev/tty || return 1
        case "$answer" in
            "") choice="$current" ;;
            1|normal) choice=normal ;;
            2|awake) choice=awake ;;
            *) continue ;;
        esac
        break
    done

    if [[ "$choice" != "$current" ]]; then
        value=0; [[ "$choice" == awake ]] && value=1
        sudo_for "Sleep default: this is a system-wide power setting, so changing it takes root." \
            /usr/bin/pmset -a disablesleep "$value" || return 1
    fi
    # Already set by now: this checks it, and clears lid-awake's own bookkeeping.
    if [[ "$choice" == awake ]]; then
        "$DOTFILES/scripts/lid-awake" on || return 1
    else
        "$DOTFILES/scripts/lid-awake" off || return 1
    fi
    mkdir -p "$(dirname "$SLEEP_DEFAULT_FILE")" && echo "$choice" > "$SLEEP_DEFAULT_FILE"
}

# ────────────────────────────── dispatch ──────────────────────────────

usage() {
    echo "Usage: $0 {link|brew|apt|terminfo|unlink|install|freeze|deepfreeze|dock-freeze|sync-install|sync-uninstall|launchd-install|launchd-uninstall|tailscale-restart-install|tailscale-restart-uninstall|lid-awake-install|lid-awake-uninstall|sleep-default|login|rc-check}"
    echo ""
    echo "  link                Bootstrap ~/.zshrc source line"
    echo "  brew                Install Homebrew + Brewfile packages (macOS)"
    echo "  apt                 Install Aptfile packages + Tailscale (Debian/Ubuntu)"
    echo "  terminfo            Install Ghostty terminal definition (macOS/Linux)"
    echo "  unlink              Remove source line from ~/.zshrc"
    echo "  install             Full setup: link + all installers"
    echo "  freeze              Snapshot installed brew packages into Brewfile"
    echo "  deepfreeze          freeze + runtime versions + git config + shell-rc + launchd agents + Dock"
    echo "  dock-freeze         Snapshot this Mac's Dock into dock/layout"
    echo "  sync-install        Install repo-sync launchd agent"
    echo "  sync-uninstall      Uninstall repo-sync launchd agent"
    echo "  launchd-install     Install custom launchd agents captured under launchd/"
    echo "  launchd-uninstall   Uninstall custom launchd agents captured under launchd/"
    echo "  tailscale-restart-install    Allow restarting a stale tailscaled without a password (sudoers rule)"
    echo "  tailscale-restart-uninstall  Remove that sudoers rule"
    echo "  lid-awake-install    Let lid-awake turn sleep off/on without a password (sudoers rule)"
    echo "  lid-awake-uninstall  Remove that sudoers rule"
    echo "  login               Log in to GitHub and Cloudflare, if not logged in yet"
    echo "  sleep-default       Choose again whether this Mac sleeps normally or stays awake"
    echo "  rc-check            List what ~/.zshrc and the other home rc files have that this repo lacks"
    echo ""
    echo "Environment:"
    echo "  DRY_RUN=1  Preview without making changes"
    exit 1
}

# These drive launchd, pmset, the Dock or the Mac's Homebrew. Freezing on Linux
# would also overwrite the Mac's tracked Brewfile.
case "${1:-}" in
    freeze|deepfreeze|dock-freeze|sync-*|launchd-*|tailscale-restart-*|lid-awake-*|sleep-default)
        if [[ "$(uname -s)" != Darwin ]]; then
            err "$1 is macOS only"
            exit 1
        fi
        ;;
esac

case "${1:-}" in
    link)
        bootstrap_zshrc
        ;;
    brew)
        run_installers "00-homebrew.sh" "01-brewfile.sh"
        ;;
    apt)
        run_installers "01-aptfile.sh" "03-tailscale-apt.sh"
        ;;
    terminfo)
        run_installers "00-ghostty-terminfo.sh"
        ;;
    unlink)
        unlink_zshrc
        ;;
    install)
        bootstrap_zshrc
        run_installers
        ;;
    freeze)
        freeze_brewfile
        ;;
    deepfreeze)
        progress_begin 6
        progress_step "Brewfile";             freeze_brewfile
        progress_step "Runtime versions";     freeze_runtime_versions
        progress_step "Git config";           freeze_git_config
        progress_step "Launchd agents";       freeze_launchd_agents
        progress_step "Dock layout";          freeze_dock
        progress_step "Shell rc files";       "$DOTFILES/scripts/deepfreeze-shell.sh"
        progress_end
        ;;
    dock-freeze)
        freeze_dock
        ;;
    sync-install)
        install_sync
        ;;
    sync-uninstall)
        uninstall_sync
        ;;
    launchd-install)
        install_launchd_agents
        ;;
    launchd-uninstall)
        uninstall_launchd_agents
        ;;
    tailscale-restart-install)
        install_tailscale_restart
        ;;
    tailscale-restart-uninstall)
        uninstall_tailscale_restart
        ;;
    lid-awake-install)
        install_lid_awake
        ;;
    lid-awake-uninstall)
        uninstall_lid_awake
        ;;
    login)
        run rm -f "$LOGINS_DECLINED_FILE"
        run_installers "02-gh-login.sh" "19-cloudflare-cli.sh"
        ;;
    sleep-default)
        configure_sleep_default
        ;;
    rc-check)
        "$DOTFILES/scripts/deepfreeze-shell.sh" --check
        ;;
    *)
        usage
        ;;
esac
