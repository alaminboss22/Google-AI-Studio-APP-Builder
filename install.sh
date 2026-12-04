#!/data/data/com.termux/files/usr/bin/bash

set -u

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo
echo "======================================"
echo " GOOGLE AI STUDIO APP BUILDER"
echo " Installer | Developer: Al Amin"
echo "======================================"
echo

if [[ ! -f "$PROJECT_DIR/nova" || ! -d "$PROJECT_DIR/tools" ]]; then
    echo "ERROR: Project files are missing."
    exit 1
fi

echo "--- Preparing toolkit ---"

chmod +x "$PROJECT_DIR/nova" || exit 1

# Automatic first-time setup controller
if [[ -f "$PROJECT_DIR/setup.sh" ]]; then
    chmod +x "$PROJECT_DIR/setup.sh" || exit 1
fi

for script in "$PROJECT_DIR"/tools/*.sh; do
    [[ -f "$script" ]] || continue
    chmod +x "$script" || exit 1
done

# Modular setup system
for script in "$PROJECT_DIR"/scripts/*.sh "$PROJECT_DIR"/scripts/lib/*.sh; do
    [[ -f "$script" ]] || continue
    chmod +x "$script" || exit 1
done

echo "PASS: Launcher, tools, and setup scripts are executable."
echo
echo "Project location:"
echo "$PROJECT_DIR"
echo
echo "You can start the toolkit with:"
echo "  bash \"$PROJECT_DIR/nova\"      # launcher runs automatic setup first"
echo
echo "Or run automatic setup on its own:"
echo "  bash \"$PROJECT_DIR/setup.sh\"   # detect + install everything + verify"
echo

read -rp "Create a Termux command shortcut? [y/N]: " answer

case "$answer" in
    y|Y|yes|YES)
        PREFIX_PATH="${PREFIX:-/data/data/com.termux/files/usr}"
        BIN_DIR="$PREFIX_PATH/bin"
        SHORTCUT="$BIN_DIR/google-ai-studio-app-builder"

        if [[ ! -d "$BIN_DIR" ]]; then
            echo "ERROR: Termux bin directory not found:"
            echo "$BIN_DIR"
            exit 1
        fi

        if [[ -e "$SHORTCUT" || -L "$SHORTCUT" ]]; then
            echo "WARNING: Shortcut already exists."
            echo "Not overwriting:"
            echo "$SHORTCUT"
            echo
            echo "Start using:"
            echo "  bash \"$PROJECT_DIR/nova\""
        else
            if ln -s "$PROJECT_DIR/nova" "$SHORTCUT"; then
                echo "PASS: Shortcut created."
                echo
                echo "Run the toolkit using:"
                echo "  google-ai-studio-app-builder"
            else
                echo "ERROR: Could not create shortcut."
                exit 1
            fi
        fi
        ;;
    *)
        echo "Shortcut skipped."
        ;;
esac

echo
echo "Installer finished."
