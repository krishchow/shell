# shell

Central dotfiles and shell environment for macOS and Linux.

Bootstraps zsh, Homebrew, runtime managers (nvm, pyenv), CLI tools, launchd agents, and per-project automation hooks for git repos under `~/projects`.

## Quick start

```sh
make install   # Link ~/.zshrc + run installers supported on this machine
```

Preview before making changes:

```sh
make dry-run
```

## Checking a machine

```sh
make check
```

`make check` starts a new interactive zsh that loads only this repo's `.zshrc`,
from an empty environment, and checks what that shell ends up with:

- `.zshrc` loads with exit status 0 and prints nothing to stderr, and `~/.zshrc` sources it
- `scripts/` is on `PATH`, and the commands the Brewfile (macOS) or Aptfile (Linux) lists resolve
- direnv's hook and the `chpwd` hooks are registered
- nvm is loaded and `node` resolves
- `git`, `brew` and `tailscale` run their command hooks, where the machine has them

Your own `~/.zshrc`, `~/.zprofile` and current environment are left out, so a
line that exists only on one machine cannot hide a gap in the repo. It changes
nothing, and exits 1 with a list of what failed.

## Checking a change

The checks for a change run on your own machine, not on hosted runners.

```sh
make lint            # syntax checks, shellcheck and a dry run: seconds
make verify          # lint, then the real install and `make check` on a blank Debian 13 in local Docker: minutes
make verify REPORT=1 # the same, and record the result on the pull request
```

`make verify` tests your uncommitted changes too. It clones the repo into a
throwaway container without the private `secrets/` submodule, as a machine
nobody has logged in on would have it. It needs Docker; `make lint` does not.

`REPORT=1` posts a commit status named `shell/verify` (`shell/lint` for
`make lint`) on the current commit: pending, then success or failure. It needs
a clean checkout whose commit is pushed, so the status describes exactly what
GitHub has.

GitHub Actions stays idle when a pull request is opened, updated or merged. To
request one hosted run for a pull request's current revision, add the `run-ci`
label; for a later commit, remove it and add it again. **Run workflow** in the
Actions tab runs it for any branch. The hosted run does the same two things: the
Debian install and check, and the lint on macOS.

## What's included

- **zsh bootstrap** — single source line in `~/.zshrc` wiring up env, path, aliases, and hooks
- **Homebrew + Brewfile** — formulas, casks, and npm packages (macOS)
- **Aptfile** — the packages Debian and Ubuntu get instead, with `sudo apt-get`
- **Installers** — idempotent setup for tools brew doesn't cover (nvm, Maestro, git-lfs)
- **chpwd hooks** — auto-link per-repo `.git/info/exclude` files and symlink `.agents/skills` ↔ `.claude/skills` on `cd` (one set of skill files for every harness)
- **Command hooks** — scripts under `hooks/` that run before or after a command (`scripts/with-hooks`). `git init` gets a default `.gitignore`; `brew` and `tailscale` keep the tailscale daemon on the same version as its CLI
- **repo-sync** — launchd agent that fetches all repos under `~/projects` hourly
- **rc drift check** — reports anything in `~/.zshrc` and the other home rc files that this repo does not have, since a new machine would lack it

## Common tasks

| Task | Command |
|------|---------|
| Configure git identity | `git-configure.sh` (local) or `git-configure.sh --global` |
| Add a git exclude pattern | `edit-git-exclude` |
| Link / migrate agent skills dir | `agent-sync-init` (`agent-sync-status` to check) |
| Alias `main` → `master` everywhere | `alias_main_to_master.sh` |
| Install repo-sync agent | `make sync-install` |
| Check that a new shell is set up | `make check` |
| Check a change before merging it | `make verify` (`REPORT=1` records it on the pull request) |
| Save the current Dock so `make install` reproduces it | `make dock-freeze` |
| Show a progress line while a slow command runs | `progress run "label" -- <command>` (`progress demo` to see it) |
| Change the default `.gitignore` for new repos | edit `git/gitignore.default` |
| Add a hook before/after a command | drop an executable in `hooks/<command>/<before\|after>[-<subcommand>]/` |
| Restart tailscaled now | `tailscale-restart` |
| Keep the Mac awake, lid closed, while a command runs | `lid-awake run -- <command>` |
| Turn that on, off, or check it | `lid-awake on`, `lid-awake off`, `lid-awake status` |
| Let `lid-awake` work without a password | `make lid-awake-install` |
| Log in to GitHub and Cloudflare (`make install` offers this once) | `make login` |
| Choose again how this Mac sleeps by default (`make install` asks once) | `make sleep-default` |
| See what `~/.zshrc` has that this repo lacks | `make rc-check` (a new shell says so once when that changes) |
| Keep a line in `~/.zshrc` on purpose | add a piece of its text to `.rcignore` |
| Add a new dependency | See `make help` or `.agents/skills/add-installer/SKILL.md` |

