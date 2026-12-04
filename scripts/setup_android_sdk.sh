#!/data/data/com.termux/files/usr/bin/bash

# =============================================================================
# Google AI Studio APP Builder
# scripts/setup_android_sdk.sh
#
# Detect an existing Android SDK and reuse it. Download ONLY missing SDK
# components. Install the Android platform + Build Tools versions required by
# an actual project (scanned) rather than blindly installing the newest.
# Configure SDK paths correctly for Gradle. Accept SDK licenses transparently.
#
# Supports ANDROID_HOME and ANDROID_SDK_ROOT. Never deletes an existing SDK,
# never touches signing keys/keystores, never modifies user Android projects.
# No secrets are read, written, logged, or transmitted.
#
# Usage:
#   bash scripts/setup_android_sdk.sh
#       [--project DIR]        scan an Android project for required versions
#       [--if-sdk-present]     no-op unless a valid SDK + sdkmanager exist
#       [--quiet] [--no-licenses] [--no-gradle-config] [--no-cmdline-download]
#
# Exit code: 0 success, 1 failure. Never claims success if verification fails.
# =============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "$SCRIPT_DIR/lib/common.sh"

PROJECT_DIR_ARG=""
IF_SDK_PRESENT=0
QUIET=0
ACCEPT_LICENSES=1
GRADLE_CONFIG=1
ALLOW_CMDLINE_DOWNLOAD=1
while [[ $# -gt 0 ]]; do
    case "$1" in
        --project) PROJECT_DIR_ARG="${2:-}"; shift ;;
        --project=*) PROJECT_DIR_ARG="${1#*=}" ;;
        --if-sdk-present) IF_SDK_PRESENT=1 ;;
        --quiet) QUIET=1 ;;
        --no-licenses) ACCEPT_LICENSES=0 ;;
        --no-gradle-config) GRADLE_CONFIG=0 ;;
        --no-cmdline-download) ALLOW_CMDLINE_DOWNLOAD=0 ;;
        *) ;;
    esac
    shift
done

say() { [[ "$QUIET" == "1" ]] || printf '%s\n' "$*"; }

# -----------------------------------------------------------------------------
# Project version scanning (compileSdk / buildToolsVersion). No project edits.
# -----------------------------------------------------------------------------

_code_name_to_api() {
    case "$1" in
        P|PREVIEW) echo 28 ;; Q) echo 29 ;; R) echo 30 ;; S) echo 31 ;; S_V2) echo 32 ;;
        TIRAMISU) echo 33 ;; UPSIDE_DOWN_CAKE) echo 34 ;; VANILLA_ICE_CREAM) echo 35 ;;
        BAKLAVA) echo 36 ;; *) echo "" ;;
    esac
}

scan_required_platform() {
    local dir="$1"
    [[ -n "$dir" && -d "$dir" ]] || return 1

    local find_gradle=(
        find "$dir" -type f \( -name '*.gradle' -o -name '*.gradle.kts' \)
        -not -path '*/build/*' -not -path '*/.git/*' -not -path '*/node_modules/*'
    )

    # 1) numeric compileSdk / compileSdkVersion (find -exec: safe for spaces)
    local n
    n=$("${find_gradle[@]}" -exec grep -hEo \
        'compileSdk(Version)?[[:space:]]*=?[[:space:]]*"?[0-9]+' {} + 2>/dev/null \
        | grep -oE '[0-9]+' | sort -n | tail -n 1)
    if [[ -n "$n" ]]; then printf 'android-%s' "$n"; return 0; fi

    # 2) string / preview form
    local name
    name=$("${find_gradle[@]}" -exec grep -hEo \
        'compileSdk(Preview)?[[:space:]]*=?[[:space:]]*"[A-Za-z0-9_]+"' {} + 2>/dev/null \
        | grep -oE '"[A-Za-z0-9_]+"' | tr -d '"' | sort -u | head -n 1)
    if [[ -n "$name" ]]; then
        local api; api="$(_code_name_to_api "$name")"
        [[ -n "$api" ]] && { printf 'android-%s' "$api"; return 0; }
    fi
    return 1
}

