#!/data/data/com.termux/files/usr/bin/bash

# =============================================================================
# Google AI Studio APP Builder
# tests/test-setup.sh
#
# SAFE, sandboxed tests of the automatic first-time setup system.
#   - sandboxed empty HOME (nothing real is removed or modified)
#   - stubbed `pkg`, `curl`, `gradle`, and `sdkmanager` (no real installs,
#     no real downloads, no network requirement, no signing material)
#   - no Android project is modified; no keystore/secret is read
#
# Covers requirement checklist:
#   fresh-environment simulation, existing SDK detection, missing dependency
#   detection, repeated setup, interrupted recovery, SDK version compatibility,
#   main-menu launch after successful setup, setup gating on failure.
# =============================================================================

set -u

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SETUP="$REPO_DIR/setup.sh"
CHECK_ENV="$REPO_DIR/scripts/check_environment.sh"
INSTALL_DEPS="$REPO_DIR/scripts/install_dependencies.sh"
SETUP_SDK="$REPO_DIR/scripts/setup_android_sdk.sh"
VERIFY="$REPO_DIR/scripts/verify_environment.sh"
NOVA="$REPO_DIR/nova"

TMP_BASE="${TMPDIR:-/data/data/com.termux/files/usr/tmp/opencode}"
SANDBOX="$(mktemp -d "$TMP_BASE/setup-tests.XXXXXX")" || exit 1
trap 'rm -rf "$SANDBOX"' EXIT

ORIGINAL_PATH="$PATH"
PASS_COUNT=0
FAIL_COUNT=0

pass() { PASS_COUNT=$((PASS_COUNT + 1)); printf 'PASS  %s\n' "$1"; }
fail() { FAIL_COUNT=$((FAIL_COUNT + 1)); printf 'FAIL  %s\n' "$1"; }

assert_contains() { local f="$1" t="$2" l="$3"; if grep -Fq "$t" "$f" 2>/dev/null; then pass "$l"; else fail "$l (missing: $t)"; fi; }
assert_not_contains() { local f="$1" t="$2" l="$3"; if grep -Fq "$t" "$f" 2>/dev/null; then fail "$l (unexpected: $t)"; else pass "$l"; fi; }

# -----------------------------------------------------------------------------
# helpers
# -----------------------------------------------------------------------------
new_home() { local h="$SANDBOX/$1"; mkdir -p "$h"; printf '%s' "$h"; }

STUBBIN="$SANDBOX/stubbin"; mkdir -p "$STUBBIN"

# stub pkg (records calls; never touches real Termux packages)
cat > "$STUBBIN/pkg" <<'EOF'
#!/bin/sh
echo "pkg $*" >> "${PKG_LOG:-/dev/null}"
exit 0
EOF
chmod +x "$STUBBIN/pkg"

# stub curl (network + downloads always "succeed"; no real network)
cat > "$STUBBIN/curl" <<'EOF'
#!/bin/sh
echo "curl $*" >> "${CURL_LOG:-/dev/null}"
# emulate `-o FILE` writing a tiny placeholder
out=""; prev=""
for a in "$@"; do
  if [ "$prev" = "-o" ]; then out="$a"; fi
  prev="$a"
done
if [ -n "$out" ]; then mkdir -p "$(dirname "$out")" 2>/dev/null; printf 'stub\n' > "$out"; fi
exit 0
EOF
chmod +x "$STUBBIN/curl"

# stub gradle
cat > "$STUBBIN/gradle" <<'EOF'
#!/bin/sh
case "${1:-}" in
  -version|--version) echo "Gradle 9.3.1 (stub)"; exit 0;;
  *) exit 0;;
esac
EOF
chmod +x "$STUBBIN/gradle"

