#!/data/data/com.termux/files/usr/bin/bash

# =============================================================================
# Google AI Studio APP Builder
# scripts/install_dependencies.sh
#
# Install ONLY the Termux packages that are actually required by this toolkit
# and are NOT already installed and working. Never reinstalls valid packages,
# never removes anything, never touches user data. Uses Termux-compatible
# package names and commands (pkg / apt-get on Termux).
#
# Usage:
#   bash scripts/install_dependencies.sh [--dry-run] [--no-update] [--quiet]
#
# Exit code: 0 all required packages present afterwards, 1 otherwise.
# =============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "$SCRIPT_DIR/lib/common.sh"

DRY_RUN=0
NO_UPDATE=0
QUIET=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --no-update) NO_UPDATE=1 ;;
        --quiet) QUIET=1 ;;
        *) ;;
    esac
    shift
done

say() { [[ "$QUIET" == "1" ]] || printf '%s\n' "$*"; }

# -----------------------------------------------------------------------------
# Which package manager?
# -----------------------------------------------------------------------------
PKG_MGR=""
if have_cmd pkg; then PKG_MGR="pkg"
elif have_cmd apt-get; then PKG_MGR="apt-get"
fi

pkg_installed() { # package name
    local p="$1"
    if have_cmd dpkg-query; then
        dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed" && return 0
    elif have_cmd dpkg; then
        dpkg -s "$p" 2>/dev/null | grep -q "Status: install ok installed" && return 0
    fi
    return 1
}

# -----------------------------------------------------------------------------
# Package table. Termux names. cmd = a working command that satisfies it
# (empty = no direct command check; rely on package database).
# Format: "pkg|cmd"
# -----------------------------------------------------------------------------
required_packages() {
    local pkgs=(
        "bash|bash"
        "coreutils|cp"
        "findutils|find"
        "grep|grep"
        "sed|sed"
        "gawk|awk"
        "tar|tar"
        "unzip|unzip"
        "zip|zip"
        "curl|curl"
        "wget|wget"
        "git|git"
        "python|python3"
        "ca-certificates|"
    )
    printf '%s\n' "${pkgs[@]}"
}

# Additional packages for building/signing Android apps (still only if missing).
android_packages() {
    local pkgs=(
        "openjdk-17|"        # handled specially below (java/java->javac check)
        "gradle|gradle"
        "aapt2|aapt2"
        "apksigner|apksigner"
        "d8|d8"
    )
    printf '%s\n' "${pkgs[@]}"
}

# curl OR wget is sufficient; don't force both. Handle separately.
satisfied() { # pkg cmd
    local pkg="$1" cmd="$2"
    # If a working command is present, it is satisfied regardless of pkg db.
    if [[ -n "$cmd" ]] && have_cmd "$cmd"; then return 0; fi
    # Python on Termux: 'python' package provides python3.
    if [[ "$pkg" == "python" ]]; then have_cmd python3 && return 0; fi
    if [[ "$pkg" == "python" ]]; then pkg_installed python && return 0; fi
    pkg_installed "$pkg"
}

compute_missing() {
    local pkg cmd
    while IFS='|' read -r pkg cmd; do
        [[ -n "$pkg" ]] || continue

        case "$pkg" in
            # curl OR wget is enough; neither -> both are listed for install.
            curl) if have_cmd curl || have_cmd wget; then continue; fi
                  printf '%s\n' curl; continue ;;
            wget) if have_cmd wget || have_cmd curl; then continue; fi
                  printf '%s\n' wget; continue ;;

            # Java: a working JDK 17+ satisfies; otherwise install openjdk-17.
            openjdk-17)
                if have_cmd javac && have_cmd java && [[ "$(java_major)" -ge 17 ]]; then continue; fi
                if have_cmd javac && have_cmd java && pkg_installed openjdk-17; then continue; fi
                if have_cmd javac && have_cmd java && pkg_installed openjdk-21; then continue; fi
                printf '%s\n' openjdk-17; continue ;;

            # Gradle: a working system gradle satisfies (wrapper still wins at build).
            gradle)
                if have_cmd gradle; then continue; fi
                printf '%s\n' gradle; continue ;;
        esac

        if satisfied "$pkg" "$cmd"; then continue; fi
        printf '%s\n' "$pkg"
    done
}

