#!/data/data/com.termux/files/usr/bin/bash

# =============================================================================
# Google AI Studio APP Builder
# scripts/lib/common.sh
#
# Shared helpers for the automatic first-time setup system.
# Safe to source from other scripts. No side effects on source other than
# defining variables/functions. Never touches user Android projects, signing
# keys, keystores, credentials, or existing Android SDKs.
#
# No passwords, keystore credentials, API keys or other secrets are read,
# written, logged or transmitted by anything in this file.
# =============================================================================

# -----------------------------------------------------------------------------
# Identity / locations
# -----------------------------------------------------------------------------

# Toolkit setup-state directory. NOT inside any user Android project.
GAI_AB_STATE_DIR="${GAI_AB_STATE_DIR:-$HOME/.google-ai-studio-app-builder}"
GAI_AB_STATE_FILE="${GAI_AB_STATE_FILE:-$GAI_AB_STATE_DIR/setup.state}"
GAI_AB_ENV_FILE="${GAI_AB_ENV_FILE:-$GAI_AB_STATE_DIR/env.sh}"
GAI_AB_BACKUP_ROOT="${GAI_AB_BACKUP_ROOT:-$GAI_AB_STATE_DIR/backups}"
GAI_AB_LOG_DIR="${GAI_AB_LOG_DIR:-$GAI_AB_STATE_DIR/logs}"

# Bump when the on-disk setup format changes so old state is re-validated.
GAI_AB_SETUP_VERSION="1"

# Pinned Android SDK command-line tools build. NOT "newest"; override with
# ANDROID_CMDLINE_TOOLS_VERSION. Reused SDKs are never re-downloaded.
GAI_AB_CMDLINE_TOOLS_VERSION="${ANDROID_CMDLINE_TOOLS_VERSION:-11076708}"
GAI_AB_CMDLINE_TOOLS_URL="${ANDROID_CMDLINE_TOOLS_URL:-https://dl.google.com/android/repository/commandlinetools-linux-${GAI_AB_CMDLINE_TOOLS_VERSION}_latest.zip}"

# Pinned fallbacks used only when nothing is required by an actual project and
# nothing usable is already installed. NOT "blindly install newest".
GAI_AB_DEFAULT_ANDROID_PLATFORM="${GAI_AB_ANDROID_PLATFORM:-android-35}"
GAI_AB_DEFAULT_BUILD_TOOLS_VERSION="${GAI_AB_BUILD_TOOLS_VERSION:-35.0.0}"

# Minimum free space (KiB) before starting large downloads.
GAI_AB_MIN_FREE_KB="${GAI_AB_MIN_FREE_KB:-1500000}"

# -----------------------------------------------------------------------------
# Colors / logging. Small-screen friendly. Honors NO_COLOR and non-tty output.
# Prefixes: [INFO] [DOWNLOAD] [INSTALL] [VERIFY] [OK] [WARN] [ERROR]
# -----------------------------------------------------------------------------

if [[ -n "${NO_COLOR:-}" ]] || [[ ! -t 1 ]]; then
    GAI_C_RESET=''; GAI_C_INFO=''; GAI_C_OK=''; GAI_C_WARN=''; GAI_C_ERR=''; GAI_C_DIM=''
else
    GAI_C_RESET=$'\033[0m'; GAI_C_INFO=$'\033[1;36m'; GAI_C_OK=$'\033[1;32m'
    GAI_C_WARN=$'\033[1;33m'; GAI_C_ERR=$'\033[1;31m'; GAI_C_DIM=$'\033[2m'
fi

_gai_ts() { date +%Y%m%d-%H%M%S 2>/dev/null || echo "unknown"; }

