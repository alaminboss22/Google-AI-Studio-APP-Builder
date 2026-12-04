#!/data/data/com.termux/files/usr/bin/bash

# Google AI Studio APP Builder
# Regression tests for the ZIP picker / ZIP-to-APK workflow.
#
# All APK builds in this suite are SIMULATED by a stub gradlew that writes a
# small placeholder file. No real Gradle build and no real APK is produced.
# A temporary sandboxed HOME is used so no project or personal file is touched.

set -u

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PICK_ZIP="$REPO_DIR/tools/pick-zip.sh"
NOVA="$REPO_DIR/nova"

TMP_BASE="${TMPDIR:-/data/data/com.termux/files/usr/tmp/opencode}"
SANDBOX="$(mktemp -d "$TMP_BASE/zip-picker-tests.XXXXXX")" || exit 1
trap 'rm -rf "$SANDBOX"' EXIT

ORIGINAL_PATH="$PATH"
FIXTURES="$SANDBOX/fixtures"
PASS_COUNT=0
FAIL_COUNT=0

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf 'PASS  %s\n' "$1"
}

fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'FAIL  %s\n' "$1"
}

assert_contains() {
    local file="$1" text="$2" label="$3"
    if grep -Fq "$text" "$file" 2>/dev/null; then
        pass "$label"
    else
        fail "$label (expected text not found: $text)"
    fi
}

assert_not_contains() {
    local file="$1" text="$2" label="$3"
    if grep -Fq "$text" "$file" 2>/dev/null; then
        fail "$label (unexpected text found: $text)"
    else
        pass "$label"
    fi
}

assert_status() {
    local home="$1" expected="$2" label="$3"
    local actual
    actual="$(cat "$home/status" 2>/dev/null)"
    if [ "$actual" = "$expected" ]; then
        pass "$label"
    else
        fail "$label (expected exit $expected, got $actual)"
    fi
}

assert_file_exists() {
    local file="$1" label="$2"
    if [ -f "$file" ]; then
        pass "$label"
    else
        fail "$label (missing file: $file)"
    fi
}

assert_no_file() {
    local pattern="$1" label="$2"
    if find "$SANDBOX" -name "$pattern" -print -quit 2>/dev/null | grep -q .; then
        fail "$label (file created: $pattern)"
    else
        pass "$label"
    fi
}

new_home() {
    local home="$SANDBOX/homes/$1"
    mkdir -p "$home/storage/downloads"
    printf '%s\n' "$home"
}

make_cancel_bin() {
    local bin="$1"
    mkdir -p "$bin"
    cat > "$bin/termux-storage-get" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
exit 1
EOF
    chmod +x "$bin/termux-storage-get"
}

make_picker_bin() {
    local bin="$1"
    mkdir -p "$bin"
    cat > "$bin/termux-storage-get" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
# Simulates the native picker: copy a chosen fixture to the requested path.
[ -n "${FAKE_PICKER_SOURCE:-}" ] || exit 1
cp "$FAKE_PICKER_SOURCE" "$1" || exit 1
EOF
    chmod +x "$bin/termux-storage-get"
}

make_fixed_date_bin() {
    local bin="$1"
    make_cancel_bin "$bin"
    cat > "$bin/date" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
echo 20991231-235959
EOF
    chmod +x "$bin/date"
}

run_tool() {
    local home="$1" bin="$2" input="$3" target="$4"
    shift 4
    printf '%b' "$input" | env HOME="$home" PATH="$bin:$ORIGINAL_PATH" "$@" \
        > "$home/output.log" 2>&1
    printf '%s\n' "${PIPESTATUS[1]}" > "$home/status"
}

check_prerequisites() {
    local missing=0
    for tool in python3 unzip zip grep find sha256sum; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            printf 'ERROR: required tool not found: %s\n' "$tool" >&2
            missing=1
        fi
    done
    [ "$missing" -eq 0 ] || exit 1

    for script in "$PICK_ZIP" "$NOVA"; do
        if [ ! -f "$script" ]; then
            printf 'ERROR: project script not found: %s\n' "$script" >&2
            exit 1
        fi
    done
    if ! bash -n "$PICK_ZIP"; then
        printf 'ERROR: pick-zip.sh failed its syntax check\n' >&2
        exit 1
    fi
}

