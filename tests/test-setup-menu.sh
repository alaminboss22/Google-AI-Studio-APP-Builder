#!/data/data/com.termux/files/usr/bin/bash

# =============================================================================
# Google AI Studio APP Builder
# tests/test-setup-menu.sh
#
# SAFE, sandboxed tests for Main Menu [9] Setup / Install integration.
#   - toolkit is copied to a sandbox; NOTHING in the real repo is touched
#   - setup.sh inside the sandbox copy is replaced with a STUB that only logs
#     its arguments and exits with a chosen code (no real installs, no network,
#     no SDK changes, no package installs, no secrets)
#   - sandboxed empty HOME; setup state is constructed inside the sandbox
#   - automatic startup setup is skipped with GAI_AB_SKIP_SETUP=1
#
# Verifies:
#   * [9] Setup / Install is added; ALL existing menu options remain
#   * incomplete setup  -> existing setup.sh invoked (full install), no duplication
#   * completed setup   -> friendly message + Continue or safe Recheck choice
#   * recheck is verify-only (--quick; nothing changed)
#   * setup failure is graceful; menu survives; no crash; no false success
#   * missing setup.sh  -> clear error; nothing changed
# =============================================================================

set -u

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
NOVA_SRC="$REPO_DIR/nova"

TMP_BASE="${TMPDIR:-/data/data/com.termux/files/usr/tmp/opencode}"
SANDBOX="$(mktemp -d "$TMP_BASE/setup-menu-tests.XXXXXX")" || exit 1
trap 'rm -rf "$SANDBOX"' EXIT

ORIGINAL_PATH="$PATH"
PASS_COUNT=0
FAIL_COUNT=0

pass() { PASS_COUNT=$((PASS_COUNT + 1)); printf 'PASS  %s\n' "$1"; }
fail() { FAIL_COUNT=$((FAIL_COUNT + 1)); printf 'FAIL  %s\n' "$1"; }

assert_contains() { local f="$1" t="$2" l="$3"; if grep -Fq "$t" "$f" 2>/dev/null; then pass "$l"; else fail "$l (missing: $t)"; fi; }
assert_not_contains() { local f="$1" t="$2" l="$3"; if grep -Fq "$t" "$f" 2>/dev/null; then fail "$l (unexpected: $t)"; else pass "$l"; fi; }

# -----------------------------------------------------------------------------
# Build a sandboxed toolkit copy (real repo is never modified).
# -----------------------------------------------------------------------------
PROJ="$SANDBOX/proj"; mkdir -p "$PROJ"
cp -a "$REPO_DIR/." "$PROJ/"
SETUP_CALLS_LOG="$SANDBOX/setup_calls.log"

make_stub_setup() { # target-setup.sh
    cat > "$1" <<'EOF'
#!/bin/sh
# STUB setup controller for sandboxed testing. Never touches anything real.
echo "CALLED $*" >> "$SETUP_CALLS_LOG"
quiet=0; quick=0
for a in "$@"; do
  [ "$a" = "--quiet" ] && quiet=1
  [ "$a" = "--quick" ] && quick=1
done
# optional: fail only the VISIBLE recheck (--quick without --quiet)
if [ "$quick" = 1 ] && [ "$quiet" = 0 ] && [ "${STUB_RECHECK_FAIL:-0}" = 1 ]; then
    echo "stub recheck failure" >&2
    exit 1
fi
exit "${STUB_SETUP_RC:-0}"
EOF
    chmod +x "$1"
}

new_home() { local h="$SANDBOX/$1"; mkdir -p "$h"; printf '%s' "$h"; }

# run nova in sandbox; $1=home $2=input ; extra env passed after
run_nova() {
    local home="$1" input="$2"; shift 2
    printf '%b' "$input" | env -i HOME="$home" PATH="$ORIGINAL_PATH" TERM=xterm \
        GAI_AB_SKIP_SETUP=1 GAI_AB_STATE_DIR="$home/state" \
        SETUP_CALLS_LOG="$SETUP_CALLS_LOG" "$@" \
        bash "$PROJ/nova" > "$home/out.log" 2>&1
    printf '%s' "${PIPESTATUS[1]}" > "$home/rc"
}