log_info()     { printf '%s[INFO]%s %s\n'    "$GAI_C_INFO" "$GAI_C_RESET" "$*"; }
log_ok()       { printf '%s[OK]%s %s\n'      "$GAI_C_OK"   "$GAI_C_RESET" "$*"; }
log_warn()     { printf '%s[WARN]%s %s\n'    "$GAI_C_WARN" "$GAI_C_RESET" "$*" >&2; }
log_error()    { printf '%s[ERROR]%s %s\n'   "$GAI_C_ERR"  "$GAI_C_RESET" "$*" >&2; }
log_download() { printf '%s[DOWNLOAD]%s %s\n' "$GAI_C_INFO" "$GAI_C_RESET" "$*"; }
log_install()  { printf '%s[INSTALL]%s %s\n' "$GAI_C_INFO" "$GAI_C_RESET" "$*"; }
log_verify()   { printf '%s[VERIFY]%s %s\n'  "$GAI_C_INFO" "$GAI_C_RESET" "$*"; }
log_dim()      { printf '%s%s%s\n' "$GAI_C_DIM" "$*" "$GAI_C_RESET"; }

# Structured error helper: what failed, why, what to do next. Never prints secrets.
fail_with_help() {
    local what="$1" why="$2" next="$3"
    log_error "What failed: $what"
    [[ -n "$why" ]]  && printf '         Why: %s\n' "$why" >&2
    [[ -n "$next" ]] && printf '         Next: %s\n' "$next" >&2
    return 1
}

# -----------------------------------------------------------------------------
# Environment detection
# -----------------------------------------------------------------------------

have_cmd() { command -v "$1" >/dev/null 2>&1; }

is_termux() {
    [[ -n "${PREFIX:-}" && -d "${PREFIX:-/nonexistent}/bin" ]] || \
    [[ -d /data/data/com.termux/files/usr/bin ]] || \
    [[ "${TERMUX_VERSION:-}" != "" ]]
}

termux_prefix() {
    if [[ -n "${PREFIX:-}" ]]; then printf '%s' "$PREFIX";
    elif [[ -d /data/data/com.termux/files/usr ]]; then printf '/data/data/com.termux/files/usr';
    else printf ''; fi
}

ensure_state_dir() { mkdir -p "$GAI_AB_STATE_DIR" "$GAI_AB_LOG_DIR" "$GAI_AB_BACKUP_ROOT"; }

# -----------------------------------------------------------------------------
# Persistent setup state (key=value, one per line). Atomic writes. No secrets.
# -----------------------------------------------------------------------------

state_get() {
    local key="$1" default="${2:-}"
    [[ -f "$GAI_AB_STATE_FILE" ]] || { printf '%s' "$default"; return 0; }
    local line
    line="$(grep -E "^${key}=" "$GAI_AB_STATE_FILE" 2>/dev/null | tail -n 1)"
    if [[ -z "$line" ]]; then printf '%s' "$default"; return 0; fi
    printf '%s' "${line#*=}"
}

state_set() {
    local key="$1" value="$2"
    ensure_state_dir
    local tmp
    tmp="$(mktemp "$GAI_AB_STATE_DIR/.state.XXXXXX" 2>/dev/null || echo "$GAI_AB_STATE_FILE.tmp.$$")"
    : > "$tmp" 2>/dev/null || { printf '%s=%s\n' "$key" "$value" >> "$GAI_AB_STATE_FILE"; return 0; }
    if [[ -f "$GAI_AB_STATE_FILE" ]]; then
        grep -vE "^${key}=" "$GAI_AB_STATE_FILE" >> "$tmp" 2>/dev/null || true
    fi
    printf '%s=%s\n' "$key" "$value" >> "$tmp"
    mv -f "$tmp" "$GAI_AB_STATE_FILE" 2>/dev/null || { cp "$tmp" "$GAI_AB_STATE_FILE"; rm -f "$tmp"; }
}

state_unset() {
    local key="$1"
    [[ -f "$GAI_AB_STATE_FILE" ]] || return 0
    local tmp
    tmp="$(mktemp "$GAI_AB_STATE_DIR/.state.XXXXXX" 2>/dev/null || echo "$GAI_AB_STATE_FILE.tmp.$$")"
    grep -vE "^${key}=" "$GAI_AB_STATE_FILE" > "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$GAI_AB_STATE_FILE" 2>/dev/null || { cp "$tmp" "$GAI_AB_STATE_FILE"; rm -f "$tmp"; }
}

# -----------------------------------------------------------------------------
# Timestamped backup before modifying ANY existing file.
# -----------------------------------------------------------------------------

