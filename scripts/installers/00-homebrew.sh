DESCRIPTION="Homebrew"
PLATFORMS="Darwin"
check() { brew_on_path; }
install() { /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"; }