## Names for your machines

- **On the same network:** `<hostname>.local`, through mDNS. Macs have it built
  in; the Aptfile adds it to Linux (`avahi-daemon`, `libnss-mdns`).
- **Anywhere on your tailnet:** `<hostname>`, through Tailscale's MagicDNS, after
  `sudo tailscale up`. mDNS does not cross a tailnet.
- **On your own domain:** `<hostname>.<your domain>`, through public Cloudflare
  records that `tailnet-dns` keeps in step with the tailnet. After
  `make login`, try `tailnet-dns plan <domain>`, then `tailnet-dns install <domain>`
  on one always-on machine.

To accept ssh over the tailnet on a Mac or Linux machine, run `sudo tailscale up
--ssh` when joining, or `sudo tailscale set --ssh` later. Access follows your
tailnet's ssh rules, with no keys to copy, and a Mac does not need the Remote
Login setting. On a Mac it needs the Homebrew `tailscale`, not the Tailscale app.

Both use the machine's hostname. To pick a readable one:
`sudo hostnamectl set-hostname <name>` (on a Mac, System Settings › General ›
Sharing › Local hostname).

## Linux (Debian and Ubuntu)

`make install` installs the packages in `Aptfile` with `sudo apt-get` instead of
using Homebrew, then Tailscale from its own apt repository. `make apt` does just
that part. On a bare machine, `sudo apt install git` to clone this repo, then
run `bash scripts/bootstrap.sh install`. Run `chsh -s /usr/bin/zsh` once to make
zsh the login shell.

Not in Debian, so not installed: `actionlint`, `packer`, `pnpm`, `tfenv`, `uv`
and the Brewfile's other extras. Steps that need a missing tool skip with a
message, and the summary at the end lists them. Freezing, launchd agents, the
Dock and the sleep tools are macOS only.

## Tailscale sessions

Run `tailscale status` in a fresh interactive zsh. Use ↑/↓ or j/k to choose
a saved profile or log in to another tailnet. Enter confirms and runs your
command. Press q or Esc to cancel. Use `tailscale switch` to reopen the menu,
or `tailscale switch <id>` to choose directly.

Each shell remembers its choice. Switching affects the whole Mac and can
interrupt existing connections. If the active profile changes elsewhere,
the next interactive command asks again. Closing the shell leaves the Mac
on its current profile. Scripts and commands with redirected stdin or stderr
skip the picker. Use `command tailscale` to bypass the wrapper explicitly.

## Ghostty terminal support

`make install` preconfigures the machine running it to recognize `xterm-ghostty`.
The installer compiles the bundled Ghostty 1.3.1 definition into `~/.terminfo`
when the terminal definition is missing. Ghostty itself does not need to be
installed on that machine, and no network download or sudo is needed.

To install just the terminal definition on a Linux SSH host, run **on that host**:

```sh
cd ~/projects/shell
make terminfo
```

Both `make install` and `make terminfo` support `DRY_RUN=1`. If `make` is not
installed, use `bash scripts/bootstrap.sh install` for full setup, or
`bash scripts/bootstrap.sh terminfo` for just terminal support.

The installer requires `tic` and `infocmp` (`ncurses-bin` on Debian), skips an
existing usable definition, and is safe to repeat. Reconnect SSH or run
`exec zsh` after installing it.

The tracked source is `terminfo/xterm-ghostty.terminfo`, with its upstream MIT
license beside it. To refresh it from an installed Ghostty release, export with
`infocmp -x xterm-ghostty` and update the version in the source header.
See [Ghostty's terminfo guidance](https://ghostty.org/docs/help/terminfo).