backup_file() {
    local file="$1"
    [[ -e "$file" ]] || return 0
    local ts safe_dir dest
    ts="$(_gai_ts)"
    # Adjacent timestamped backup (clearest), never overwriting an existing one.
    dest="${file}.bak.${ts}"
    local n=1
    while [[ -e "$dest" ]]; do dest="${file}.bak.${ts}.${n}"; n=$((n+1)); done
    cp -a "$file" "$dest" 2>/dev/null || cp "$file" "$dest" || return 1
    printf '%s' "$dest"
}

# -----------------------------------------------------------------------------
# Network + storage checks
# -----------------------------------------------------------------------------

# Returns 0 if at least one reachable endpoint responds. Retries.
network_ok() {
    local tries="${1:-2}" url
    local endpoints=(
        "https://dl.google.com/android/repository/repository2-3.xml"
        "https://repo.maven.apache.org/maven2/"
        "https://services.gradle.org/"
    )
    local attempt=1
    while [[ $attempt -le $tries ]]; do
        for url in "${endpoints[@]}"; do
            if have_cmd curl; then
                curl -fsS -o /dev/null --max-time 15 --connect-timeout 8 "$url" 2>/dev/null && return 0
            elif have_cmd wget; then
                wget -q -O /dev/null --timeout=15 "$url" 2>/dev/null && return 0
            fi
        done
        attempt=$((attempt + 1))
        [[ $attempt -le $tries ]] && sleep 2 2>/dev/null || true
    done
    return 1
}

# Available free space in KiB for a path. Prints integer or empty.
free_kb() {
    local path="$1"
    [[ -d "$path" ]] || path="$(dirname "$path" 2>/dev/null || echo "$HOME")"
    df -Pk "$path" 2>/dev/null | awk 'NR==2 {print $4}' | tr -d '[:space:]'
}

storage_ok() {
    local path="${1:-$HOME}" need_kb="${2:-$GAI_AB_MIN_FREE_KB}" avail
    avail="$(free_kb "$path")"
    [[ -n "$avail" ]] || return 0   # cannot determine -> don't block
    [[ "$avail" =~ ^[0-9]+$ ]] || return 0
    [[ "$avail" -ge "$need_kb" ]]
}

# -----------------------------------------------------------------------------
# Downloads with progress + retry + meaningful errors. Never follows to secrets.
# -----------------------------------------------------------------------------

download_file() {
    local url="$1" out="$2"
    local attempt=1 tries="${3:-3}"
    while [[ $attempt -le $tries ]]; do
        if have_cmd curl; then
            if curl -fSL --progress-bar --connect-timeout 15 --retry 2 --retry-delay 2 \
                    -o "$out" "$url"; then
                [[ -s "$out" ]] && return 0
            fi
        elif have_cmd wget; then
            if wget --show-progress -O "$out" "$url"; then
                [[ -s "$out" ]] && return 0
            fi
        else
            fail_with_help "No download tool" "Neither curl nor wget is installed." \
                "Install curl (Termux: pkg install curl) and retry." || true
            return 1
        fi
        log_warn "Download attempt $attempt/$tries failed."
        attempt=$((attempt + 1))
        [[ $attempt -le $tries ]] && sleep 2 2>/dev/null || true
    done
    fail_with_help "Download failed: $url" \
        "Network drop, blocked mirror, disk full, or the remote file is unavailable." \
        "Check your connection, free up storage, verify the URL is reachable, then re-run: bash setup.sh" || true
    return 1
}

# -----------------------------------------------------------------------------
# Java detection (no secrets). Prints JAVA_HOME candidate or empty.
# -----------------------------------------------------------------------------

java_works() { have_cmd java && java -version >/dev/null 2>&1; }

java_major() {
    local raw
    raw="$(java -version 2>&1 | head -n 1 || true)"
    # e.g. openjdk version "17.0.9" / "21.0.1" / "1.8.0_392"
    raw="${raw#*\"}"; raw="${raw%%\"*}"
    local major="${raw%%.*}"
    if [[ "$major" == "1" ]]; then raw="${raw#*.}"; major="${raw%%.*}"; fi
    [[ "$major" =~ ^[0-9]+$ ]] && printf '%s' "$major" || printf '0'
}

