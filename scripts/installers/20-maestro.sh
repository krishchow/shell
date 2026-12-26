DESCRIPTION="Maestro"
REQUIRED_COMMANDS="java unzip"
check() { command -v maestro &>/dev/null || [[ -x "$HOME/.maestro/bin/maestro" ]]; }
install() { curl -fsSL "https://get.maestro.mobile.dev" | bash; }