MENU_ITEMS=(
    "[1] Build APK"
    "[2] Build AAB"
    "[3] Sign APK"
    "[4] Verify APK Signature"
    "[5] Check Build Environment"
    "[6] Pick ZIP File"
    "[7] Install / Repair Dependencies"
    "[8] Update Toolkit"
    "[9] Setup / Install"
    "[0] Exit"
)

# =============================================================================
printf '\n== Test 1: [9] Setup / Install added; all existing menu options preserved ==\n'
make_stub_setup "$PROJ/setup.sh"
H="$(new_home t1)"; : > "$SETUP_CALLS_LOG"
run_nova "$H" '0\n'
for item in "${MENU_ITEMS[@]}"; do
    assert_contains "$H/out.log" "$item" "menu item present: $item"
done
[ "$(cat "$H/rc")" = "0" ] && pass "clean exit on [0]" || fail "exit code on [0] ($(cat "$H/rc"))"
# menu options 1..8 unaffected: setup NOT invoked when not choosing [9]
if [ -s "$SETUP_CALLS_LOG" ]; then fail "setup called without choosing [9]"; else pass "setup not invoked unless [9] chosen"; fi

# =============================================================================
printf '\n== Test 2: incomplete setup -> existing setup.sh run (full install), no duplication ==\n'
H="$(new_home t2)"; : > "$SETUP_CALLS_LOG"
# no setup.state at all (fresh installation)
run_nova "$H" '9\n\n0\n'
assert_contains "$H/out.log" "SETUP / INSTALL" "setup screen shown"
assert_contains "$H/out.log" "[OK] Setup finished. Environment reloaded." "success reported only via existing setup"
calls=$(grep -c '^CALLED $' "$SETUP_CALLS_LOG" 2>/dev/null || echo 0)
[ "$calls" -eq 1 ] && pass "existing setup.sh invoked once with no extra args (full automatic setup)" || { fail "setup.sh full-install invocation count=$calls"; cat "$SETUP_CALLS_LOG"; }
assert_not_contains "$SETUP_CALLS_LOG" "CALLED --repair" "not repair mode"
# no silent verify attempted when setup state absent
assert_not_contains "$SETUP_CALLS_LOG" "CALLED --quick" "no pre-verify when not previously completed"

# =============================================================================
printf '\n== Test 3: setup already completed -> friendly message + Continue ==\n'
H="$(new_home t3)"; : > "$SETUP_CALLS_LOG"
mkdir -p "$H/state"; printf 'SETUP_COMPLETED=1\nSETUP_VERSION=1\n' > "$H/state/setup.state"
run_nova "$H" '9\n\n\n0\n'
assert_contains "$H/out.log" "[OK] Setup is already completed." "friendly already-completed message"
assert_contains "$H/out.log" "nothing was changed" "reassurance nothing changed"
assert_contains "$H/out.log" "[Enter] Continue to main menu" "continue choice offered"
assert_contains "$H/out.log" "[r]     Recheck environment (safe; nothing is changed)" "recheck choice offered"
assert_contains "$H/out.log" "Continuing..." "continue path taken"
assert_not_contains "$SETUP_CALLS_LOG" "CALLED --repair" "no repair invoked"
if grep -Eq '^CALLED $' "$SETUP_CALLS_LOG"; then fail "full setup invoked despite completed setup"; else pass "no full re-install when setup complete"; fi
# safe silent verification used before claiming completion
assert_contains "$SETUP_CALLS_LOG" "CALLED --quick --quiet" "safe silent verify before claiming completion"

# =============================================================================
printf '\n== Test 4: setup already completed -> safe Recheck ==\n'
H="$(new_home t4)"; : > "$SETUP_CALLS_LOG"
mkdir -p "$H/state"; printf 'SETUP_COMPLETED=1\n' > "$H/state/setup.state"
run_nova "$H" '9\nr\n\n0\n'
assert_contains "$H/out.log" "Rechecking environment (verify only; nothing will be changed)..." "recheck started"
assert_contains "$H/out.log" "[OK] Environment recheck passed." "recheck passed"
assert_contains "$SETUP_CALLS_LOG" "CALLED --quick" "recheck uses verify-only --quick"
assert_not_contains "$SETUP_CALLS_LOG" "CALLED --repair" "recheck does not repair"
if grep -Eq '^CALLED $' "$SETUP_CALLS_LOG"; then fail "recheck triggered full re-install"; else pass "recheck changes nothing / no full install"; fi