create_fixtures() {
    mkdir -p "$FIXTURES"
    python3 - "$FIXTURES" <<'PY'
import os
import sys
import zipfile

out = sys.argv[1]

SETTINGS_GROOVY = "rootProject.name='Demo'\ninclude ':app'\n"
SETTINGS_KTS = "rootProject.name='Nested'\ninclude ':app'\n"
APP_GROOVY = "plugins { id 'com.android.application' }\n"
APP_CATALOG = "plugins { alias(libs.plugins.android.application) }\n"
WRAPPER_PROPS = "distributionUrl=https://example.invalid/gradle-8.0-bin.zip\n"

SUCCESS_GRADLEW = """#!/bin/sh
echo "> Task :app:assembleDebug"
mkdir -p app/build/outputs/apk/debug
printf 'SIMULATED_APK' > app/build/outputs/apk/debug/app-debug.apk
echo "BUILD SUCCESSFUL in 1s"
"""
FAIL_GRADLEW = """#!/bin/sh
echo "FAILURE: Build failed with an exception." >&2
exit 1
"""


def write_zip(name, entries):
    with zipfile.ZipFile(os.path.join(out, name), "w") as archive:
        for path, data in entries.items():
            archive.writestr(path, data)


def complete_wrapper(root, gradlew=SUCCESS_GRADLEW):
    return {
        root + "/gradlew": gradlew,
        root + "/gradle/wrapper/gradle-wrapper.properties": WRAPPER_PROPS,
        root + "/gradle/wrapper/gradle-wrapper.jar": "stub-jar",
    }


# End-to-end success fixture with a nested root and a version-catalog alias.
deep = "L1/L2/L3/L4/L5/L6/Project"
fixture = complete_wrapper(deep)
fixture[deep + "/settings.gradle.kts"] = SETTINGS_KTS
fixture[deep + "/app/build.gradle.kts"] = APP_CATALOG
fixture[deep + "/app/src/main/AndroidManifest.xml"] = "<manifest />"
write_zip("valid.zip", fixture)

write_zip("nested.zip", fixture)

write_zip("nogradle.zip", {"notes.txt": "nothing buildable here\n"})

write_zip("nowrapper.zip", {
    "Nowrapper/settings.gradle": SETTINGS_GROOVY,
    "Nowrapper/app/build.gradle": APP_GROOVY,
})

write_zip("baregradlew.zip", {
    "Bare/gradlew": SUCCESS_GRADLEW,
})

write_zip("brokenwrapper.zip", {
    "Broken/settings.gradle": SETTINGS_GROOVY,
    "Broken/app/build.gradle": APP_GROOVY,
    "Broken/gradlew": SUCCESS_GRADLEW,
})

fail_fixture = complete_wrapper("Fail", FAIL_GRADLEW)
fail_fixture["Fail/settings.gradle"] = SETTINGS_GROOVY
fail_fixture["Fail/app/build.gradle"] = APP_GROOVY
write_zip("buildfail.zip", fail_fixture)

write_zip("traversal.zip", {
    "../../ESCAPED.txt": "should never be written",
    "Safe/settings.gradle": SETTINGS_GROOVY,
})

write_zip("absolute.zip", {
    "/ABSOLUTE.txt": "should never be written",
    "Safe/settings.gradle": SETTINGS_GROOVY,
})

with zipfile.ZipFile(os.path.join(out, "symlink.zip"), "w") as archive:
    info = zipfile.ZipInfo("evil-link")
    info.external_attr = 0o120777 << 16
    archive.writestr(info, "../../outside")
    archive.writestr("Safe/settings.gradle", SETTINGS_GROOVY)

# A genuinely invalid archive: plain text with a .zip name.
with open(os.path.join(out, "invalid.zip"), "wb") as raw:
    raw.write(b"this is not a ZIP archive\n")

print("fixtures ready")
PY
}

