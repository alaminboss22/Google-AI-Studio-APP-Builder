#!/data/data/com.termux/files/usr/bin/bash

# Google AI Studio APP Builder
# Android ZIP Picker and ZIP-to-APK Build Workflow
# Developer: Al Amin

set -u

CYAN='\033[1;36m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
RESET='\033[0m'

TOOLKIT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

echo -e "${CYAN}"
echo "======================================"
echo " GOOGLE AI STUDIO APP BUILDER"
echo " ANDROID ZIP PICKER / APK BUILDER"
echo " Developer: Al Amin"
echo "======================================"
echo -e "${RESET}"

# Destination used when the Android picker copies a selected file.
OUTPUT_DIR="$HOME/storage/downloads"

if [ ! -d "$OUTPUT_DIR" ]; then
    OUTPUT_DIR="$HOME/storage/shared/Download"
fi

if [ ! -d "$OUTPUT_DIR" ]; then
    echo -e "${YELLOW}[WARNING] Shared Downloads folder is unavailable.${RESET}"
    echo "Picked files will be saved in the current directory:"
    echo "$PWD"
    echo "Run termux-setup-storage to enable shared storage access."
    OUTPUT_DIR="$PWD"
fi

list_zip_files() {
    local dir

    for dir in "$HOME/storage/downloads" "$HOME/storage/shared/Download" "$HOME/Downloads"; do
        [ -d "$dir" ] || continue
        for candidate in "$dir"/*.zip "$dir"/*.ZIP "$dir"/*/*.zip "$dir"/*/*.ZIP; do
            [ -f "$candidate" ] || continue
            printf '%s\n' "$candidate"
        done
    done
}

is_zip_file() {
    local target="$1"

    [ -f "$target" ] || return 1

    if command -v unzip >/dev/null 2>&1; then
        unzip -t "$target" >/dev/null 2>&1
        return $?
    fi

    # Fallback when unzip is not installed: check the PK archive signature.
    [ "$(head -c 2 "$target" 2>/dev/null)" = "PK" ]
}

SELECTED_ZIP=""

if command -v termux-storage-get >/dev/null 2>&1; then
    echo
    echo "The Android file picker is available (Termux:API)."
    echo "Choose a .zip file in the window that opens."
    read -rp "Press Enter to open the Android file picker..." || exit 0

    SELECTED_ZIP="$OUTPUT_DIR/ai-studio-zip-$(date +%Y%m%d-%H%M%S).zip"
    SUFFIX=1
    while [ -e "$SELECTED_ZIP" ]; do
        SELECTED_ZIP="$OUTPUT_DIR/ai-studio-zip-$(date +%Y%m%d-%H%M%S)-$SUFFIX.zip"
        SUFFIX=$((SUFFIX + 1))
    done

    echo
    echo "Waiting for the Android file picker..."
    if termux-storage-get "$SELECTED_ZIP"; then
        if [ ! -s "$SELECTED_ZIP" ]; then
            rm -f "$SELECTED_ZIP"
            echo
            echo -e "${RED}ERROR: No file was received from the picker.${RESET}"
            read -rp "Press Enter to return..."
            exit 1
        fi

        if ! is_zip_file "$SELECTED_ZIP"; then
            rm -f "$SELECTED_ZIP"
            echo
            echo -e "${RED}ERROR: The selected file is not a valid ZIP archive.${RESET}"
            echo "Nothing was kept. Select a file ending in .zip."
            read -rp "Press Enter to return..."
            exit 1
        fi

        echo -e "${GREEN}[OK] ZIP file received from the Android picker.${RESET}"
    else
        echo
        echo -e "${YELLOW}The picker was cancelled or Termux:API did not respond.${RESET}"
        echo "Falling back to the local ZIP list."
        SELECTED_ZIP=""
    fi
else
    echo
    echo "Termux:API picker not found."
    echo "Using the local ZIP list instead."
    echo "Install Termux:API to use the native Android file picker."
fi

if [ -z "$SELECTED_ZIP" ]; then
    ZIP_LIST=()

    while IFS= read -r line; do
        [ -n "$line" ] || continue
        ZIP_LIST+=("$line")
    done < <(list_zip_files | sort -u)

    if [ "${#ZIP_LIST[@]}" -eq 0 ]; then
        echo
        echo -e "${RED}ERROR: No .zip files were found in Downloads.${RESET}"
        echo "You can also run termux-setup-storage and try again."
        read -rp "Press Enter to return..."
        exit 1
    fi

    echo
    echo "--- ZIP files found ---"
    INDEX=0
    for zip_file in "${ZIP_LIST[@]}"; do
        INDEX=$((INDEX + 1))
        echo "  [$INDEX] $zip_file"
    done

    echo
    read -rp "Select a file number [0 to cancel]: " choice || exit 0

    case "$choice" in
        ''|*[!0-9]*)
            echo -e "${RED}ERROR: Invalid selection.${RESET}"
            read -rp "Press Enter to return..."
            exit 1
            ;;
    esac

    if [ "$choice" -eq 0 ]; then
        echo "Cancelled."
        read -rp "Press Enter to return..."
        exit 0
    fi

    if [ "$choice" -gt "${#ZIP_LIST[@]}" ]; then
        echo -e "${RED}ERROR: Selection is outside the list.${RESET}"
        read -rp "Press Enter to return..."
        exit 1
    fi

    SELECTED_ZIP="${ZIP_LIST[$((choice - 1))]}"

    if ! is_zip_file "$SELECTED_ZIP"; then
        echo
        echo -e "${RED}ERROR: The selected file is not a valid ZIP archive.${RESET}"
        read -rp "Press Enter to return..."
        exit 1
    fi
fi

echo
echo "--- Selected ZIP ---"
echo "$SELECTED_ZIP"
echo -e "${GREEN}[OK] Valid ZIP archive.${RESET}"

if command -v wc >/dev/null 2>&1; then
    SIZE_BYTES="$(wc -c < "$SELECTED_ZIP" | tr -d '[:space:]')"
    echo "Size: $SIZE_BYTES bytes"
fi

if command -v unzip >/dev/null 2>&1; then
    echo
    echo "--- Archive contents (first 30 entries) ---"
    unzip -l "$SELECTED_ZIP" | head -n 35
fi

echo
read -rp "Build a Debug APK from this ZIP now? [y/N]: " BUILD_CHOICE || exit 0

case "$BUILD_CHOICE" in
    y|Y|yes|YES)
        ;;
    *)
        echo
        echo "No build requested. The original ZIP was not modified."
        echo "ZIP path: $SELECTED_ZIP"
        echo
        read -rp "Press Enter to return..."
        exit 0
        ;;
esac

echo
echo "--- Dependency check ---"

if ! command -v python3 >/dev/null 2>&1; then
    echo -e "${RED}ERROR: python3 is required for safe ZIP extraction.${RESET}"
    echo "Install Python in Termux (pkg install python) and try again."
    read -rp "Press Enter to return..."
    exit 1
fi
echo -e "${GREEN}[OK] python3: $(command -v python3)${RESET}"

BUILD_APK_SCRIPT="$TOOLKIT_DIR/tools/build-apk.sh"
if [ ! -f "$BUILD_APK_SCRIPT" ]; then
    echo -e "${RED}ERROR: Existing build tool not found: $BUILD_APK_SCRIPT${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi
echo -e "${GREEN}[OK] Existing builder: $BUILD_APK_SCRIPT${RESET}"

# Create a brand-new workspace. mkdir (not mkdir -p) on the final directory
# guarantees that an existing extracted project is never reused or overwritten.
WORKSPACE_ROOT="$HOME/.google-ai-studio-app-builder/workspaces"
if ! mkdir -p "$WORKSPACE_ROOT"; then
    echo -e "${RED}ERROR: Cannot create workspace root: $WORKSPACE_ROOT${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
WORKSPACE="$WORKSPACE_ROOT/$STAMP"
ATTEMPT=1
while ! mkdir "$WORKSPACE" 2>/dev/null; do
    WORKSPACE="$WORKSPACE_ROOT/$STAMP-$ATTEMPT"
    ATTEMPT=$((ATTEMPT + 1))
    if [ "$ATTEMPT" -gt 999 ]; then
        echo -e "${RED}ERROR: Could not allocate a fresh workspace.${RESET}"
        read -rp "Press Enter to return..."
        exit 1
    fi
done

EXTRACT_DIR="$WORKSPACE/extracted"
if ! mkdir "$EXTRACT_DIR"; then
    echo -e "${RED}ERROR: Cannot create extraction directory.${RESET}"
    rm -rf "$WORKSPACE"
    read -rp "Press Enter to return..."
    exit 1
fi

echo
echo "--- Safe extraction ---"
echo "Workspace: $WORKSPACE"
echo "The original ZIP is read-only in this workflow."

python3 - "$SELECTED_ZIP" "$EXTRACT_DIR" <<'PY'
import os
import stat
import sys
import zipfile

archive = sys.argv[1]
destination = os.path.abspath(sys.argv[2])

MAX_FILE_BYTES = 200 * 1024 * 1024
MAX_TOTAL_BYTES = 1024 * 1024 * 1024


def fail(message):
    print("EXTRACT_ERROR: " + message, file=sys.stderr)
    sys.exit(1)


if not zipfile.is_zipfile(archive):
    fail("not a valid ZIP archive")

try:
    archive_file = zipfile.ZipFile(archive)
except Exception as exc:
    fail("cannot open archive: %s" % exc)

entries = archive_file.infolist()
if not entries:
    fail("archive is empty")

seen = set()
total_bytes = 0

# Validation pass: reject anything that could escape the destination or
# create links/special files before writing a single byte.
for info in entries:
    name = info.filename

    if any(ord(character) < 32 for character in name):
        fail("unsafe control character in entry name")
    if "\\" in name:
        fail("backslash in entry name (unsafe path separator)")
    if name.startswith("/") or (len(name) > 1 and name[1] == ":"):
        fail("absolute path in archive")

    parts = [part for part in name.split("/") if part not in ("", ".")]
    if any(part == ".." for part in parts):
        fail("path traversal segment (..) in archive")

    if info.flag_bits & 0x1:
        fail("encrypted entry is not supported")

    mode = (info.external_attr >> 16) & 0xFFFF
    entry_type = stat.S_IFMT(mode)
    if entry_type not in (0, stat.S_IFREG, stat.S_IFDIR):
        fail("symlink or special file entry is not supported")

    if parts:
        normalized = "/".join(parts)
        if normalized in seen:
            fail("duplicate entry name: %s" % normalized)
        seen.add(normalized)

    if info.file_size > MAX_FILE_BYTES:
        fail("single file exceeds size limit")
    total_bytes += info.file_size
    if total_bytes > MAX_TOTAL_BYTES:
        fail("archive exceeds total size limit")

written = 0
for info in entries:
    parts = [part for part in info.filename.split("/") if part not in ("", ".")]
    if not parts:
        continue

    target = os.path.join(destination, *parts)
    if os.path.commonpath([destination, os.path.abspath(target)]) != destination:
        fail("entry resolves outside extraction directory")

    if info.is_dir() or info.filename.endswith("/"):
        os.makedirs(target, exist_ok=True)
        continue

    parent = os.path.dirname(target)
    os.makedirs(parent, exist_ok=True)
    if os.path.lexists(target):
        fail("refusing to overwrite existing file")

    with archive_file.open(info) as source, open(target, "xb") as output:
        while True:
            chunk = source.read(1024 * 1024)
            if not chunk:
                break
            output.write(chunk)
    written += 1

print("EXTRACT_OK: %d file(s) extracted" % written)
PY
EXTRACT_STATUS=$?

if [ "$EXTRACT_STATUS" -ne 0 ]; then
    echo
    echo -e "${RED}ERROR: Unsafe or unreadable ZIP. Nothing was extracted.${RESET}"
    echo -e "${RED}The original ZIP was preserved: $SELECTED_ZIP${RESET}"
    rm -rf "$WORKSPACE"
    read -rp "Press Enter to return..."
    exit 1
fi

echo -e "${GREEN}[OK] Safe extraction completed.${RESET}"

echo
echo "--- Gradle project detection ---"

relative_depth() {
    local root="$1"
    local relative="${root#"$EXTRACT_DIR"}"
    relative="${relative#/}"
    if [ -z "$relative" ]; then
        echo 0
        return
    fi
    local slashes
    slashes="$(printf '%s' "$relative" | tr -cd '/' | wc -c | tr -d '[:space:]')"
    echo $((slashes + 1))
}

GRADLE_ROOTS=()
using_wrapper_fallback=0

while IFS= read -r marker; do
    [ -n "$marker" ] || continue
    root="$(dirname "$marker")"
    GRADLE_ROOTS+=("$(relative_depth "$root")|$root")
done < <(find "$EXTRACT_DIR" -maxdepth 8 -type f \
    \( -name settings.gradle -o -name settings.gradle.kts \) -print 2>/dev/null | sort)

if [ "${#GRADLE_ROOTS[@]}" -eq 0 ]; then
    echo -e "${YELLOW}[WARNING] No settings.gradle / settings.gradle.kts found.${RESET}"
    echo "Checking for a valid Gradle wrapper as a fallback..."
    while IFS= read -r marker; do
        [ -n "$marker" ] || continue
        root="$(dirname "$marker")"
        # A bare gradlew script is not a usable wrapper. Require the matching
        # JAR and properties before treating it as a Gradle project marker.
        if [ -f "$root/gradle/wrapper/gradle-wrapper.jar" ] &&
           [ -f "$root/gradle/wrapper/gradle-wrapper.properties" ]; then
            GRADLE_ROOTS+=("$(relative_depth "$root")|$root")
        else
            echo -e "${YELLOW}[WARNING] Incomplete Gradle wrapper at: $root${RESET}"
        fi
    done < <(find "$EXTRACT_DIR" -maxdepth 8 -type f -name gradlew -print 2>/dev/null | sort)
    using_wrapper_fallback=1
fi

if [ "${#GRADLE_ROOTS[@]}" -eq 0 ]; then
    echo
    echo -e "${RED}ERROR: No Gradle project was found in the ZIP.${RESET}"
    echo "Looked for settings.gradle, settings.gradle.kts, or a valid Gradle wrapper."
    echo "Extracted files are kept for inspection at:"
    echo "$EXTRACT_DIR"
    echo -e "${RED}The original ZIP was preserved: $SELECTED_ZIP${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

MIN_DEPTH=999999
for entry in "${GRADLE_ROOTS[@]}"; do
    candidate_depth="${entry%%|*}"
    if [ "$candidate_depth" -lt "$MIN_DEPTH" ]; then
        MIN_DEPTH="$candidate_depth"
    fi
done

PROJECT_ROOT=""
MATCHES=0
for entry in "${GRADLE_ROOTS[@]}"; do
    candidate_depth="${entry%%|*}"
    candidate_root="${entry#*|}"
    if [ "$candidate_depth" -eq "$MIN_DEPTH" ]; then
        MATCHES=$((MATCHES + 1))
        PROJECT_ROOT="$candidate_root"
    fi
done

if [ "$MATCHES" -ne 1 ]; then
    echo
    echo -e "${RED}ERROR: Multiple Gradle projects found at the same level.${RESET}"
    echo "Select one project ZIP at a time, or repackage with a single root."
    for entry in "${GRADLE_ROOTS[@]}"; do
        echo "  ${entry#*|}"
    done
    echo "Extracted files are kept at: $EXTRACT_DIR"
    read -rp "Press Enter to return..."
    exit 1
fi

echo -e "${GREEN}[OK] Project root: $PROJECT_ROOT${RESET}"
if [ "$using_wrapper_fallback" -eq 1 ]; then
    echo -e "${YELLOW}[WARNING] Project root was inferred from gradlew only.${RESET}"
    echo "A settings.gradle file is normally required for an Android project."
fi

SETTINGS_FILE="$(find "$PROJECT_ROOT" -maxdepth 1 -type f \
    \( -name settings.gradle -o -name settings.gradle.kts \) -print 2>/dev/null | head -n 1)"
if [ -n "$SETTINGS_FILE" ]; then
    echo "Settings file: ${SETTINGS_FILE##*/}"