scan_required_build_tools() {
    local dir="$1"
    [[ -n "$dir" && -d "$dir" ]] || return 1
    local v
    v=$(find "$dir" -type f \( -name '*.gradle' -o -name '*.gradle.kts' \) \
        -not -path '*/build/*' -not -path '*/.git/*' -not -path '*/node_modules/*' \
        -exec grep -hEo 'buildToolsVersion[[:space:]]*=?[[:space:]]*"[0-9][0-9.]*"' {} + 2>/dev/null \
        | grep -oE '[0-9][0-9.]*' | sort -V | tail -n 1)
    [[ -n "$v" ]] && { printf '%s' "$v"; return 0; }
    return 1
}

# -----------------------------------------------------------------------------
# SDK root selection. Reuse existing valid SDK. Never delete existing.
# -----------------------------------------------------------------------------

select_sdk_root() {
    local prefix; prefix="$(termux_prefix)"
    # 1) explicit env, honored even if not yet populated (we fill missing bits)
    if [[ -n "${ANDROID_HOME:-}" ]]; then printf '%s' "$ANDROID_HOME"; return 0; fi
    if [[ -n "${ANDROID_SDK_ROOT:-}" ]]; then printf '%s' "$ANDROID_SDK_ROOT"; return 0; fi
    # 2) existing valid SDKs (incl. toolkit's historic default)
    local cand
    for cand in \
        "$HOME/android-sdk-staging" \
        "$HOME/android-sdk" \
        "$HOME/Android/Sdk" \
        "$HOME/.android/sdk" \
        "$prefix/opt/android-sdk" \
        "$prefix/share/android-sdk" \
        "/opt/android-sdk" \
        "/usr/lib/android-sdk" ; do
        if sdk_looks_valid "$cand"; then printf '%s' "$cand"; return 0; fi
    done
    # 3) scan shallow for an existing sdkmanager
    local found
    found=$(find "$HOME" -maxdepth 4 -type f -name sdkmanager -path '*bin*' 2>/dev/null | head -n 1)
    if [[ -n "$found" ]]; then
        local root="${found%/cmdline-tools/*}"; root="${root%/tools/*}"
        sdk_looks_valid "$root" && { printf '%s' "$root"; return 0; }
    fi
    # 4) toolkit default location (will be created + populated)
    printf '%s' "$HOME/android-sdk-staging"
}

# -----------------------------------------------------------------------------
# sdkmanager
# -----------------------------------------------------------------------------