sha_of() {
    sha256sum "$1" 2>/dev/null | awk '{print $1}'
}

apk_from_log() {
    grep -m1 'APK path:' "$1" 2>/dev/null \
        | grep -oE '/[^[:cntrl:]]+\.apk' \
        | head -n 1
}

# ---------------------------------------------------------------------------
check_prerequisites
create_fixtures

printf '\n'
printf 'NOTE: all builds use a stub gradlew; no real Gradle build is run.\n'
printf 'NOTE: no real APK is produced and no signing material is accessed.\n'
printf '\n'

CANCEL_BIN="$SANDBOX/bin-cancel"
PICKER_BIN="$SANDBOX/bin-picker"
FIXED_BIN="$SANDBOX/bin-fixed-date"
make_cancel_bin "$CANCEL_BIN"
make_picker_bin "$PICKER_BIN"
make_fixed_date_bin "$FIXED_BIN"

# Case 1: pick only, never build; original ZIP must stay byte-identical.
H="$(new_home pick_only)"
cp "$FIXTURES/valid.zip" "$H/storage/downloads/"
BEFORE="$(sha_of "$H/storage/downloads/valid.zip")"
run_tool "$H" "$CANCEL_BIN" '\n1\nn\n\n' bash "$PICK_ZIP"
assert_status "$H" 0 "pick-only: exit status"
assert_contains "$H/output.log" "No build requested" "pick-only: build declined"
if [ -d "$H/.google-ai-studio-app-builder" ]; then
    fail "pick-only: no workspace created"
else
    pass "pick-only: no workspace created"
fi
if [ "$BEFORE" = "$(sha_of "$H/storage/downloads/valid.zip")" ]; then
    pass "pick-only: original ZIP unchanged"
else
    fail "pick-only: original ZIP changed"
fi

# Case 2: invalid ZIP is rejected without building.
H="$(new_home invalid_zip)"
cp "$FIXTURES/invalid.zip" "$H/storage/downloads/"
run_tool "$H" "$CANCEL_BIN" '\n1\ny\n\n' bash "$PICK_ZIP"
assert_status "$H" 1 "invalid ZIP: exit status"
assert_contains "$H/output.log" "not a valid ZIP archive" "invalid ZIP: clear error"

# Case 3: native Android picker branch with a simulated build.
H="$(new_home native_picker)"
printf '%b' '\ny\n\n' | env HOME="$H" PATH="$PICKER_BIN:$ORIGINAL_PATH" \
    FAKE_PICKER_SOURCE="$FIXTURES/valid.zip" bash "$PICK_ZIP" \
    > "$H/output.log" 2>&1
printf '%s\n' "${PIPESTATUS[1]}" > "$H/status"
assert_status "$H" 0 "native picker: exit status"
assert_contains "$H/output.log" "ZIP file received from the Android picker" "native picker: file received"
assert_contains "$H/output.log" "APK path:" "native picker: APK path reported"
APK="$(apk_from_log "$H/output.log")"
if [ -n "$APK" ]; then
    assert_file_exists "$APK" "native picker: reported APK exists"
else
    fail "native picker: reported APK exists (no path found)"
fi
if find "$H/storage/downloads" -name 'ai-studio-zip-*.zip' -print -quit | grep -q .; then
    pass "native picker: original picked ZIP preserved"
else
    fail "native picker: original picked ZIP preserved"
fi

# Case 4: local list fallback, full simulated build, nested root + catalog alias.
H="$(new_home valid_project)"
BEFORE="$(sha_of "$FIXTURES/valid.zip")"
cp "$FIXTURES/valid.zip" "$H/storage/downloads/"
run_tool "$H" "$CANCEL_BIN" '\n1\ny\n\n' bash "$PICK_ZIP"
assert_status "$H" 0 "valid project: exit status"
assert_contains "$H/output.log" "Safe extraction completed" "valid project: extraction"
assert_contains "$H/output.log" "Project root:" "valid project: Gradle root detected"
assert_contains "$H/output.log" "L6/Project" "valid project: nested root detected"
assert_contains "$H/output.log" "version catalog alias" "valid project: catalog module detected"
assert_contains "$H/output.log" "Valid Gradle wrapper found" "valid project: wrapper detected"
assert_contains "$H/output.log" "BUILD TOOL REPORTED SUCCESS." "valid project: build result reported"
APK="$(apk_from_log "$H/output.log")"
if [ -n "$APK" ]; then
    assert_file_exists "$APK" "valid project: reported APK exists"
