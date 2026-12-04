#!/data/data/com.termux/files/usr/bin/bash

# =============================================================================
# Google AI Studio APP Builder
# scripts/verify_environment.sh
#
# VERIFY the complete build environment. Strict: never claims success unless
# every required check passes. Non-destructive. No secrets.
#
# Verifies: Java (+javac/keytool), JAVA_HOME, required CLI utilities,
# Android SDK root, platform-tools, sdkmanager, Build Tools, Android platform,
# aapt2, apksigner, Gradle, and free storage.
#
# Usage: bash scripts/verify_environment.sh [--quiet]
# Exit: 0 all required checks passed, 1 otherwise.
# =============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "$SCRIPT_DIR/lib/common.sh"

QUIET=0
[[ "${1:-}" == "--quiet" ]] && QUIET=1

# Load generated env (ANDROID_HOME etc.) then re-resolve. No secrets.
load_generated_env

FAILURES=0
CHECKS=0

ok()    { CHECKS=$((CHECKS+1)); [[ "$QUIET" == "1" ]] || log_ok "$1"; }
bad()   { CHECKS=$((CHECKS+1)); FAILURES=$((FAILURES+1)); log_error "$1"; [[ -n "${2:-}" ]] && printf '         Next: %s\n' "$2" >&2; }
note()  { [[ "$QUIET" == "1" ]] || log_dim "$1"; }

[[ "$QUIET" == "1" ]] || log_verify "Checking APK build environment..."

# -----------------------------------------------------------------------------
# Required utilities
# -----------------------------------------------------------------------------
REQ_CMDS=(bash cp mv mkdir rm ln chmod cat printf find grep sed awk sort tr tar unzip zip git python3 df mktemp)
for c in "${REQ_CMDS[@]}"; do
    if have_cmd "$c"; then ok "$c"; else bad "$c not found" "Re-run: bash setup.sh"; fi
done
if have_cmd curl || have_cmd wget; then ok "curl/wget"; else bad "no downloader (curl or wget)" "pkg install curl"; fi

# -----------------------------------------------------------------------------
# Java
# -----------------------------------------------------------------------------
if java_works; then ok "java ($(java -version 2>&1 | head -n 1))"; else bad "java not working" "Re-run: bash setup.sh (installs OpenJDK)"; fi
if have_cmd javac && javac -version >/dev/null 2>&1; then ok "javac"; else bad "javac (JDK) not found" "pkg install openjdk-17"; fi
if have_cmd keytool; then ok "keytool"; else bad "keytool not found" "pkg install openjdk-17"; fi

JH="$(detect_java_home)"
if [[ -n "$JH" && -x "$JH/bin/java" ]]; then
    ok "JAVA_HOME=$JH"
else
    # java may still work from PATH; JAVA_HOME strongly recommended for Gradle
    if java_works; then note "JAVA_HOME not set explicitly; java found on PATH."; else bad "JAVA_HOME could not be resolved"; fi
fi
JMAJ="$(java_major)"
if [[ "$JMAJ" =~ ^[0-9]+$ && "$JMAJ" -ge 17 ]]; then ok "Java major version $JMAJ (>=17)"; else bad "Java $JMAJ found; Android builds need Java 17+" "pkg install openjdk-17"; fi

# -----------------------------------------------------------------------------
# Android SDK
# -----------------------------------------------------------------------------
SDK=""
BT=""
PF=""
for cand in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/android-sdk-staging"; do
    [[ -n "$cand" ]] || continue
    if sdk_looks_valid "$cand"; then SDK="$cand"; break; fi
done
if [[ -z "$SDK" ]]; then
    for cand in "$HOME/android-sdk" "$HOME/Android/Sdk" "$HOME/.android/sdk" \
                "$(termux_prefix)/opt/android-sdk" "$(termux_prefix)/share/android-sdk"; do
        sdk_looks_valid "$cand" && { SDK="$cand"; break; }
    done
fi