ensure_cmdline_tools() { # sdk root
    local sdk="$1"
    local mgr; mgr="$(find_sdkmanager "$sdk")"
    if [[ -n "$mgr" ]]; then printf '%s' "$mgr"; return 0; fi

    if [[ "$ALLOW_CMDLINE_DOWNLOAD" != "1" ]]; then
        fail_with_help "No sdkmanager found" "cmdline-tools not present in $sdk" \
            "Re-run without --no-cmdline-download, or install Android SDK Command-line Tools." || true
        return 1
    fi

    # NOTE: this function's STDOUT is captured for the sdkmanager path;
    #       all human logging goes to STDERR.
    log_download "Android SDK Command-line Tools (build $GAI_AB_CMDLINE_TOOLS_VERSION)..." >&2
    if ! network_ok; then
        fail_with_help "No network connectivity" "Cannot download Android SDK Command-line Tools." \
            "Check your connection and re-run: bash setup.sh" || true
        return 1
    fi
    if ! storage_ok "$sdk" "$GAI_AB_MIN_FREE_KB"; then
        fail_with_help "Not enough free storage" "Need ~$((GAI_AB_MIN_FREE_KB/1024)) MiB free in $sdk." \
            "Free up space (or run termux-setup-storage / clear Downloads) and retry." || true
        return 1
    fi
    have_cmd unzip || { fail_with_help "unzip missing" "" "pkg install unzip" || true; return 1; }

    local tools_dir="$sdk/cmdline-tools"
    mkdir -p "$tools_dir"
    local tmp zip target
    tmp="$(mktemp -d "$GAI_AB_STATE_DIR/.cmdline.XXXXXX" 2>/dev/null || echo "$GAI_AB_STATE_DIR/.cmdline.$$")"
    mkdir -p "$tmp" "$GAI_AB_STATE_DIR"
    zip="$tmp/cmdline-tools.zip"

    if ! download_file "$GAI_AB_CMDLINE_TOOLS_URL" "$zip" 3; then
        rm -rf "$tmp"   # our own temp dir only
        return 1
    fi

    # Choose a target dir that does NOT already exist (never clobber).
    if [[ ! -e "$tools_dir/latest" ]]; then target="$tools_dir/latest";
    else target="$tools_dir/latest-$GAI_AB_CMDLINE_TOOLS_VERSION"; fi
    local n=1
    while [[ -e "$target" ]]; do target="${target}.${n}"; n=$((n+1)); done

    if ! unzip -q -o "$zip" -d "$tmp/unz"; then
        log_error "Failed to extract Command-line Tools archive."
        rm -rf "$tmp"; return 1
    fi

    # The zip contains a top-level 'cmdline-tools' folder.
    local src="$tmp/unz/cmdline-tools"
    [[ -d "$src" ]] || src="$tmp/unz"
    mkdir -p "$target"
    cp -a "$src"/. "$target"/ 2>/dev/null || { log_error "Failed to place Command-line Tools."; rm -rf "$tmp"; return 1; }
    chmod +x "$target/bin/"* 2>/dev/null || true
    rm -rf "$tmp"   # our own temp dir only

    mgr="$(find_sdkmanager "$sdk")"
    [[ -n "$mgr" ]] || { fail_with_help "sdkmanager not found after install" "" "Re-run bash setup.sh" || true; return 1; }
    printf '%s' "$mgr"
}

sdk_pkg_installed() { # sdk pkg-relative-path
    local sdk="$1" rel="$2"
    [[ -e "$sdk/$rel" ]]
}

accept_licenses() { # sdk mgr
    local sdk="$1" mgr="$2"
    [[ "$ACCEPT_LICENSES" == "1" ]] || return 0
    log_info "Accepting Android SDK licenses (non-interactive)."
    say "  Google's SDK license is NOT a secret and no signing credentials are involved."
    say "  Review accepted licenses anytime in: $sdk/licenses"
    # 'yes' answers each license prompt; it is not used for any credential.
    ( yes 2>/dev/null || printf 'y\n%.0s' 1 2 3 4 5 6 7 8 9 10 ) | \
        "$mgr" --sdk_root="$sdk" --licenses >/dev/null 2>&1 || true
    mkdir -p "$sdk/licenses" 2>/dev/null || true
}

# -----------------------------------------------------------------------------
# Gradle configuration. Append-only, guarded, backed-up. No secrets.
# -----------------------------------------------------------------------------