else
    echo "Settings file: not found"
fi

APP_MODULE_CONFIG=""
APP_MODULE_STYLE=""
while IFS= read -r build_file; do
    [ -n "$build_file" ] || continue
    if grep -q 'com\.android\.application' "$build_file" 2>/dev/null; then
        APP_MODULE_CONFIG="$build_file"
        APP_MODULE_STYLE="plugin id"
        break
    fi
done < <(find "$PROJECT_ROOT" -maxdepth 8 -type f \
    \( -name build.gradle -o -name build.gradle.kts \) -print 2>/dev/null | sort)

# Modern projects often apply the plugin through a version catalog alias, e.g.
# alias(libs.plugins.android.application), which has no literal package id.
if [ -z "$APP_MODULE_CONFIG" ]; then
    while IFS= read -r build_file; do
        [ -n "$build_file" ] || continue
        if grep -q 'android\.application' "$build_file" 2>/dev/null; then
            APP_MODULE_CONFIG="$build_file"
            APP_MODULE_STYLE="version catalog alias"
            break
        fi
    done < <(find "$PROJECT_ROOT" -maxdepth 8 -type f \
        \( -name build.gradle -o -name build.gradle.kts \) -print 2>/dev/null | sort)
fi

if [ -n "$APP_MODULE_CONFIG" ]; then
    echo -e "${GREEN}[OK] Android application module: ${APP_MODULE_CONFIG#"$PROJECT_ROOT"/} (${APP_MODULE_STYLE})${RESET}"