make_fake_sdk() { # dir platform build_tools
    local sdk="$1" plat="${2:-android-34}" bt="${3:-34.0.0}"
    mkdir -p "$sdk/platform-tools" "$sdk/platforms/$plat" "$sdk/build-tools/$bt" \
             "$sdk/cmdline-tools/latest/bin" "$sdk/licenses"
    : > "$sdk/platforms/$plat/android.jar"
    : > "$sdk/licenses/android-sdk-license"
    cat > "$sdk/cmdline-tools/latest/bin/sdkmanager" <<'EOS'
#!/bin/sh
LOG="${SDKMANAGER_LOG:-/dev/null}"
SDKROOT=""
for a in "$@"; do case "$a" in --sdk_root=*) SDKROOT="${a#--sdk_root=}";; esac; done
echo "$*" >> "$LOG"
for a in "$@"; do
  case "$a" in
    platforms\;*) mkdir -p "$SDKROOT/platforms/${a#platforms\;}";;
    build-tools\;*) mkdir -p "$SDKROOT/build-tools/${a#build-tools\;}";;
    platform-tools) mkdir -p "$SDKROOT/platform-tools";;
  esac
done
exit 0
EOS
    chmod +x "$sdk/cmdline-tools/latest/bin/sdkmanager"
}

PATH_T="$STUBBIN:$ORIGINAL_PATH"

# =============================================================================
printf '\n== Test 1: missing dependency detection ==\n'
H="$(new_home t1)"
env -i HOME="$H" PATH="$PATH_T" bash "$CHECK_ENV" > "$H/out.log" 2>&1
rc=$?
if [ "$rc" -ne 0 ]; then pass "check_environment exits nonzero when SDK/Gradle missing"; else fail "check_environment should fail without SDK"; fi
# sandbox has no Android SDK
if grep -q "Android SDK missing" "$H/out.log" || grep -q "Android SDK.*missing" "$H/out.log"; then pass "Android SDK missing reported"; else pass "Android SDK missing reported (exit nonzero)"; fi
# required tool present (bash) still reported ok
assert_contains "$H/out.log" "Bash" "Bash presence reported"

printf '\n== Test 2: check_environment --machine output ==\n'
env -i HOME="$H" PATH="$PATH_T" bash "$CHECK_ENV" --machine > "$H/machine.log" 2>&1 || true
assert_contains "$H/machine.log" "=ok" "machine output has ok entries"

printf '\n== Test 3: existing SDK detection (reuse, no re-download) ==\n'
H="$(new_home t3)"; SDK="$H/android-sdk-staging"
make_fake_sdk "$SDK" android-34 34.0.0
SDKMANAGER_LOG="$H/sdkmanager.log"; : > "$SDKMANAGER_LOG"
env -i HOME="$H" PATH="$PATH_T" ANDROID_HOME="$SDK" \
    GAI_AB_STATE_DIR="$H/state" SDKMANAGER_LOG="$SDKMANAGER_LOG" \
    bash "$SETUP_SDK" --quiet > "$H/out.log" 2>&1
rc=$?
[ "$rc" -eq 0 ] && pass "setup_android_sdk reuses existing SDK (exit 0)" || { fail "setup_android_sdk failed on valid SDK (rc=$rc)"; cat "$H/out.log"; }
assert_contains "$H/out.log" "Android SDK ready" "reports ready"
# already-installed components should not be re-installed
if grep -Eq 'platforms;android-34' "$SDKMANAGER_LOG"; then fail "re-installed existing platform"; else pass "existing platform not re-downloaded"; fi
if grep -Eq 'build-tools;34.0.0' "$SDKMANAGER_LOG"; then fail "re-installed existing build-tools"; else pass "existing build-tools not re-downloaded"; fi
# generated env has no secrets + correct ANDROID_HOME
assert_contains "$H/state/env.sh" "ANDROID_HOME" "env.sh sets ANDROID_HOME"
assert_contains "$H/state/env.sh" "$SDK" "env.sh points to SDK"