# =============================================================================
printf '\n== Test 5: recheck failure is graceful + safe ==\n'
H="$(new_home t5)"; : > "$SETUP_CALLS_LOG"
mkdir -p "$H/state"; printf 'SETUP_COMPLETED=1\n' > "$H/state/setup.state"
run_nova "$H" '9\nr\n\n0\n' STUB_RECHECK_FAIL=1
assert_contains "$H/out.log" "[WARN] Environment recheck reported problems" "recheck failure warned"
assert_contains "$H/out.log" "Nothing was changed." "nothing-changed message"
assert_contains "$H/out.log" "Goodbye!" "menu still usable after recheck failure"
[ "$(cat "$H/rc")" = "0" ] && pass "launcher survives recheck failure" || fail "launcher crashed on recheck failure"

# =============================================================================
printf '\n== Test 6: setup failure (incomplete) is graceful ==\n'
H="$(new_home t6)"; : > "$SETUP_CALLS_LOG"
run_nova "$H" '9\n\n0\n' STUB_SETUP_RC=1
assert_contains "$H/out.log" "[ERROR] Setup did not complete" "clear error on setup failure"
assert_contains "$H/out.log" "Nothing existing was deleted, renamed, or overwritten." "safety reassurance"
assert_contains "$H/out.log" "What to do next:" "actionable guidance"
assert_not_contains "$H/out.log" "[OK] Setup finished" "no false success on failure"
assert_contains "$H/out.log" "Goodbye!" "menu still usable after setup failure"
[ "$(cat "$H/rc")" = "0" ] && pass "launcher survives setup failure" || fail "launcher crashed on setup failure"

# =============================================================================
printf '\n== Test 7: completed-state but no longer verifies -> safe re-setup ==\n'
H="$(new_home t7)"; : > "$SETUP_CALLS_LOG"
mkdir -p "$H/state"; printf 'SETUP_COMPLETED=1\n' > "$H/state/setup.state"
run_nova "$H" '9\n\n0\n' STUB_SETUP_RC=1
assert_contains "$H/out.log" "[WARN] Setup was completed before" "stale completion detected"
assert_contains "$H/out.log" "no longer passes verification" "honest report"
assert_contains "$H/out.log" "[ERROR] Setup did not complete" "failure shown if re-setup fails"
if grep -Eq '^CALLED $' "$SETUP_CALLS_LOG"; then pass "existing setup re-run safely"; else fail "existing setup not re-run"; fi

# =============================================================================
printf '\n== Test 8: setup.sh missing -> clear error, nothing changed ==\n'
PROJ2="$SANDBOX/proj_no_setup"; mkdir -p "$PROJ2"
cp -a "$REPO_DIR/." "$PROJ2/"
rm -f "$PROJ2/setup.sh"   # sandboxed copy only; real repo untouched
H="$(new_home t8)"
printf '9\n\n0\n' | env -i HOME="$H" PATH="$ORIGINAL_PATH" TERM=xterm \
    GAI_AB_SKIP_SETUP=1 GAI_AB_STATE_DIR="$H/state" \
    bash "$PROJ2/nova" > "$H/out.log" 2>&1
rc=$?
assert_contains "$H/out.log" "[ERROR] Setup controller not found" "missing setup.sh error"
assert_contains "$H/out.log" "nothing was changed" "safety message"
assert_contains "$H/out.log" "Goodbye!" "menu still usable"
[ "$rc" -eq 0 ] && pass "launcher survives missing setup.sh" || fail "launcher crashed on missing setup.sh"

# =============================================================================
printf '\n== Summary ==\n'
printf 'Passed: %d  Failed: %d\n' "$PASS_COUNT" "$FAIL_COUNT"
[ "$FAIL_COUNT" -eq 0 ]
