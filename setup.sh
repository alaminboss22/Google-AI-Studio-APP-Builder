#!/data/data/com.termux/files/usr/bin/bash

# =============================================================================
# GOOGLE AI STUDIO APP BUILDER
# setup.sh — Automatic First-Time Setup controller
#
# RECONSTRUCTED root-level controller. The original root-level setup.sh was
# not recoverable from backups or Git history; this file re-assembles the
# EXISTING, already-committed modular setup system WITHOUT inventing new
# functionality and WITHOUT replacing or modifying any existing module.
#
# Beginner-friendly, idempotent, safe. Freshly installed Termux -> ready to
# build Android apps before the main menu. Nothing existing is deleted,
# renamed, or overwritten; user Android projects, signing keys, keystores,
# and Android SDKs are never touched; no secrets are read or shown.
# No destructive cleanup is performed.
#
#   bash setup.sh                 Full automatic setup (or repair incomplete)
#   bash setup.sh --auto          Quiet check first; full setup if not ready
#   bash setup.sh --repair        Re-verify and reinstall ONLY what is missing
#   bash setup.sh --quick         Verify only; change nothing
#   bash setup.sh --check-only    Detect only; change nothing
#   bash setup.sh --project DIR   Also satisfy an Android project's SDK needs
#   bash setup.sh --non-interactive
#   bash setup.sh --no-pkg        Skip Termux package installation
#   bash setup.sh --no-sdk        Skip Android SDK setup
#
# First-time setup MUST complete successfully before the main menu appears.
# Setup is resumed/repaired automatically after an interrupted previous run.
# Never reports success unless verification actually passes.
#
# This script only ORCHESTRATES existing modules; it implements no new
# feature that is not already provided by scripts/*.
# =============================================================================

set -u

# -----------------------------------------------------------------------------
# Resolve project directory safely. Works when called as `bash setup.sh`,
# `./setup.sh`, `bash /abs/path/setup.sh`, or via a symlinked launcher,
# from any working directory. Does NOT rely on $PWD.
# -----------------------------------------------------------------------------
_SOURCE="${BASH_SOURCE[0]}"
# Follow a chain of symlinks portably (readlink -f where available).
if command -v readlink >/dev/null 2>&1; then
    _resolved="$(readlink -f "$_SOURCE" 2>/dev/null || printf '%s' "$_SOURCE")"
else
    _resolved="$_SOURCE"