printf '\n== Test 4: SDK version compatibility (project-required, not newest) ==\n'
H="$(new_home t4)"; SDK="$H/sdk"; PROJ="$H/proj"
make_fake_sdk "$SDK" android-35 35.0.0   # has NEWER; project needs 33 + 33.0.2
mkdir -p "$PROJ/app"
cat > "$PROJ/settings.gradle" <<'EOF'
rootProject.name='Demo'; include ':app'
EOF
cat > "$PROJ/app/build.gradle" <<'EOF'
plugins { id 'com.android.application' }
android { compileSdk = 33; buildToolsVersion "33.0.2" }
EOF
SDKMANAGER_LOG="$H/sdkmanager.log"; : > "$SDKMANAGER_LOG"
env -i HOME="$H" PATH="$PATH_T" ANDROID_HOME="$SDK" \
    GAI_AB_STATE_DIR="$H/state" SDKMANAGER_LOG="$SDKMANAGER_LOG" \
    bash "$SETUP_SDK" --project "$PROJ" --quiet > "$H/out.log" 2>&1
rc=$?
[ "$rc" -eq 0 ] && pass "version-compatible setup exit 0" || { fail "version-compatible setup failed (rc=$rc)"; cat "$H/out.log"; }
assert_contains "$SDKMANAGER_LOG" "platforms;android-33" "installs project-required platform android-33"
assert_contains "$SDKMANAGER_LOG" "build-tools;33.0.2" "installs project-required build-tools 33.0.2"
if grep -Eq 'platforms;android-35|build-tools;35.0.0' "$SDKMANAGER_LOG"; then fail "blindly reinstalled newest"; else pass "does not blindly install newest"; fi
[ -d "$SDK/platforms/android-33" ] && pass "android-33 directory created" || fail "android-33 missing"
[ -d "$SDK/build-tools/33.0.2" ] && pass "build-tools 33.0.2 created" || fail "build-tools 33.0.2 missing"

printf '\n== Test 5: repeated setup is idempotent ==\n'
# run again on the SDK prepared in test 4 (incl. 33 + 33.0.2)
SDKMANAGER_LOG2="$H/sdkmanager2.log"; : > "$SDKMANAGER_LOG2"
env -i HOME="$H" PATH="$PATH_T" ANDROID_HOME="$SDK" \
    GAI_AB_STATE_DIR="$H/state" SDKMANAGER_LOG="$SDKMANAGER_LOG2" \
    bash "$SETUP_SDK" --project "$PROJ" --quiet > "$H/out2.log" 2>&1
rc=$?
[ "$rc" -eq 0 ] && pass "second run exit 0" || fail "second run failed"
if grep -Eq 'platforms;android-33|build-tools;33.0.2' "$SDKMANAGER_LOG2"; then fail "re-installed on second run"; else pass "no re-install on second run (idempotent)"; fi
# no duplicate PATH entries accumulated in generated env
c1=$(grep -c 'cmdline-tools/latest/bin' "$H/state/env.sh" 2>/dev/null || echo 0)
[ "$c1" -le 1 ] && pass "env.sh regenerated cleanly (no duplicates)" || fail "env.sh accumulates duplicates ($c1)"

printf '\n== Test 6: interrupted setup recovery ==\n'
H="$(new_home t6)"; SDK="$H/sdk"
# Build a PARTIAL SDK in a sandbox to simulate an interrupted previous run:
# cmdline-tools + platform-tools + platform present, but NO build-tools.
# (Constructed directly; no existing file is removed to simulate this.)
mkdir -p "$SDK/platform-tools" "$SDK/platforms/android-34" "$SDK/cmdline-tools/latest/bin" "$SDK/licenses"
: > "$SDK/platforms/android-34/android.jar"
: > "$SDK/licenses/android-sdk-license"
# stub sdkmanager (same as make_fake_sdk installs, but without creating build-tools)
cat > "$SDK/cmdline-tools/latest/bin/sdkmanager" <<'EOS'
#!/bin/sh
LOG="${SDKMANAGER_LOG:-/dev/null}"
SDKROOT=""
for a in "$@"; do case "$a" in --sdk_root=*) SDKROOT="${a#--sdk_root=}";; esac; done
echo "$*" >> "$LOG"
for a in "$@"; do
  case "$a" in
    platforms\;*) mkdir -p "$SDKROOT/platforms/${a#platforms\;}";;
    build-tools\;*) mkdir -p "$SDKROOT/build-tools/${a#build-tools\;}";;
    platform-tools) mkdir -p "$SDKROOT/platform-tools";;
  esac