configure_gradle() { # sdk build_tools
    local sdk="$1" bt="$2"
    [[ "$GRADLE_CONFIG" == "1" ]] || return 0

    export ANDROID_HOME="$sdk"
    export ANDROID_SDK_ROOT="$sdk"

    # locate a WORKING aapt2; prefer Termux-native build, then SDK build-tools.
    local aapt2_bin=""
    if have_cmd aapt2 && aapt2 version >/dev/null 2>&1; then aapt2_bin="$(command -v aapt2)";
    elif [[ -x "$sdk/build-tools/$bt/aapt2" ]]; then aapt2_bin="$sdk/build-tools/$bt/aapt2"; fi

    # --- generated env file (no secrets) ----------------------------------
    ensure_state_dir
    local java_home; java_home="$(detect_java_home)"
    local env_tmp="$GAI_AB_ENV_FILE.tmp.$$"
    {
        echo "# Generated by Google AI Studio APP Builder setup. No secrets."
        echo "# Source this file:  . \"$GAI_AB_ENV_FILE\""
        printf 'export ANDROID_HOME=%q\n' "$sdk"
        printf 'export ANDROID_SDK_ROOT=%q\n' "$sdk"
        if [[ -n "$java_home" ]]; then printf 'export JAVA_HOME=%q\n' "$java_home"; fi
        echo '# Append SDK tools to PATH without shadowing Termux-native binaries.'
        printf 'export PATH="$PATH:%s/platform-tools"\n' "$sdk"
        printf 'export PATH="$PATH:%s/cmdline-tools/latest/bin"\n' "$sdk"
        if [[ -n "$bt" ]]; then printf 'export PATH="$PATH:%s/build-tools/%s"\n' "$sdk" "$bt"; fi
        if [[ -n "$java_home" ]]; then printf 'export PATH="$PATH:%s/bin"\n' "$java_home"; fi
    } > "$env_tmp"
    mv -f "$env_tmp" "$GAI_AB_ENV_FILE"

    # --- persist for future shells (guarded, backed-up, no secrets) -------
    local bashrc="$HOME/.bashrc"
    local marker="google-ai-studio-app-builder/env.sh"
    if ! { [[ -f "$bashrc" ]] && grep -qF "$marker" "$bashrc" 2>/dev/null; }; then
        [[ -f "$bashrc" ]] && backup_file "$bashrc" >/dev/null
        {
            printf '\n# Google AI Studio APP Builder: Android SDK/JAVA env (no secrets)\n'
            printf 'if [ -f "%s" ]; then . "%s"; fi\n' "$GAI_AB_ENV_FILE" "$GAI_AB_ENV_FILE"
        } >> "$bashrc"
    fi

    # --- Termux: make Gradle use a working native aapt2 -------------------
    if is_termux && [[ "$GRADLE_CONFIG" == "1" && -n "$aapt2_bin" ]]; then
        local gprops="$HOME/.gradle/gradle.properties"
        mkdir -p "$HOME/.gradle"
        if ! { [[ -f "$gprops" ]] && grep -qE '^android\.aapt2FromMavenOverride=' "$gprops" 2>/dev/null; }; then
            [[ -f "$gprops" ]] && backup_file "$gprops" >/dev/null
            printf '# Added by Google AI Studio APP Builder setup (Termux native aapt2).\nandroid.aapt2FromMavenOverride=%s\n' \
                "$aapt2_bin" >> "$gprops"
            say "[INFO] Gradle: android.aapt2FromMavenOverride=$aapt2_bin"
        fi
    fi
}