else
    fail "valid project: reported APK exists (no path found)"
fi
if [ "$BEFORE" = "$(sha_of "$H/storage/downloads/valid.zip")" ]; then
    pass "valid project: original ZIP unchanged after build"
else
    fail "valid project: original ZIP unchanged after build"
fi

# Case 5: ZIP without any Gradle project.
H="$(new_home no_gradle)"
cp "$FIXTURES/nogradle.zip" "$H/storage/downloads/"
run_tool "$H" "$CANCEL_BIN" '\n1\ny\n\n' bash "$PICK_ZIP"
assert_status "$H" 1 "no Gradle project: exit status"
assert_contains "$H/output.log" "No Gradle project was found in the ZIP" "no Gradle project: clear error"

# Case 6: bare gradlew is not accepted as a valid wrapper marker.
H="$(new_home bare_gradlew)"
cp "$FIXTURES/baregradlew.zip" "$H/storage/downloads/"
run_tool "$H" "$CANCEL_BIN" '\n1\ny\n\n' bash "$PICK_ZIP"
assert_status "$H" 1 "bare gradlew: exit status"
assert_contains "$H/output.log" "Incomplete Gradle wrapper" "bare gradlew: incomplete wrapper warning"
assert_contains "$H/output.log" "No Gradle project was found in the ZIP" "bare gradlew: rejected as project"