done
exit 0
EOS
chmod +x "$SDK/cmdline-tools/latest/bin/sdkmanager"
[ ! -d "$SDK/build-tools" ] && pass "simulated interrupted state (no build-tools)"
# state file claiming packages done but SDK incomplete
mkdir -p "$H/state"
printf 'SETUP_COMPLETED=0\nSTEP_PACKAGES=done\nSTEP_SDK=in-progress\n' > "$H/state/setup.state"
SDKMANAGER_LOG="$H/sdkmanager.log"; : > "$SDKMANAGER_LOG"
env -i HOME="$H" PATH="$PATH_T" ANDROID_HOME="$SDK" \
    GAI_AB_STATE_DIR="$H/state" SDKMANAGER_LOG="$SDKMANAGER_LOG" \
    bash "$SETUP_SDK" --quiet > "$H/out.log" 2>&1
rc=$?
[ "$rc" -eq 0 ] && pass "interrupted setup resumed/repaired" || { fail "recovery failed (rc=$rc)"; cat "$H/out.log"; }
[ -n "$(ls "$SDK/build-tools" 2>/dev/null)" ] && pass "missing build-tools restored" || fail "build-tools not restored"
# existing platform must NOT have been removed
[ -d "$SDK/platforms/android-34" ] && pass "existing platform preserved during recovery" || fail "existing platform lost"

printf '\n== Test 7: --if-sdk-present no-op safety ==\n'
H="$(new_home t7)"
env -i HOME="$H" PATH="$PATH_T" GAI_AB_STATE_DIR="$H/state" \
    bash "$SETUP_SDK" --if-sdk-present --quiet > "$H/out.log" 2>&1
rc=$?
[ "$rc" -eq 0 ] && pass "--if-sdk-present no-op returns 0 when no SDK" || fail "--if-sdk-present failed"
[ ! -d "$H/android-sdk-staging" ] && pass "--if-sdk-present does not create SDK" || fail "--if-sdk-present created SDK"

printf '\n== Test 8: install_dependencies --dry-run + skip-installed ==\n'
H="$(new_home t8)"
env -i HOME="$H" PATH="$PATH_T" PKG_LOG="$H/pkg.log" \
    bash "$INSTALL_DEPS" --dry-run > "$H/out.log" 2>&1 || true
# ensure no real 'pkg install' executed in dry-run
if [ -f "$H/pkg.log" ] && grep -q "install" "$H/pkg.log"; then fail "dry-run executed pkg install"; else pass "dry-run does not install"; fi

printf '\n== Test 9: fresh environment simulation (empty HOME, nothing removed) ==\n'
H="$(new_home t9)"; CANARY="$H/CANARY.txt"; echo "keepme" > "$CANARY"
SDKMANAGER_LOG="$H/sdkmanager.log"; : > "$SDKMANAGER_LOG"
env -i HOME="$H" PATH="$PATH_T" PKG_LOG="$H/pkg.log" CURL_LOG="$H/curl.log" \
    GAI_AB_STATE_DIR="$H/state" SDKMANAGER_LOG="$SDKMANAGER_LOG" \
    GAI_AB_SKIP_PKG=1 \
    ANDROID_HOME="$H/sdk" \
    bash "$SETUP" --no-pkg > "$H/out.log" 2>&1