if [[ -n "$SDK" && -d "$SDK" ]]; then
    ok "Android SDK root: $SDK"
else
    bad "Android SDK root not found" "Re-run: bash setup.sh"
    SDK=""
fi

# keep ANDROID_HOME/ANDROID_SDK_ROOT in sync for any gradle invoked later
if [[ -n "$SDK" ]]; then
    export ANDROID_HOME="$SDK"; export ANDROID_SDK_ROOT="$SDK"
fi

if [[ -n "$SDK" ]]; then
    if [[ -d "$SDK/platform-tools" ]]; then ok "platform-tools"; else bad "platform-tools missing" "Re-run: bash setup.sh"; fi

    MGR="$(find_sdkmanager "$SDK")"
    if [[ -n "$MGR" ]]; then ok "sdkmanager: $MGR"; else bad "sdkmanager (cmdline-tools) missing" "Re-run: bash setup.sh"; fi

    BT="$(highest_build_tools "$SDK")"
    if [[ -n "$BT" ]]; then ok "Build Tools: $BT"; else bad "Build Tools missing" "Re-run: bash setup.sh"; fi

    # apksigner inside build-tools (shell wrapper + jar) OR Termux apksigner
    if have_cmd apksigner; then ok "apksigner"; else bad "apksigner not found" "pkg install apksigner / re-run bash setup.sh"; fi

    PF="$(highest_platform "$SDK")"
    if [[ -n "$PF" ]]; then ok "Android platform: $PF"; else bad "no Android platform in $SDK/platforms" "Re-run: bash setup.sh"; fi

    # android.jar for compiling
    if [[ -n "$PF" && -f "$SDK/platforms/$PF/android.jar" ]]; then ok "android.jar"; else bad "android.jar missing in platform"; fi
fi

# -----------------------------------------------------------------------------
# aapt2 (working native binary; Termux pkg preferred, then SDK build-tools)
# -----------------------------------------------------------------------------
if have_cmd aapt2 && aapt2 version >/dev/null 2>&1; then
    ok "aapt2 ($(aapt2 version 2>&1 | head -n 1))"
elif [[ -n "${BT:-}" && -x "$SDK/build-tools/$BT/aapt2" ]] && "$SDK/build-tools/$BT/aapt2" version >/dev/null 2>&1; then
    ok "aapt2 (SDK build-tools)"
else
    bad "aapt2 not working" "pkg install aapt2 / re-run bash setup.sh"
fi

# zipalign (part of Build Tools; warn-only if native arch differs)
if have_cmd zipalign || [[ -n "${BT:-}" && -x "$SDK/build-tools/$BT/zipalign" ]]; then ok "zipalign"; else note "zipalign not on PATH; AGP may use SDK copy."; fi

# -----------------------------------------------------------------------------
# Gradle
# -----------------------------------------------------------------------------
if have_cmd gradle; then
    if gradle -version >/dev/null 2>&1; then ok "Gradle: $(command -v gradle)"; else bad "gradle present but 'gradle -version' failed" "Check JAVA_HOME; re-run bash setup.sh"; fi
else
    # A project Gradle wrapper can provide Gradle, but system Gradle is verified here.
    bad "system Gradle not found" "Re-run bash setup.sh (installs Gradle); a project 'gradlew' is still used when present"
fi

# -----------------------------------------------------------------------------
# Storage
# -----------------------------------------------------------------------------
if storage_ok "$HOME" 200000; then ok "free storage ($(free_kb "$HOME") KiB)"; else note "low free storage; builds may fail."; fi

# -----------------------------------------------------------------------------
# Summary
# -----------------------------------------------------------------------------
if [[ "$QUIET" != "1" ]]; then echo; fi
if [[ "$FAILURES" -eq 0 ]]; then
    [[ "$QUIET" == "1" ]] || log_ok "Verification passed ($CHECKS checks)."
    exit 0
else
    log_error "Verification FAILED: $FAILURES of $CHECKS checks failed. Setup will NOT report success."
    exit 1
fi
