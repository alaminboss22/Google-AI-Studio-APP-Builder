#!/data/data/com.termux/files/usr/bin/bash

set -u

echo
echo "======================================"
echo "       APK SIGNATURE VERIFIER"
echo "       Developer: Al Amin"
echo "======================================"
echo

if ! command -v apksigner >/dev/null 2>&1; then
    echo "ERROR: apksigner is not installed."
    echo "Install Android build-tools first."
    read -rp "Press Enter to exit..."
    exit 1
fi

read -rp "Enter APK file path: " APK_PATH

APK_PATH="${APK_PATH/#\~/$HOME}"

if [[ ! -f "$APK_PATH" ]]; then
    echo "ERROR: APK file not found."
    echo "Path: $APK_PATH"
    read -rp "Press Enter to exit..."
    exit 1
fi

echo
echo "--- APK Signature Verification ---"
echo "File: $APK_PATH"
echo

apksigner verify --verbose --print-certs "$APK_PATH"
VERIFY_STATUS=$?

echo
if [[ "$VERIFY_STATUS" -eq 0 ]]; then
    echo "RESULT: APK SIGNATURE VALID"
else
    echo "RESULT: APK SIGNATURE INVALID"
    echo "Exit code: $VERIFY_STATUS"
fi

echo
read -rp "Press Enter to return..."
exit "$VERIFY_STATUS"