detect_java_home() {
    # 1. explicit JAVA_HOME
    if [[ -n "${JAVA_HOME:-}" && -x "${JAVA_HOME}/bin/java" ]]; then
        printf '%s' "$JAVA_HOME"; return 0
    fi
    # 2. resolve from `java` on PATH
    local java_bin resolved
    java_bin="$(command -v java 2>/dev/null || true)"
    if [[ -n "$java_bin" ]]; then
        resolved="$(readlink -f "$java_bin" 2>/dev/null || echo "$java_bin")"
        local d="${resolved%/bin/java}"
        [[ -x "$d/bin/java" ]] && { printf '%s' "$d"; return 0; }
    fi
    # 3. common locations
    local prefix cand
    prefix="$(termux_prefix)"
    for cand in \
        "$prefix"/lib/jvm/* \
        "$prefix"/opt/openjdk* \
        /usr/lib/jvm/* \
        /opt/java* ; do
        [[ -x "$cand/bin/java" ]] && { printf '%s' "$cand"; return 0; }
    done
    printf ''
}

# -----------------------------------------------------------------------------
# Android SDK detection
# -----------------------------------------------------------------------------

# A directory "looks like" an SDK if it contains any known SDK component.
sdk_looks_valid() {
    local d="$1"
    [[ -n "$d" && -d "$d" ]] || return 1
    [[ -d "$d/platform-tools" ]] && return 0
    [[ -d "$d/platforms" ]] && return 0
    [[ -d "$d/build-tools" ]] && return 0
    [[ -d "$d/cmdline-tools" ]] && return 0
    [[ -f "$d/cmdline-tools/latest/bin/sdkmanager" ]] && return 0
    [[ -f "$d/sdkmanager" ]] && return 0
    [[ -f "$d/source.properties" ]] && return 0
    return 1
}

# Highest existing build-tools version directory name, or empty.
highest_build_tools() {
    local sdk="$1" d best=""
    [[ -d "$sdk/build-tools" ]] || { printf ''; return 0; }
    for d in "$sdk"/build-tools/*; do
        [[ -d "$d" ]] || continue
        local name="${d##*/}"
        [[ "$name" =~ ^[0-9]+\.[0-9]+ ]] || continue
        if [[ -z "$best" ]]; then best="$name"; else
            if [[ "$name" != "$best" && "$(printf '%s\n%s\n' "$name" "$best" | sort -V | tail -n 1)" == "$name" ]]; then
                best="$name"
            fi
        fi
    done
    printf '%s' "$best"
}

# Highest existing platform directory name, or empty.
highest_platform() {
    local sdk="$1" d best=""
    [[ -d "$sdk/platforms" ]] || { printf ''; return 0; }
    for d in "$sdk"/platforms/*; do
        [[ -d "$d" ]] || continue
        local name="${d##*/}"
        if [[ -z "$best" ]]; then best="$name"; else
            if [[ "$name" != "$best" && "$(printf '%s\n%s\n' "$name" "$best" | sort -V | tail -n 1)" == "$name" ]]; then
                best="$name"
            fi
        fi
    done
    printf '%s' "$best"
}

# Find sdkmanager inside an SDK. Prints path or empty.
find_sdkmanager() {
    local sdk="$1" c
    for c in \
        "$sdk/cmdline-tools/latest/bin/sdkmanager" \
        "$sdk/cmdline-tools/bin/sdkmanager" \
        "$sdk/cmdline-tools/"*/bin/sdkmanager \
        "$sdk/tools/bin/sdkmanager" ; do
        [[ -f "$c" ]] && { printf '%s' "$c"; return 0; }
    done
    if have_cmd sdkmanager; then command -v sdkmanager; return 0; fi
    printf ''
}

# -----------------------------------------------------------------------------
# Load previously generated environment (safe, no secrets). No-op if absent.
# -----------------------------------------------------------------------------

load_generated_env() {
    [[ -f "$GAI_AB_ENV_FILE" ]] || return 0
    # shellcheck disable=SC1090
    . "$GAI_AB_ENV_FILE" 2>/dev/null || true
}
