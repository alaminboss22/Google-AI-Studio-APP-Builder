#!/data/data/com.termux/files/usr/bin/bash

# Google AI Studio APP Builder
# APK Signer Tool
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
echo " APK SIGNER TOOL"
echo " Developer: Al Amin"
echo "======================================"
echo -e "${RESET}"

if ! command -v apksigner >/dev/null 2>&1; then
    echo -e "${RED}ERROR: apksigner is not installed.${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

echo
echo "Enter your keystore file path."
echo "Example: $HOME/my-upload-key.jks"
read -rp "Keystore path: " KEYSTORE_PATH

KEYSTORE_PATH="${KEYSTORE_PATH/#\~/$HOME}"

if [ ! -f "$KEYSTORE_PATH" ]; then
    echo -e "${RED}ERROR: Keystore file not found.${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

echo
read -rp "Keystore alias: " KEY_ALIAS

if [ -z "$KEY_ALIAS" ]; then
    echo -e "${RED}ERROR: Alias cannot be empty.${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

echo
echo "Enter unsigned or existing APK file path."
read -rp "APK path: " APK_PATH

APK_PATH="${APK_PATH/#\~/$HOME}"

if [ ! -f "$APK_PATH" ]; then
    echo -e "${RED}ERROR: APK file not found.${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

if ! unzip -t "$APK_PATH" >/dev/null 2>&1; then
    echo -e "${RED}ERROR: File is not a valid APK/ZIP archive.${RESET}"
    read -rp "Press Enter to return..."
    exit 1
fi

DOWNLOAD_DIR="$HOME/storage/downloads"

if [ ! -d "$DOWNLOAD_DIR" ]; then
    DOWNLOAD_DIR="$HOME/storage/shared/Download"
fi

if [ ! -d "$DOWNLOAD_DIR" ]; then
    echo -e "${RED}ERROR: Termux Downloads folder is unavailable.${RESET}"
    echo "Run termux-setup-storage and allow storage access."
    read -rp "Press Enter to return..."
    exit 1
fi

APK_NAME="$(basename "$APK_PATH" .apk)"
OUTPUT_PATH="$DOWNLOAD_DIR/${APK_NAME}-signed-$(date +%Y%m%d-%H%M%S).apk"

echo
echo "--- Signing APK ---"
echo "Original APK will not be modified."
echo "Output: $OUTPUT_PATH"
echo
echo "apksigner will securely prompt for keystore/key passwords."
echo "Do not share your passwords."

apksigner sign \
    --ks "$KEYSTORE_PATH" \
    --ks-key-alias "$KEY_ALIAS" \
    --out "$OUTPUT_PATH" \
    "$APK_PATH"

SIGN_STATUS=$?

if [ "$SIGN_STATUS" -ne 0 ]; then
    rm -f "$OUTPUT_PATH"
    echo
    echo -e "${RED}APK SIGNING FAILED.${RESET}"
    echo "Check keystore, alias, and password."
    read -rp "Press Enter to return..."
    exit "$SIGN_STATUS"
fi

echo
echo "--- Verify signed APK ---"

if apksigner verify --verbose "$OUTPUT_PATH"; then
    echo
    echo -e "${GREEN}APK SIGNED AND VERIFIED${RESET}"
    echo "Saved at:"
    echo "$OUTPUT_PATH"
else
    echo -e "${RED}Signature verification failed.${RESET}"
    echo "The output file was not deleted; inspect it before use."
    read -rp "Press Enter to return..."
    exit 1
fi

echo
read -rp "Press Enter to return..."