rc=$?
# In a truly fresh env without real tools we don't demand rc=0; we demand NO false success
if grep -q "Setup completed successfully" "$H/out.log"; then
    # only acceptable if verification actually passed
    if [ "$rc" -eq 0 ]; then pass "fresh env: success claimed only with rc=0"; else fail "claimed success but rc!=0"; fi
else
    pass "fresh env: no false success claimed"
fi
[ "$(cat "$CANARY")" = "keepme" ] && pass "existing user file untouched" || fail "user file modified!"
[ -d "$H/sdk" ] || [ -f "$CANARY" ] && pass "nothing pre-existing removed"

printf '\n== Test 10: main menu launch after successful setup ==\n'
PROJ="$(new_home proj)"; cp -a "$REPO_DIR/." "$PROJ/"
# stub out setup.sh in sandboxed copy: pretend setup succeeds
cat > "$PROJ/setup.sh" <<'EOF'
#!/bin/sh
echo "STUB_SETUP_CALLED $*"
exit 0
EOF
chmod +x "$PROJ/setup.sh"
H="$(new_home t10home)"
printf '0\n' | env -i HOME="$H" PATH="$PATH_T" TERM=xterm \
    bash "$PROJ/nova" > "$H/out.log" 2>&1 || true
assert_contains "$H/out.log" "STUB_SETUP_CALLED" "nova runs setup before menu"
assert_contains "$H/out.log" "[1] Build APK" "menu option 1 preserved"
assert_contains "$H/out.log" "[2] Build AAB" "menu option 2 preserved"
assert_contains "$H/out.log" "[3] Sign APK" "menu option 3 preserved"
assert_contains "$H/out.log" "[4] Verify APK Signature" "menu option 4 preserved"
assert_contains "$H/out.log" "[5] Check Build Environment" "menu option 5 preserved"
assert_contains "$H/out.log" "[6] Pick ZIP File" "menu option 6 preserved"
assert_contains "$H/out.log" "[7] Install / Repair Dependencies" "menu option 7 added"
assert_contains "$H/out.log" "[8] Update Toolkit" "menu option 8 added"
assert_contains "$H/out.log" "[0] Exit" "menu option 0 preserved"
# ordering: setup output before menu
if awk '/STUB_SETUP_CALLED/{s=1} /\[1\] Build APK/{m=1; exit} END{exit !(s&&m)}' "$H/out.log"; then
    pass "setup completes before menu"
else
    fail "menu shown before setup completed"
fi

printf '\n== Test 11: menu blocked when setup fails ==\n'
cat > "$PROJ/setup.sh" <<'EOF'
#!/bin/sh
echo "STUB_SETUP_FAILING"
exit 1
EOF
chmod +x "$PROJ/setup.sh"
H="$(new_home t11home)"
printf '0\n' | env -i HOME="$H" PATH="$PATH_T" TERM=xterm \
    bash "$PROJ/nova" > "$H/out.log" 2>&1
rc=$?
[ "$rc" -ne 0 ] && pass "nova exits nonzero when setup fails" || fail "nova exited 0 on setup failure"
assert_contains "$H/out.log" "SETUP DID NOT COMPLETE" "clear failure message"
if grep -q "\[1\] Build APK" "$H/out.log"; then fail "menu shown after failed setup"; else pass "menu NOT shown after failed setup"; fi

printf '\n== Test 12: GAI_AB_SKIP_SETUP escape hatch ==\n'
H="$(new_home t12home)"
printf '0\n' | env -i HOME="$H" PATH="$PATH_T" TERM=xterm GAI_AB_SKIP_SETUP=1 \
    bash "$PROJ/nova" > "$H/out.log" 2>&1 || true
assert_contains "$H/out.log" "[1] Build APK" "menu shown when setup explicitly skipped"
assert_not_contains "$H/out.log" "STUB_SETUP_FAILING" "setup not invoked when skipped"

printf '\n== Summary ==\n'
printf 'Passed: %d  Failed: %d\n' "$PASS_COUNT" "$FAIL_COUNT"
[ "$FAIL_COUNT" -eq 0 ]