else
    echo -e "${YELLOW}[WARNING] No Android application plugin declaration found.${RESET}"
    echo "The build tool will report any resulting configuration failure."
fi

GRADLE_MODE=""
if [ -f "$PROJECT_ROOT/gradlew" ]; then
    if [ -f "$PROJECT_ROOT/gradle/wrapper/gradle-wrapper.jar" ] &&
       [ -f "$PROJECT_ROOT/gradle/wrapper/gradle-wrapper.properties" ]; then
        GRADLE_MODE="wrapper"
        echo -e "${GREEN}[OK] Valid Gradle wrapper found.${RESET}"
    else
        echo -e "${YELLOW}[WARNING] gradlew is present but its wrapper JAR/properties are missing.${RESET}"
        echo -e "${YELLOW}The existing builder would try this broken wrapper, so no build is started.${RESET}"
    fi
elif command -v gradle >/dev/null 2>&1; then
    GRADLE_MODE="system"
    echo -e "${GREEN}[OK] System Gradle found.${RESET}"
fi

if [ -z "$GRADLE_MODE" ]; then
    echo
    echo -e "${RED}ERROR: Missing or invalid build dependency.${RESET}"
    echo "No system Gradle is installed, or gradlew exists without a valid wrapper."
    echo "Include gradlew, gradle/wrapper/gradle-wrapper.jar and"
    echo "gradle/wrapper/gradle-wrapper.properties in the project ZIP."
    echo "Extracted files are kept at: $EXTRACT_DIR"
    echo -e "${RED}The original ZIP was preserved: $SELECTED_ZIP${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

