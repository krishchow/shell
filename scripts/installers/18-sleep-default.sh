DESCRIPTION="sleep default"
PLATFORMS="Darwin"

# Asks once per Mac whether it should sleep normally or stay awake with the lid
# closed, then leaves the setting alone: later installs must not undo a
# `lid-awake on`, or cut short a `lid-awake run`. `make sleep-default` asks again.
check() {
    [[ -f "$SLEEP_DEFAULT_FILE" ]]
}

install() {
    configure_sleep_default && return 0
    INSTALL_SKIPPED=1
    warn "sleep default not set — re-run make install, or make sleep-default"
}
