DESCRIPTION="~/.npmrc (@concoursetech registry)"

NPMRC_FILE="$HOME/.npmrc"
NPMRC_GITHUB="https://npm.pkg.github.com"

# The registry ~/.npmrc uses for @concoursetech: the last line wins.
_npmrc_registry() {
    sed -n 's/^[[:space:]]*@concoursetech:registry[[:space:]]*=[[:space:]]*//p' "$NPMRC_FILE" 2>/dev/null | tail -1
}
_npmrc_has_github_token() { grep -q '^[[:space:]]*//npm\.pkg\.github\.com/:_authToken' "$NPMRC_FILE" 2>/dev/null; }

# Looks at the settings, not at who wrote them: other tools set this registry up
# too, and npm drops comments when it rewrites the file.
check() {
    case "$(_npmrc_registry)" in
        "") return 1 ;;
        "$NPMRC_GITHUB"*) _npmrc_has_github_token ;;
        *) return 0 ;;   # another registry, with its own login
    esac
}

# pnpm 10 refuses to expand ${VAR} in a *project* .npmrc (that file is committed,
# so a bad registry line could leak the token) but still expands it in the
# user-level one — so the @concoursetech scope auth has to live here.
# NODE_AUTH_TOKEN comes from the secrets/ submodule via .secrets.zsh. Without it
# the line would do harm: pnpm ignores the whole file over one unset variable.
install() {
    if [[ -z "${NODE_AUTH_TOKEN:-}" ]] && ! grep -q '^[[:space:]]*NODE_AUTH_TOKEN=' "$DOTFILES/secrets/.env" 2>/dev/null; then
        INSTALL_SKIPPED=1
        warn "~/.npmrc not changed: NODE_AUTH_TOKEN comes from secrets/, which is not set up here"
        return 0
    fi
    # The file may not end in a newline.
    if [[ -s "$NPMRC_FILE" && -n "$(tail -c 1 "$NPMRC_FILE")" ]]; then echo >> "$NPMRC_FILE"; fi
    [[ -n "$(_npmrc_registry)" ]] || echo "@concoursetech:registry=$NPMRC_GITHUB" >> "$NPMRC_FILE"
    _npmrc_has_github_token || echo '//npm.pkg.github.com/:_authToken=${NODE_AUTH_TOKEN}' >> "$NPMRC_FILE"
    chmod 600 "$NPMRC_FILE"
}