# -----------------------------------------------------------------------------
main() {
    ensure_state_dir
    load_generated_env

    local sdk; sdk="$(select_sdk_root)"

    # --- build-time hook mode --------------------------------------------
    if [[ "$IF_SDK_PRESENT" == "1" ]]; then
        if sdk_looks_valid "$sdk" && [[ -n "$(find_sdkmanager "$sdk")" ]]; then
            :
        else
            # nothing to do; never create/download in hook mode
            return 0
        fi
    fi

    say ""
    log_info "Checking Android SDK..."
    say "  Android SDK location: $sdk"

    if [[ -z "$sdk" ]]; then
        fail_with_help "Could not determine Android SDK location" "" "Set ANDROID_HOME or re-run bash setup.sh" || true
        return 1
    fi

    # Required versions from the actual project (if any).
    local req_platform="" req_bt="" scan_dir="${PROJECT_DIR_ARG:-}"
    if [[ -n "$scan_dir" ]]; then
        req_platform="$(scan_required_platform "$scan_dir" || true)"
        req_bt="$(scan_required_build_tools "$scan_dir" || true)"
        [[ -n "$req_platform" ]] && say "  Project requires platform: $req_platform"
        [[ -n "$req_bt" ]] && say "  Project requires Build Tools: $req_bt"
    fi

    # --- create root if needed (never delete existing) -------------------
    mkdir -p "$sdk"

    # --- reuse existing valid SDK; report --------------------------------
    if sdk_looks_valid "$sdk"; then log_ok "Android SDK: $sdk"; else say "  No existing SDK here; will populate $sdk"; fi

    # --- sdkmanager ------------------------------------------------------
    local mgr
    mgr="$(ensure_cmdline_tools "$sdk")" || return 1

    # Platform-tools ------------------------------------------------------
    if sdk_pkg_installed "$sdk" "platform-tools"; then
        say "[INFO] platform-tools already installed."
    else
        log_download "Android SDK Platform-Tools..."
        "$mgr" --sdk_root="$sdk" "platform-tools" || { fail_with_help "Could not install platform-tools" "" "Re-run bash setup.sh" || true; return 1; }
    fi

    # Licenses (before installing further packages) -----------------------
    accept_licenses "$sdk" "$mgr"

    # Platform ------------------------------------------------------------
    local platform="$req_platform"
    if [[ -z "$platform" ]]; then
        if [[ -n "$(highest_platform "$sdk")" ]]; then
            platform="$(highest_platform "$sdk")"   # reuse existing; don't add newest
        else
            platform="$GAI_AB_DEFAULT_ANDROID_PLATFORM"
        fi
    fi
    local platform_rel="platforms/${platform}"
    if sdk_pkg_installed "$sdk" "$platform_rel"; then
        say "[INFO] Android platform already installed: $platform"
    else
        log_download "Android SDK Platform: $platform"
        "$mgr" --sdk_root="$sdk" "platforms;${platform}" || { fail_with_help "Could not install platforms;$platform" \
            "Platform may not exist for your SDK version." "Re-run bash setup.sh, or set GAI_AB_ANDROID_PLATFORM to an available android-N." || true; return 1; }
    fi

    # Build tools ---------------------------------------------------------
    local bt="$req_bt"
    if [[ -z "$bt" ]]; then
        if [[ -n "$(highest_build_tools "$sdk")" ]]; then
            bt="$(highest_build_tools "$sdk")"      # reuse existing
        else
            bt="$GAI_AB_DEFAULT_BUILD_TOOLS_VERSION"
        fi
    fi
    if sdk_pkg_installed "$sdk" "build-tools/$bt"; then
        say "[INFO] Build Tools already installed: $bt"
    else
        log_install "Missing Build Tools: $bt"
        "$mgr" --sdk_root="$sdk" "build-tools;$bt" || { fail_with_help "Could not install build-tools;$bt" \
            "Version may not exist for your SDK." "Re-run bash setup.sh, or set GAI_AB_BUILD_TOOLS to an available version." || true; return 1; }
    fi

    # --- verify each component before continuing -------------------------
    log_verify "Checking Android SDK components..."
    local ok=1
    sdk_pkg_installed "$sdk" "platform-tools" || { log_error "platform-tools missing after install"; ok=0; }
    sdk_pkg_installed "$sdk" "$platform_rel" || { log_error "$platform missing after install"; ok=0; }
    sdk_pkg_installed "$sdk" "build-tools/$bt" || { log_error "build-tools/$bt missing after install"; ok=0; }
    [[ -n "$mgr" ]] || ok=0
    if [[ "$ok" != "1" ]]; then
        fail_with_help "Android SDK verification failed" "One or more components are missing." \
            "Re-run bash setup.sh to repair. Nothing was deleted." || true
        return 1
    fi

    # --- Gradle wiring + persistent env ----------------------------------
    configure_gradle "$sdk" "$bt"

    # persist for resume + later quick checks
    state_set "SDK_PATH" "$sdk"
    state_set "ANDROID_HOME" "$sdk"
    state_set "ANDROID_SDK_ROOT" "$sdk"
    state_set "ANDROID_PLATFORM" "$platform"
    state_set "BUILD_TOOLS_VERSION" "$bt"
    state_set "SDKMANAGER" "$mgr"
    state_set "STEP_SDK" "done"

    log_ok "Android SDK ready: $sdk"
    say "  platform: $platform   build-tools: $bt   sdkmanager: $mgr"
    return 0
}

main "$@"
