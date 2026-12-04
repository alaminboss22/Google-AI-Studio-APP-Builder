#!/data/data/com.termux/files/usr/bin/bash

# Google AI Studio APP Builder
# Release AAB Builder
# Developer: Al Amin

set -o pipefail

CYAN='\033[1;36m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
RESET='\033[0m'

echo -e "${CYAN}"
echo "======================================"
echo " GOOGLE AI STUDIO APP BUILDER"
echo " RELEASE AAB BUILD TOOL"
echo " Developer: Al Amin"
echo "======================================"
echo -e "${RESET}"

echo
echo "Enter Android Gradle project folder."
read -rp "Project path [$PWD]: " PROJECT_PATH

PROJECT_PATH="${PROJECT_PATH:-$PWD}"
PROJECT_PATH="${PROJECT_PATH/#\~/$HOME}"

if [ ! -d "$PROJECT_PATH" ]; then
    echo -e "${RED}ERROR: Project folder not found.${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

PROJECT_PATH="$(cd "$PROJECT_PATH" 2>/dev/null && pwd)"

if [ -z "$PROJECT_PATH" ]; then
    echo -e "${RED}ERROR: Cannot access project folder.${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

echo
echo "--- Project ---"
echo "$PROJECT_PATH"

if [ -f "$PROJECT_PATH/gradlew" ]; then
    BUILD_COMMAND="wrapper"
    echo -e "${GREEN}[OK] Gradle wrapper found.${RESET}"
elif command -v gradle >/dev/null 2>&1; then
    BUILD_COMMAND="gradle"
    echo -e "${GREEN}[OK] System Gradle found.${RESET}"
else
    echo -e "${RED}ERROR: Gradle wrapper and system Gradle not found.${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

SDK_PATH="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/android-sdk-staging}}"

if [ -d "$SDK_PATH" ]; then
    export ANDROID_HOME="$SDK_PATH"
    export ANDROID_SDK_ROOT="$SDK_PATH"
    echo -e "${GREEN}[OK] Android SDK: $SDK_PATH${RESET}"
else
    echo -e "${YELLOW}[WARNING] Android SDK not found: $SDK_PATH${RESET}"
fi

echo
echo "--- Build Release AAB ---"
echo "Gradle task: bundleRelease"
echo "Release signing depends on the project's Gradle configuration."
echo "This tool will not request or store signing passwords."
echo

cd "$PROJECT_PATH" || exit 1

if [ "$BUILD_COMMAND" = "wrapper" ]; then
    bash ./gradlew bundleRelease
    BUILD_STATUS=$?
else
    gradle bundleRelease
    BUILD_STATUS=$?
fi

if [ "$BUILD_STATUS" -ne 0 ]; then
    echo
    echo -e "${RED}AAB BUILD FAILED.${RESET}"
    echo "Review the Gradle error above."
    read -rp "Press Enter to return..."
    exit "$BUILD_STATUS"
fi

echo
echo "--- Locate AAB ---"

AAB_PATH="$(find "$PROJECT_PATH" -type f -path '*/build/outputs/bundle/release/*.aab' 2>/dev/null | head -n 1)"

if [ -z "$AAB_PATH" ] || [ ! -f "$AAB_PATH" ]; then
    echo -e "${RED}Build completed, but AAB was not found.${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

DOWNLOAD_DIR="$HOME/storage/downloads"

if [ ! -d "$DOWNLOAD_DIR" ]; then
    DOWNLOAD_DIR="$HOME/storage/shared/Download"
fi

if [ -d "$DOWNLOAD_DIR" ]; then
    PROJECT_NAME="$(basename "$PROJECT_PATH" | tr ' ' '-')"
    OUTPUT_NAME="${PROJECT_NAME}-release-$(date +%Y%m%d-%H%M%S).aab"

    cp "$AAB_PATH" "$DOWNLOAD_DIR/$OUTPUT_NAME" || exit 1

    echo -e "${GREEN}AAB copied to:${RESET}"
    echo "$DOWNLOAD_DIR/$OUTPUT_NAME"
else
    echo -e "${YELLOW}Downloads folder not available.${RESET}"
    echo "AAB remains at:"
    echo "$AAB_PATH"
fi

echo
echo -e "${GREEN}AAB BUILD COMPLETE${RESET}"
read -rp "Press Enter to return..."
