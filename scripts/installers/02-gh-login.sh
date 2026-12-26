DESCRIPTION="GitHub login"
REQUIRED_COMMANDS="gh git"

# Runs after gh is installed (Brewfile or Aptfile) and before the private
# secrets/ submodule, which needs git to be able to log in to GitHub.

# `gh auth token` only looks at what is stored: unlike `gh auth status` it needs
# no network, so being offline does not look like being logged out.
_gh_logged_in() { gh auth token --hostname github.com &>/dev/null; }

# Being logged in to gh does not mean git can use it. Any credential helper that
# has an answer for github.com will do; it need not be gh's.
_git_has_github_login() {
    local answer
    answer="$(printf 'protocol=https\nhost=github.com\n\n' \
        | GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=true SSH_ASKPASS=true GCM_INTERACTIVE=never \
            git credential fill 2>/dev/null)" || return 1
    [[ "$answer" == *$'\npassword='?* ]]
}

check() {
    if _gh_logged_in; then _git_has_github_login; else login_declined github; fi
}

# Shows a one-time code to enter at github.com/login/device. It opens a browser
# when there is one; over ssh, open that page on any other device.
_gh_login() { gh auth login --hostname github.com --git-protocol https --web; }

install() {
    if ! _gh_logged_in; then
        offer_login github GitHub \
            "Lets git and gh reach your private repositories, starting with the secrets submodule this setup uses." \
            _gh_login || return 0
    fi
    _git_has_github_login || gh auth setup-git --hostname github.com
}
