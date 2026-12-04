#!/data/data/com.termux/files/usr/bin/bash

# =============================================================================
# Google AI Studio APP Builder
# scripts/check_environment.sh
#
# DETECT installed dependencies. Non-destructive. Never installs anything.
# Never prints secrets, keystore data, or passwords.
#
# Usage:
#   bash scripts/check_environment.sh [--machine] [--quiet]
#
# Output:
#   human-readable table (default) or `KEY=ok|missing` lines (--machine)
# Exit code:
#   0  every REQUIRED dependency is present and working
#   1  one or more required dependencies are missing
# =============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "$SCRIPT_DIR/lib/common.sh"

MACHINE=0
QUIET=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --machine) MACHINE=1 ;;
        --quiet)   QUIET=1 ;;
        *) ;;
    esac
    shift
done

load_generated_env

REQ_MISSING=0
REQ_TOTAL=0
OPT_MISSING=0

emit() { # name status required detail
    local name="$1" status="$2" req="$3" detail="${4:-}"
    local key
    key="$(printf '%s' "$name" | tr ' ' '_' | tr '[:lower:]' '[:upper:]')"
    if [[ "$status" == "ok" ]]; then
        if [[ "$MACHINE" == "1" ]]; then printf '%s=ok\n' "$key";
        elif [[ "$QUIET" != "1" ]]; then log_ok "$name${detail:+ — $detail}"; fi
    else
        if [[ "$req" == "required" ]]; then REQ_MISSING=$((REQ_MISSING+1)); else OPT_MISSING=$((OPT_MISSING+1)); fi
        if [[ "$MACHINE" == "1" ]]; then printf '%s=missing\n' "$key";
        elif [[ "$QUIET" != "1" ]]; then
            if [[ "$req" == "required" ]]; then log_error "$name missing${detail:+ — $detail}";
            else log_warn "$name not found${detail:+ — $detail} (optional)"; fi
        fi
    fi
    if [[ "$req" == "required" ]]; then REQ_TOTAL=$((REQ_TOTAL+1)); fi
}

check_cmd() { # name cmd required
    local name="$1" cmd="$2" req="${3:-required}" detail="${4:-}"
    if have_cmd "$cmd"; then
        emit "$name" ok "$req" "$(command -v "$cmd")"
    else
        emit "$name" missing "$req" "$detail"
    fi
}

[[ "$QUIET" != "1" && "$MACHINE" != "1" ]] && log_info "Checking Termux environment..."

# --- Termux ---------------------------------------------------------------
if is_termux; then emit "Termux" ok optional "$(termux_prefix)"; else emit "Termux" missing optional "not running under Termux"; fi

# --- Core CLI tools (actually required by this toolkit) -------------------
check_cmd "Bash" bash required
check_cmd "coreutils (cp/mv/ls)" cp required
check_cmd "findutils (find)" find required
check_cmd "grep" grep required
check_cmd "sed" sed required
check_cmd "awk" awk required
check_cmd "tar" tar required
check_cmd "unzip" unzip required
check_cmd "zip" zip required
check_cmd "curl" curl optional "wget can be used instead"
check_cmd "wget" wget optional "curl can be used instead"
# at least one downloader required
if have_cmd curl || have_cmd wget; then :; else emit "curl or wget" missing required; fi
check_cmd "git" git required
check_cmd "python3 (safe ZIP extraction)" python3 required

# --- Java -----------------------------------------------------------------
if java_works; then
    [[ "$QUIET" != "1" && "$MACHINE" != "1" ]] && log_info "Java is already installed."
    emit "Java" ok required "$(java -version 2>&1 | head -n 1)"
else
    emit "Java" missing required "install a JDK (Termux: pkg install openjdk-17)"
fi
if have_cmd javac && javac -version >/dev/null 2>&1; then
    emit "javac" ok required "$(javac -version 2>&1 | head -n 1)"
else
    emit "javac" missing required "a full JDK (not just JRE) is required"
fi
check_cmd "keytool" keytool required

JH="$(detect_java_home)"
if [[ -n "$JH" ]]; then emit "JAVA_HOME" ok optional "$JH"; else emit "JAVA_HOME" missing optional "will be set by setup"; fi

# --- Gradle ---------------------------------------------------------------
if have_cmd gradle && gradle -version >/dev/null 2>&1; then
    emit "Gradle" ok required "$(command -v gradle)"
else
    emit "Gradle" missing required "system Gradle missing; project Gradle wrapper may still provide it (setup installs Termux gradle)"
fi

# --- Android SDK ----------------------------------------------------------
SDK=""
for cand in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/android-sdk-staging"; do
    [[ -n "$cand" ]] || continue
    if sdk_looks_valid "$cand"; then SDK="$cand"; break; fi
done
if [[ -z "$SDK" ]]; then
    # scan a few common roots
    for cand in "$HOME/android-sdk" "$HOME/Android/Sdk" "$HOME/.android/sdk" \
                "$(termux_prefix)/opt/android-sdk" "$(termux_prefix)/share/android-sdk"; do
        if sdk_looks_valid "$cand"; then SDK="$cand"; break; fi
    done
fi

if [[ -n "$SDK" ]]; then
    emit "Android SDK" ok required "$SDK"
else
    emit "Android SDK" missing required "no valid SDK found; setup will download one"
fi

if [[ -n "$SDK" ]]; then
    [[ -d "$SDK/platform-tools" ]] && emit "platform-tools" ok required || emit "platform-tools" missing required
    local_pt="$(find_sdkmanager "$SDK")"
    if [[ -n "$local_pt" ]]; then emit "sdkmanager" ok optional "$local_pt"; else emit "sdkmanager" missing optional "cmdline-tools;latest"; fi
    local_bt="$(highest_build_tools "$SDK")"
    if [[ -n "$local_bt" ]]; then emit "Build Tools" ok required "$local_bt"; else emit "Build Tools" missing required; fi
    local_pf="$(highest_platform "$SDK")"
    if [[ -n "$local_pf" ]]; then emit "Android platform" ok required "$local_pf"; else emit "Android platform" missing required; fi
    if [[ -d "$SDK/licenses" ]]; then emit "SDK licenses" ok optional; else emit "SDK licenses" missing optional "setup accepts licenses"; fi
fi

# --- Android build binaries ----------------------------------------------
check_cmd "aapt2" aapt2 required
check_cmd "apksigner" apksigner required
check_cmd "d8" d8 optional
check_cmd "zipalign" zipalign optional "present in SDK build-tools"
check_cmd "sdkmanager" sdkmanager optional

# --- Optional -------------------------------------------------------------
check_cmd "Termux:API picker" termux-storage-get optional

# --- Storage --------------------------------------------------------------
if storage_ok "$HOME" "$GAI_AB_MIN_FREE_KB"; then
    emit "Free storage" ok optional "$(free_kb "$HOME") KiB free"
else
    emit "Free storage" missing required "need >= $GAI_AB_MIN_FREE_KB KiB for SDK downloads"
fi

# --- Summary --------------------------------------------------------------
if [[ "$MACHINE" != "1" && "$QUIET" != "1" ]]; then
    echo
    log_info "Required missing: $REQ_MISSING / $REQ_TOTAL   Optional missing: $OPT_MISSING"
fi

[[ "$REQ_MISSING" -eq 0 ]]