# -----------------------------------------------------------------------------
main() {
    ensure_state_dir

    if ! is_termux; then
        say "[WARN] Not running inside Termux; automatic package installation"
        say "       via pkg is unavailable. Required tools must already be present."
    fi

    local all missing=()
    all="$( { required_packages; android_packages; } )"

    while IFS= read -r p; do
        [[ -n "$p" ]] && missing+=("$p")
    done < <(printf '%s\n' "$all" | compute_missing)

    # De-duplicate.
    local uniq=() seen=""
    local p
    for p in "${missing[@]}"; do
        [[ -n "$p" ]] || continue
        case " $seen " in *" $p "*) continue;; esac
        seen="$seen $p"; uniq+=("$p")
    done
    missing=("${uniq[@]}")

    if [[ "${#missing[@]}" -eq 0 ]]; then
        log_ok "All required Termux packages are already installed; nothing to install."
        return 0
    fi

    log_install "Missing packages: ${missing[*]}"

    if [[ "$DRY_RUN" == "1" ]]; then
        say "(dry-run) would install: ${missing[*]}"
        return 0
    fi

    if [[ -z "$PKG_MGR" ]]; then
        fail_with_help "No Termux package manager found" \
            "Neither pkg nor apt-get is available." \
            "Run inside Termux, or install the missing packages manually: ${missing[*]}"
        return 1
    fi

    # --- package repository refresh (retry; handle mirror errors) ----------
    if [[ "$NO_UPDATE" != "1" ]]; then
        local attempt=1
        while [[ $attempt -le 2 ]]; do
            log_info "Refreshing package repositories (attempt $attempt/2)..."
            if [[ "$PKG_MGR" == "pkg" ]]; then
                pkg update -y && break
            else
                apt-get update && break
            fi
            log_warn "Package repository refresh failed."
            attempt=$((attempt + 1))
            sleep 2 2>/dev/null || true
        done
        if [[ $attempt -gt 2 ]]; then
            log_warn "Could not refresh package repositories (mirror may be down)."
            say "  Try: pkg update            # retry"
            say "  Try: termux-change-repo    # pick a working mirror"
            say "  Check your network connection, then re-run: bash setup.sh"
            say "  See: ${PREFIX:-/data/data/com.termux/files/usr}/etc/apt/sources.list"
            # Continue anyway: packages may still install from cached lists.
        fi
    fi

    # --- install only missing packages ------------------------------------
    log_install "Installing missing packages..."
    local ok=1 attempt=1
    while [[ $attempt -le 2 ]]; do
        if [[ "$PKG_MGR" == "pkg" ]]; then
            pkg install -y "${missing[@]}" && { ok=0; break; }
        else
            apt-get install -y "${missing[@]}" && { ok=0; break; }
        fi
        log_warn "Install attempt $attempt/2 failed."
        attempt=$((attempt + 1))
        sleep 2 2>/dev/null || true
    done

    if [[ "$ok" != "0" ]]; then
        fail_with_help "Package installation failed" \
            "A package mirror may be down, network interrupted, or disk full." \
            "Run 'pkg update' then 'bash setup.sh' again. Or 'termux-change-repo' to switch mirror. Nothing was removed."
        return 1
    fi

    # --- verify each installation before continuing -----------------------
    log_verify "Verifying installed packages..."
    local still=()
    while IFS= read -r p; do
        [[ -n "$p" ]] && still+=("$p")
    done < <(printf '%s\n' "$all" | compute_missing)

    local uniq2=() seen2="" q
    for q in "${still[@]}"; do
        [[ -n "$q" ]] || continue
        case " $seen2 " in *" $q "*) continue;; esac
        seen2="$seen2 $q"; uniq2+=("$q")
    done
    still=("${uniq2[@]}")

    if [[ "${#still[@]}" -ne 0 ]]; then
        fail_with_help "Packages still missing after install: ${still[*]}" \
            "Installation completed but verification failed." \
            "Re-run 'bash setup.sh' to repair. Check output above for pkg errors."
        return 1
    fi

    log_ok "All required Termux packages are installed."
    return 0
}

main "$@"
