DESCRIPTION="Aptfile packages"
PLATFORMS="Linux"
REQUIRED_COMMANDS="apt-get dpkg-query"

# The packages in Aptfile that are not installed, one per line.
_apt_missing() {
    local package
    while read -r package; do
        [[ "$(dpkg-query -W -f '${db:Status-Status}' "$package" 2>/dev/null)" == installed ]] \
            || echo "$package"
    done < <(sed 's/#.*//' "$DOTFILES/Aptfile" | awk 'NF { print $1 }')
}

check() { [[ -z "$(_apt_missing)" ]]; }

# Non-fatal: without sudo the rest of the setup is still worth having.
install() {
    local package
    local -a wanted=()
    if ! sudo_for "Aptfile: refreshes the package lists, so the packages this setup uses can be installed with apt." \
            apt-get update -q; then
        warn "Package lists not refreshed — trying with the ones already here"
    fi
    # One unknown name makes apt-get refuse the whole list, so drop those.
    for package in $(_apt_missing); do
        if apt-cache show "$package" >/dev/null 2>&1; then
            wanted+=("$package")
        else
            warn "$package is not packaged for this release — skipping it"
        fi
    done
    (( ${#wanted[@]} )) || return 0
    sudo_for "Aptfile: installs the packages listed in the Aptfile that are missing here." \
        env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=60 install -y -q --no-install-recommends "${wanted[@]}" \
        || { INSTALL_SKIPPED=1; warn "Aptfile packages not installed — re-run make install, or make apt"; }
}
