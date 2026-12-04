#!/data/data/com.termux/files/usr/bin/bash

# =============================================================================
# Google AI Studio APP Builder
# scripts/update_toolkit.sh
#
# Safely update THIS TOOLKIT only. Uses `git pull --ff-only`. Never touches
# user Android projects, signing keys, keystores, Android SDKs, or user data.
# Refuses to update over local uncommitted changes. Re-runs setup afterwards.
# =============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck disable=SC1091
. "$SCRIPT_DIR/lib/common.sh"

log_info "Update Toolkit"

if ! have_cmd git; then
    fail_with_help "git not found" "" "Re-run bash setup.sh to install git." || true
    exit 1
fi

if ! git -C "$PROJECT_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    fail_with_help "Not a git checkout" "$PROJECT_DIR is not a git repository." \
        "Clone from https://github.com/alaminboss22/Google-AI-Studio-APP-Builder.git instead." || true
    exit 1
fi

if ! git -C "$PROJECT_DIR" remote get-url origin >/dev/null 2>&1; then
    log_warn "No 'origin' remote configured; nothing to pull."
    exit 0
fi

# Don't clobber local edits to the toolkit.
if [[ -n "$(git -C "$PROJECT_DIR" status --porcelain 2>/dev/null)" ]]; then
    fail_with_help "Local changes in the toolkit" \
        "Uncommitted changes would risk being overwritten." \
        "Commit or stash your changes in $PROJECT_DIR, then retry. Nothing was changed." || true
    exit 1
fi

if ! network_ok; then
    fail_with_help "No network connectivity" "Cannot reach the git remote." \
        "Check your connection and retry. Nothing was changed." || true
    exit 1
fi

# Timestamped backup of the toolkit before modifying any existing file.
ensure_state_dir
ts="$(date +%Y%m%d-%H%M%S 2>/dev/null || echo unknown)"
toolkit_bak="$GAI_AB_BACKUP_ROOT/toolkit-update-$ts"
mkdir -p "$toolkit_bak"
cp -a "$PROJECT_DIR/." "$toolkit_bak/" 2>/dev/null || log_warn "Could not create full toolkit backup at $toolkit_bak"
log_dim "Toolkit backup: $toolkit_bak"

log_info "Pulling latest toolkit (fast-forward only)..."
if git -C "$PROJECT_DIR" pull --ff-only; then
    log_ok "Toolkit updated."
else
    fail_with_help "Update failed" \
        "Local branch has diverged or the remote moved." \
        "Review 'git -C \"$PROJECT_DIR\" status'. Nothing was force-pushed or deleted." || true
    exit 1
fi

# Re-apply/verify setup against the new toolkit version.
if [[ -f "$PROJECT_DIR/setup.sh" ]]; then
    log_info "Re-running setup check after update..."
    bash "$PROJECT_DIR/setup.sh" --auto || \
        log_warn "Post-update setup check reported issues; run 'bash setup.sh' to repair."
fi