# Case 7: settings.gradle present but no Gradle available.
# Sandboxed PATH (no system Gradle on it) so "no Gradle available" holds even
# when the host has Gradle installed. Nothing real is removed or modified.
H="$(new_home missing_wrapper)"
cp "$FIXTURES/nowrapper.zip" "$H/storage/downloads/"
NOGRADLE_BIN="$SANDBOX/bin-nogradle"
mkdir -p "$NOGRADLE_BIN"
REAL_BIN_DIR="${PREFIX:-/data/data/com.termux/files/usr}/bin"
for t in "$REAL_BIN_DIR"/*; do
    tname="$(basename "$t")"
    [ "$tname" = "gradle" ] && continue
    ln -s "$t" "$NOGRADLE_BIN/$tname" 2>/dev/null || true
done
printf '%b' '\n1\ny\n\n' | env HOME="$H" PATH="$CANCEL_BIN:$NOGRADLE_BIN" bash "$PICK_ZIP" \
    > "$H/output.log" 2>&1
printf '%s\n' "${PIPESTATUS[1]}" > "$H/status"
assert_status "$H" 1 "missing wrapper: exit status"
assert_contains "$H/output.log" "Missing or invalid build dependency" "missing wrapper: clear error"

# Case 8: gradlew present but wrapper JAR/properties missing.
H="$(new_home broken_wrapper)"
cp "$FIXTURES/brokenwrapper.zip" "$H/storage/downloads/"
run_tool "$H" "$CANCEL_BIN" '\n1\ny\n\n' bash "$PICK_ZIP"
assert_status "$H" 1 "broken wrapper: exit status"
assert_contains "$H/output.log" "wrapper JAR/properties are missing" "broken wrapper: clear warning"
assert_contains "$H/output.log" "Missing or invalid build dependency" "broken wrapper: build not started"

# Case 9: path traversal entry is rejected before any write.
H="$(new_home traversal)"
cp "$FIXTURES/traversal.zip" "$H/storage/downloads/"
run_tool "$H" "$CANCEL_BIN" '\n1\ny\n\n' bash "$PICK_ZIP"
assert_status "$H" 1 "path traversal: exit status"
assert_contains "$H/output.log" "path traversal segment" "path traversal: rejected"
assert_no_file "ESCAPED.txt" "path traversal: no file escaped"

# Case 10: absolute path entry is rejected.
H="$(new_home absolute)"
cp "$FIXTURES/absolute.zip" "$H/storage/downloads/"
run_tool "$H" "$CANCEL_BIN" '\n1\ny\n\n' bash "$PICK_ZIP"
assert_status "$H" 1 "absolute path: exit status"
assert_contains "$H/output.log" "absolute path in archive" "absolute path: rejected"
assert_no_file "ABSOLUTE.txt" "absolute path: no file escaped"

# Case 11: symlink entry is rejected.
H="$(new_home symlink)"
cp "$FIXTURES/symlink.zip" "$H/storage/downloads/"
run_tool "$H" "$CANCEL_BIN" '\n1\ny\n\n' bash "$PICK_ZIP"
assert_status "$H" 1 "symlink: exit status"
assert_contains "$H/output.log" "symlink or special file entry" "symlink: rejected"

# Case 12: simulated build failure is reported without claiming an APK.
H="$(new_home build_failure)"
cp "$FIXTURES/buildfail.zip" "$H/storage/downloads/"
run_tool "$H" "$CANCEL_BIN" '\n1\ny\n\n' bash "$PICK_ZIP"
assert_status "$H" 1 "build failure: exit status"
assert_contains "$H/output.log" "BUILD FAILED. Exit status: 1" "build failure: result reported"
assert_not_contains "$H/output.log" "APK path:" "build failure: no APK path claimed"

# Case 13: existing extraction directories are never reused or overwritten.
H="$(new_home existing_extraction)"
mkdir -p \
    "$H/.google-ai-studio-app-builder/workspaces/20991231-235959/extracted" \
    "$H/.google-ai-studio-app-builder/workspaces/20991231-235959-1/extracted"
printf 'KEEP\n' > "$H/.google-ai-studio-app-builder/workspaces/20991231-235959/extracted/KEEP.txt"
printf 'KEEP2\n' > "$H/.google-ai-studio-app-builder/workspaces/20991231-235959-1/extracted/KEEP.txt"
cp "$FIXTURES/valid.zip" "$H/storage/downloads/"
run_tool "$H" "$FIXED_BIN" '\n1\ny\n\n' bash "$PICK_ZIP"
assert_status "$H" 0 "existing extraction: exit status"
assert_contains "$H/output.log" "20991231-235959-2" "existing extraction: fresh workspace allocated"
if [ "$(cat "$H/.google-ai-studio-app-builder/workspaces/20991231-235959/extracted/KEEP.txt")" = "KEEP" ] &&
   [ "$(cat "$H/.google-ai-studio-app-builder/workspaces/20991231-235959-1/extracted/KEEP.txt")" = "KEEP2" ]; then
    pass "existing extraction: prior files untouched"
else
    fail "existing extraction: prior files untouched"
fi

# Case 14: launcher menu integration (option 6 -> pick ZIP -> back -> exit).
# This test targets MENU behavior; automatic first-time setup is skipped
# (GAI_AB_SKIP_SETUP=1) so no real pkg installs / SDK downloads occur in the
# sandbox. Menu launch after successful setup is covered in tests/test-setup.sh.
H="$(new_home launcher_menu)"
cp "$FIXTURES/valid.zip" "$H/storage/downloads/"
GAI_AB_SKIP_SETUP=1 run_tool "$H" "$CANCEL_BIN" '6\n\n1\nn\n\n\n0\n' bash "$NOVA"
assert_status "$H" 0 "launcher menu: exit status"
assert_contains "$H/output.log" "[6] Pick ZIP File" "launcher menu: option present"
assert_contains "$H/output.log" "No build requested" "launcher menu: tool launched"
assert_contains "$H/output.log" "Goodbye!" "launcher menu: returned and exited"

printf '\n'
printf 'Summary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -gt 0 ]; then
    exit 1
fi
exit 0
