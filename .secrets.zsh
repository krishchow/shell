if [[ -z "${DOTFILES:-}" ]]; then
    DOTFILES="$HOME/projects/shell"
fi

# secrets/ is a private submodule, absent or
# empty on machines without access. secrets/.env holds plain KEY=VALUE pairs;
# generate-secrets-env.sh turns it into secrets/secrets.sh (gitignored,
# properly quoted `export` lines) which we source here.
if [[ -f "$DOTFILES/secrets/.env" ]]; then
    "$DOTFILES/scripts/generate-secrets-env.sh"
    if [[ -f "$DOTFILES/secrets/secrets.sh" ]]; then
        source "$DOTFILES/secrets/secrets.sh"
    fi
fi

# The App Store Connect private key is copied to each Mac by hand, never kept in
# git. Its file name holds the key ID, which comes from secrets/.env.
if [[ -n "${ASC_KEY_ID:-}" && -f "$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8" ]]; then
    export ASC_PRIVATE_KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
fi

# The localbrowser gateway makes its own token on each Mac, in its checkout's .env. Agents' MCP
# settings name this variable instead of holding the token.
if [[ -f "$HOME/projects/localbrowser-lab/.env" ]]; then
    export LOCALBROWSER_TOKEN="$(sed -n 's/^CALLER_TOKEN=//p' "$HOME/projects/localbrowser-lab/.env")"
fi