fi
case "$_resolved" in
    */*) _self_dir="${_resolved%/*}" ;;
    *)   _self_dir="." ;;
esac
PROJECT_DIR="$(cd "$_self_dir" 2>/dev/null && pwd)"
[[ -n "$PROJECT_DIR" ]] || PROJECT_DIR="$(pwd)"
SCRIPTS="$PROJECT_DIR/scripts"

# -----------------------------------------------------------------------------
# Required shared library must exist BEFORE sourcing. Clear error otherwise.
# -----------------------------------------------------------------------------
if [[ ! -f "$SCRIPTS/lib/common.sh" ]]; then
    printf '[ERROR] What failed: missing shared library\n' >&2
    printf '         Why: %s does not exist.\n' "$SCRIPTS/lib/common.sh" >&2
    printf '         Next: restore scripts/lib/common.sh (git checkout / re-clone); do not rewrite it.\n' >&2
    exit 1
fi
# shellcheck disable=SC1091
. "$SCRIPTS/lib/common.sh"

# -----------------------------------------------------------------------------
# Required existing modules. Reused, never reimplemented. Clear error if absent.
# -----------------------------------------------------------------------------
REQUIRED_MODULES=(
    "scripts/check_environment.sh"
    "scripts/install_dependencies.sh"
    "scripts/setup_android_sdk.sh"
    "scripts/verify_environment.sh"
)

require_modules() {
    local missing=0 rel
    for rel in "${REQUIRED_MODULES[@]}"; do
        if [[ ! -f "$PROJECT_DIR/$rel" ]]; then
            fail_with_help "Missing setup module: $rel" \
                "The existing modular setup system is incomplete." \
                "Restore $PROJECT_DIR/$rel (git checkout / re-clone). No invented replacement is created." || true
            missing=1
        fi
    done
    [[ "$missing" -eq 0 ]]
}

# -----------------------------------------------------------------------------
# Args
# -----------------------------------------------------------------------------
MODE="auto-full"        # default full automatic
QUIET=0
NO_PKG=0
NO_SDK=0
NONINTERACTIVE=0
PROJECT_ARG=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --auto) MODE="auto" ;;
        --full) MODE="full" ;;
        --repair) MODE="repair" ;;
        --quick) MODE="quick" ;;
        --check-only) MODE="check-only" ;;
        --project) PROJECT_ARG="${2:-}"; shift ;;
        --project=*) PROJECT_ARG="${1#*=}" ;;
        --non-interactive) NONINTERACTIVE=1 ;;
        --no-pkg) NO_PKG=1 ;;
        --no-sdk) NO_SDK=1 ;;
        --quiet) QUIET=1 ;;
        -h|--help) sed -n '1,42p' "$0"; exit 0 ;;
        *) ;;   # unknown flags ignored; forward-compatible, not fatal
    esac
    shift
done

# env overrides (documented in README; never secrets)
[[ "${GAI_AB_SKIP_PKG:-0}" == "1" ]] && NO_PKG=1
[[ "${GAI_AB_SKIP_SDK:-0}" == "1" ]] && NO_SDK=1

say() { [[ "$QUIET" == "1" ]] || printf '%s\n' "$*"; }

# -----------------------------------------------------------------------------
# Interruption safety: never claim success; record resumable state; change
# nothing destructively. State is toolkit-owned under $GAI_AB_STATE_DIR.
# -----------------------------------------------------------------------------
_on_interrupt() {
    log_warn "Setup interrupted. No data was removed."
    state_set "SETUP_COMPLETED" "0" 2>/dev/null || true
    state_set "LAST_RUN" "$(_gai_ts)" 2>/dev/null || true
    log_warn "Re-run to resume safely: bash setup.sh   (or bash setup.sh --repair)"
    exit 130
}
trap '_on_interrupt' INT TERM

# -----------------------------------------------------------------------------
# Helpers (reuse existing modules; no duplication of their logic)
# -----------------------------------------------------------------------------

quick_verify() { bash "$SCRIPTS/verify_environment.sh" --quiet; }

print_retry_help() {
    echo >&2
    log_error "Setup did NOT complete. Main menu is disabled until verification passes."
    cat >&2 <<EOF

Next steps for a beginner:
  1. Read the [ERROR] messages above (what failed, why, what to do).
  2. Check your internet connection.
  3. Make sure you have enough free storage (see 'df -h' / run termux-setup-storage).
  4. If a package mirror failed: run 'pkg update' or 'termux-change-repo', then retry.
  5. Re-run to resume/repair safely (nothing was deleted):
         bash setup.sh
     or use menu option [7] Install / Repair Dependencies, or run:
         bash "$PROJECT_DIR/setup.sh" --repair
EOF
}

# -----------------------------------------------------------------------------
main() {
    ensure_state_dir

    # ---------- required modules present ----------------------------------
    if ! require_modules; then
        print_retry_help; return 1
    fi

    # ---------- check-only mode ------------------------------------------
    if [[ "$MODE" == "check-only" ]]; then
        log_info "Checking Termux environment..."
        bash "$SCRIPTS/check_environment.sh"
        return $?
    fi

    # ---------- quick verify mode ----------------------------------------
    if [[ "$MODE" == "quick" ]]; then
        log_verify "Checking APK build environment..."
        if quick_verify; then return 0; else return 1; fi
    fi

    # ---------- later-launch fast path (--auto) --------------------------
    if [[ "$MODE" == "auto" ]]; then
        if [[ "$(state_get SETUP_COMPLETED 0)" == "1" \
              && "$(state_get SETUP_VERSION '')" == "$GAI_AB_SETUP_VERSION" ]]; then
            load_generated_env
            if quick_verify; then
                say "[OK] Environment ready."
                return 0
            fi
            log_warn "Previously completed setup no longer verifies; repairing..."
        fi
        # fall through to full setup
    fi

    # ---------- first-time vs incomplete detection -----------------------
    local first_time=1
    if [[ -f "$GAI_AB_STATE_FILE" ]]; then
        first_time=0
        if [[ "$(state_get SETUP_COMPLETED 0)" != "1" ]]; then
            log_warn "Incomplete previous setup detected; resuming and repairing safely."
        fi
    fi

    if [[ "$MODE" == "repair" ]]; then
        log_info "Repair mode: re-verifying and reinstalling only what is missing."
        state_set "SETUP_COMPLETED" "0"
    fi

    if [[ "$first_time" == "1" ]]; then
        log_info "First-time installation detected."
    fi

    state_set "FIRST_RUN" "$(state_get FIRST_RUN "$(_gai_ts)")"
    state_set "SETUP_VERSION" "$GAI_AB_SETUP_VERSION"
    state_set "SETUP_COMPLETED" "0"
    state_set "LAST_RUN" "$(_gai_ts)"

    # ---------- banner ----------------------------------------------------
    say ""
    log_info "Checking Termux environment..."
    if is_termux; then
        say "  Termux detected at $(termux_prefix)"
    else
        log_warn "Not running inside Termux; will verify tools without pkg install."
    fi

    # ---------- storage check before large downloads ---------------------
    local avail; avail="$(free_kb "$GAI_AB_STATE_DIR")"
    if ! storage_ok "$GAI_AB_STATE_DIR" "$GAI_AB_MIN_FREE_KB"; then
        fail_with_help "Not enough free storage" \
            "Available: ${avail:-unknown} KiB; need >= $GAI_AB_MIN_FREE_KB KiB for Android SDK + Gradle." \
            "Free up space, run termux-setup-storage, then re-run bash setup.sh."
        print_retry_help; return 1
    fi
    say "  Free storage: ${avail:-unknown} KiB"

    # ---------- network check --------------------------------------------
    log_info "Checking network connectivity..."
    if ! network_ok; then
        fail_with_help "No network connectivity" \
            "Cannot reach package mirrors or Google's SDK repository." \
            "Check Wi-Fi/mobile data, run 'pkg update', retry. If everything is already installed, use bash setup.sh --quick."
        print_retry_help; return 1
    fi

    # ---------- STEP 1: Termux packages (existing install_dependencies) --
    if [[ "$NO_PKG" == "1" ]]; then
        log_warn "Skipping package installation (--no-pkg / GAI_AB_SKIP_PKG)."
    else
        log_install "Checking required Termux packages..."
        if ! bash "$SCRIPTS/install_dependencies.sh"; then
            print_retry_help; return 1
        fi
        state_set "STEP_PACKAGES" "done"
    fi
    load_generated_env

    # ---------- STEP 2: Android SDK (existing setup_android_sdk) ---------
    if [[ "$NO_SDK" == "1" ]]; then
        log_warn "Skipping Android SDK setup (--no-sdk / GAI_AB_SKIP_SDK)."
    else
        log_info "Checking Android SDK..."
        local sdk_args=()
        [[ -n "$PROJECT_ARG" ]] && sdk_args+=(--project "$PROJECT_ARG")
        if ! bash "$SCRIPTS/setup_android_sdk.sh" "${sdk_args[@]}"; then
            print_retry_help; return 1
        fi
        state_set "STEP_SDK" "done"
    fi
    load_generated_env

    # ---------- STEP 3: verify complete environment (existing module) ---
    say ""
    log_verify "Checking APK build environment..."
    if ! bash "$SCRIPTS/verify_environment.sh"; then
        print_retry_help; return 1
    fi
    state_set "STEP_VERIFY" "done"

    # ---------- success ---------------------------------------------------
    state_set "SETUP_COMPLETED" "1"
    state_set "COMPLETED_AT" "$(_gai_ts)"
    state_set "LAST_RUN" "$(_gai_ts)"

    say ""
    log_ok "Setup completed successfully."
    say "  Environment file (no secrets): $GAI_AB_ENV_FILE"
    say "  State file: $GAI_AB_STATE_FILE"
    say "  Launch the toolkit:  bash \"$PROJECT_DIR/nova\""
    return 0
}

if main "$@"; then
    exit 0
else
    exit 1
fi