SDK_PATH="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/android-sdk-staging}}"
if [ -d "$SDK_PATH" ]; then
    echo -e "${GREEN}[OK] Android SDK: $SDK_PATH${RESET}"
else
    echo -e "${YELLOW}[WARNING] Android SDK directory not found: $SDK_PATH${RESET}"
    echo "The existing build tool will report any resulting failure."
fi

echo
echo "--- Build Debug APK (delegating to tools/build-apk.sh) ---"
echo "Gradle mode: $GRADLE_MODE"
echo "Build log: $WORKSPACE/build.log"

LOG_FILE="$WORKSPACE/build.log"
printf '%s\n\n' "$PROJECT_ROOT" | bash "$BUILD_APK_SCRIPT" 2>&1 | tee "$LOG_FILE"
BUILD_STATUS="${PIPESTATUS[1]}"

echo
if [ "$BUILD_STATUS" -eq 0 ]; then
    echo -e "${GREEN}BUILD TOOL REPORTED SUCCESS.${RESET}"
else
    echo -e "${RED}BUILD FAILED. Exit status: $BUILD_STATUS${RESET}"
    echo "Review the build log above and at: $LOG_FILE"
fi

APK_LOCATION="$(grep -E '^/.*\.apk$' "$LOG_FILE" 2>/dev/null | tail -n 1)"
if [ -z "$APK_LOCATION" ] || [ ! -f "$APK_LOCATION" ]; then
    APK_LOCATION="$(find "$PROJECT_ROOT" -type f \
        -path '*/build/outputs/apk/debug/*.apk' -print 2>/dev/null | head -n 1)"
fi

echo
echo "--- Result ---"
if [ "$BUILD_STATUS" -eq 0 ] && [ -n "$APK_LOCATION" ] && [ -f "$APK_LOCATION" ]; then
    echo -e "${GREEN}APK path: $APK_LOCATION${RESET}"
elif [ "$BUILD_STATUS" -eq 0 ]; then
    echo -e "${YELLOW}Build tool reported success, but no Debug APK file was located.${RESET}"
else
    echo "No Debug APK was produced."
fi

echo "Original ZIP (preserved): $SELECTED_ZIP"
echo "Extracted project: $EXTRACT_DIR"
echo "Workspace: $WORKSPACE"

echo
read -rp "Press Enter to return..."
exit "$BUILD_STATUS"
