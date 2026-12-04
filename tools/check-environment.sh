#!/data/data/com.termux/files/usr/bin/bash

# Google AI Studio APP Builder
# Build Environment Checker
# Developer: Al Amin

set +e

CYAN='\033[1;36m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
RESET='\033[0m'

PASS=0
WARN=0
FAIL=0

check_command() {
    local name="$1"
    local command_name="$2"

    if command -v "$command_name" >/dev/null 2>&1; then
        echo -e "${GREEN}[OK]${RESET} $name: $(command -v "$command_name")"
        PASS=$((PASS + 1))
    else
        echo -e "${RED}[MISSING]${RESET} $name"
        FAIL=$((FAIL + 1))
    fi
}

check_path() {
    local name="$1"
    local path="$2"

    if [ -e "$path" ]; then
        echo -e "${GREEN}[OK]${RESET} $name: $path"
        PASS=$((PASS + 1))
    else
        echo -e "${YELLOW}[NOT FOUND]${RESET} $name: $path"
        WARN=$((WARN + 1))
    fi
}

echo -e "${CYAN}"
echo "======================================"
echo " GOOGLE AI STUDIO APP BUILDER"
echo " BUILD ENVIRONMENT CHECK"
echo " Developer: Al Amin"
echo "======================================"
echo -e "${RESET}"

echo
echo "--- Basic Tools ---"
check_command "Bash" bash
check_command "Git" git
check_command "Java" java
check_command "Gradle" gradle
check_command "Zip" zip
check_command "Unzip" unzip

echo
echo "--- Android Build Tools ---"
check_command "AAPT2" aapt2
check_command "APK Signer" apksigner
check_command "Keytool" keytool

echo
echo "--- Java Information ---"
if command -v java >/dev/null 2>&1; then
    java -version 2>&1 | head -n 3
fi

echo
echo "--- Android SDK ---"
echo "ANDROID_HOME: ${ANDROID_HOME:-Not set}"
echo "ANDROID_SDK_ROOT: ${ANDROID_SDK_ROOT:-Not set}"

if [ -n "${ANDROID_HOME:-}" ]; then
    check_path "ANDROID_HOME directory" "$ANDROID_HOME"
elif [ -n "${ANDROID_SDK_ROOT:-}" ]; then
    check_path "ANDROID_SDK_ROOT directory" "$ANDROID_SDK_ROOT"
else
    check_path "Common Android SDK location" "$HOME/android-sdk-staging"
fi

echo
echo "--- Termux ---"
echo "PREFIX: ${PREFIX:-Not set}"
echo "HOME: $HOME"

echo
echo "--- Summary ---"
echo -e "${GREEN}Available:${RESET} $PASS"
echo -e "${YELLOW}Warnings:${RESET}  $WARN"
echo -e "${RED}Missing:${RESET}   $FAIL"

echo
if [ "$FAIL" -eq 0 ]; then
    echo -e "${GREEN}Environment check completed.${RESET}"
else
    echo -e "${YELLOW}Some tools are missing. Review the report above.${RESET}"
fi

echo
read -rp "Press Enter to return..."
