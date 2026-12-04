<div align="center">

<img src="assets/google-ai-studio-app-builder-logo.png" width="220" alt="Google AI Studio APP Builder Logo">

# Google AI Studio APP Builder

### Android Build & APK Signer Toolkit

**Developed by Al Amin**

Build • Sign • Verify

</div>

---

## 1. About

An independent Termux-based command-line toolkit for Android app **build** and **signing** tasks.

- This is **not** an official Google product. Not affiliated with or endorsed by Google.
- Beginner-friendly for **freshly installed Termux**: one command installs what's missing, sets up Android SDK, verifies the build environment, then opens the menu.
- **Safe:** never deletes/renames/overwrites your files; never touches user Android projects, signing keys, keystores, or existing Android SDKs; no secrets read or shown; timestamped backups before changing any file; no destructive cleanup.
- **Project name:** Google AI Studio APP Builder · **GitHub:** `https://github.com/alaminboss22/Google-AI-Studio-APP-Builder`

---

## 2. Features

- Automatic first-time setup (`setup.sh`) before the menu
- Build Android **Debug APK** (`assembleDebug`)
- Build Android **Release AAB** (`bundleRelease`)
- **Sign APK** with your own keystore (`apksigner`; passwords entered at prompt; never stored)
- **Verify APK signature** + certificate
- **Check build environment**
- **Pick ZIP File** (Android picker or local list) → safe extract → optional Debug APK
- **Install / Repair Dependencies** + **Update Toolkit**
- Auto-install only missing Termux packages; auto-detect + reuse Android SDK; install only missing SDK parts; versions taken from your project
- Idempotent + resumable setup; safe repeated runs
- Branded menu; optional `google-ai-studio-app-builder` shortcut; outputs copied to Downloads

---

## 3. Install on Fresh Termux

```sh
pkg update
pkg install git
git clone https://github.com/alaminboss22/Google-AI-Studio-APP-Builder.git
cd Google-AI-Studio-APP-Builder
bash setup.sh
```

That's it. No manual Java / Android SDK / Build Tools / Git / Python install needed.

**Required storage permission** (once; for Downloads + shared storage):

```sh
termux-setup-storage
```

Tap **Allow**. Works without it; files then stay in `$HOME`. Needs a few GB free.

---

## 4. Setup and Launch

```sh
bash setup.sh        # one-command automatic setup
bash nova            # launch menu (runs setup check first)
```

- `bash setup.sh` auto: checks Termux + network + free storage; installs **only missing** packages (OpenJDK 17, Git, Python, curl/wget, unzip, zip, coreutils, findutils, grep, sed, gawk, tar, ca-certificates, Gradle, `aapt2`, `apksigner`, `d8`, …); reuses existing SDK (`ANDROID_HOME`, `ANDROID_SDK_ROOT`, `$HOME/android-sdk-staging`, `$HOME/android-sdk`, `$HOME/Android/Sdk`); else downloads Android SDK Command-line Tools; installs missing `platform-tools`, platform, Build Tools (`compileSdk`/`buildToolsVersion` from your project, not newest); accepts SDK licenses transparently; sets `ANDROID_HOME`, `ANDROID_SDK_ROOT`, `JAVA_HOME`, PATH + `android.aapt2FromMavenOverride`; verifies; prints `[OK] Setup completed successfully.` **only if verification passes**.
- First launch: full setup before menu. Later launches: quick check + menu. Interrupted setup resumes/repairs. **Menu `[7]` / `bash setup.sh --repair`** reinstalls only what's missing.
- `install.sh` optionally adds a shortcut:

```sh
bash install.sh
google-ai-studio-app-builder      # if shortcut created
```

### Setup commands

```sh
bash setup.sh                 # full setup / repair incomplete
bash setup.sh --auto          # quick check; full if not ready
bash setup.sh --repair        # re-verify; reinstall only missing
bash setup.sh --quick         # verify only; no changes
bash setup.sh --check-only    # detect only; no changes
bash setup.sh --project DIR   # also satisfy a project's SDK needs
bash setup.sh --non-interactive
bash setup.sh --no-pkg        # skip Termux package install
bash setup.sh --no-sdk        # skip Android SDK setup
```

Modular scripts (usable directly):

```sh
bash scripts/check_environment.sh
bash scripts/install_dependencies.sh
bash scripts/setup_android_sdk.sh
bash scripts/verify_environment.sh
bash scripts/update_toolkit.sh
```

Advanced (optional): `GAI_AB_SKIP_SETUP=1`, `GAI_AB_SKIP_SDK_AUTO=1`, `GAI_AB_SKIP_PKG=1`, `GAI_AB_SKIP_SDK=1`, `ANDROID_HOME`, `ANDROID_SDK_ROOT`, `GAI_AB_ANDROID_PLATFORM`, `GAI_AB_BUILD_TOOLS_VERSION`, `ANDROID_CMDLINE_TOOLS_VERSION`. State (no secrets): `$HOME/.google-ai-studio-app-builder/`. `pkg` (Termux); already-installed packages skipped; mirror retry; `termux-change-repo`; `pkg update`.

---

## 5. Menu Options

```
[1] Build APK
[2] Build AAB
[3] Sign APK
[4] Verify APK Signature
[5] Check Build Environment
[6] Pick ZIP File
[7] Install / Repair Dependencies     -> bash setup.sh --repair
[8] Update Toolkit                     -> git pull --ff-only (toolkit only; safe)
[9] Setup / Install                    -> bash setup.sh (full first-time setup; safe re-run)
[0] Exit
```

Follow each tool's prompts.

- **`bash nova`** then choose a number. (`GAI_AB_SKIP_SETUP=1 bash nova` skips setup check.)
- **[9] Setup / Install** runs the complete first-time installation and environment setup via existing `setup.sh`. If setup was already completed (and still verifies safely), you get a friendly message and can **Continue** or **Recheck** safely (verify-only, `setup.sh --quick`; nothing changes); if incomplete, the existing installation runs. Preserves SDK path, Gradle/Java config; nothing deleted; no secrets; errors shown clearly. Safe on fresh Termux and existing installs.
- **[7]** re-verify + reinstall only missing; never removes SDKs/keys/keystores/user data.
- **[8]** updates **this toolkit only** (`git pull --ff-only`, timestamped backup, refuses over local changes, no force-pull, never touches your projects/keys/SDK); `bash scripts/update_toolkit.sh`. Or `bash setup.sh --repair`.
- With a valid SDK + `sdkmanager`, options 1, 2, 6 also non-fatally top-up **missing** project platform/Build Tools. Skip: `GAI_AB_SKIP_SDK_AUTO=1`.

---

## 6. Build APK / AAB

- **[1] Build APK:** choose your Android Gradle project; uses `gradlew assembleDebug` (or system `gradle`); **no source files edited**; prints Debug APK path; copies to Downloads. Debug APK not source-modified.
- **[2] Build AAB:** `gradlew bundleRelease` (or system `gradle`); prints AAB path; copies to Downloads. **Release/AAB signing depends on your project's Gradle config; this tool does not request or store signing passwords.**
- **Gradle:** project `gradlew` preferred; valid wrapper needs `gradlew` + `gradle/wrapper/gradle-wrapper.jar` + `gradle/wrapper/gradle-wrapper.properties`; else system `gradle`. `ANDROID_HOME`/`ANDROID_SDK_ROOT` set. `JAVA_HOME` set. Termux `aapt2` + `android.aapt2FromMavenOverride`.
- Downloads folder: `$HOME/storage/downloads` or `$HOME/storage/shared/Download` (`termux-setup-storage`).
- **APK/AAB building is not fully re-verified end-to-end on many real apps; see §10.** (No real APK/AAB claimed.)

### Signing (menu 3/4)

- **[3] Sign APK:** your keystore + alias; `apksigner sign`; **passwords prompted by `apksigner`, never stored/shown**; original APK not modified; output to Downloads; then `apksigner verify`.
- **[4] Verify APK Signature:** `apksigner verify --verbose --print-certs`. 

---

## 7. ZIP to APK

**[6] Pick ZIP File** (`tools/pick-zip.sh`):

1. (Recommended) `termux-setup-storage` + grant access. Needs `python3`.
2. **Android picker** if **Termux:API** installed (`termux-storage-get`); choose `.zip`. Else **local list** from shared Downloads; choose number; `0` cancel. Original ZIP validated + **never modified**.
3. Choose `Build a Debug APK ... ? [y/N]`. **`N`** = pick-only. **`y`** = safe extract to a **fresh** `$HOME/.google-ai-studio-app-builder/workspaces/<timestamp>` (never overwrite) + build.
4. **Safe extraction:** rejects path traversal, absolute paths, symlinks, encrypted entries, duplicates; size limits; no escape; nothing written on failure; **original ZIP preserved**.
5. **Gradle root auto-detected** (`settings.gradle`/`settings.gradle.kts`, or valid wrapper; single nested root); Android app module check; **valid wrapper** (`gradlew`+jar+properties) or system `gradle`; delegates to `tools/build-apk.sh`; prints `APK path:`; **build failure not claimed as success**.

---

## 8. Security

- Never commit private `.jks`/`.keystore`; never publish signing passwords or API keys.
- **Setup never reads/writes/logs/copies/transmits** passwords, keystore credentials, API keys, or private signing info.
- Signing passwords entered interactively by `apksigner`; **not stored**; signed APKs verified.
- Use your own Android project + credentials; review Firebase/API config before publishing; keep keys backed up.
- **Nothing deleted/renamed/overwritten**; generated files new; **timestamped backups** (`*.bak.YYYYMMDD-HHMMSS`) before modifying any existing file; state under `$HOME/.google-ai-studio-app-builder/`; no destructive cleanup; no `rm -rf`.
- `.gitignore` blocks keystores/secrets/backups. Android SDK licenses accepted transparently; no secrets; review `<sdk>/licenses`. Not an official Google product.

---

## 9. Troubleshooting

Re-run `bash setup.sh` (safe resume/repair) or menu **[7]**. Errors print `[ERROR] What failed / Why / Next`.

- **No network** → check Wi-Fi/data; `pkg update`; retry. If all installed: `bash setup.sh --quick`.
- **Mirror/`pkg install` failed** → `pkg update`, or `termux-change-repo`; `bash setup.sh`; nothing removed; `$PREFIX/etc/apt/sources.list`.
- **Not enough storage** → free space; `df -h`; `termux-setup-storage`; `bash setup.sh`.
- **Java** → `pkg install openjdk-17`; `JAVA_HOME`=JDK 17+; `bash setup.sh --repair`.
- **SDK not found** → `bash setup.sh`; or `ANDROID_HOME=...`/`ANDROID_SDK_ROOT=...`.
- **Build Tools/platform missing** → `bash setup.sh --repair`; `build-tools;X`/`platforms;android-N`; project versions honored.
- **`sdkmanager` missing** → `bash setup.sh` adds Command-line Tools; nothing overwritten.
- **`aapt2`** → `pkg install aapt2`; `bash setup.sh`; `android.aapt2FromMavenOverride`.
- **`apksigner`** → `pkg install apksigner`; `bash setup.sh`.
- **Gradle** → `pkg install gradle`; or project `gradlew`; `bash setup.sh`.
- **ZIP-to-APK** → §7; `python3`; `termux-setup-storage`; original ZIP preserved.
- **Update `git pull` failed** → commit/stash toolkit changes; no force-pull.

**Update / repair:** `bash setup.sh --repair` · `bash setup.sh` · menu `[7]` · `bash scripts/update_toolkit.sh` / `[8]`. `bash -n <script>` syntax.

---

## 10. Tests and Limitations

- `bash -n` syntax checks pass.
- Sandboxed regression suites (no real installs, no network, no signing material, nothing removed):

```sh
bash tests/test-pick-zip.sh   # ZIP workflow (48 checks)
bash tests/test-setup.sh      # automatic setup system (45 checks)
```

- `tests/test-pick-zip.sh`: safe extraction + Gradle-root + **stub `gradlew`**; no real APK/signing. `tests/test-setup.sh`: sandboxed; stub `pkg`/`curl`/`gradle`/`sdkmanager`.
- **APK/AAB workflow compatibility preserved; no real `gradlew assembleDebug`/`bundleRelease` end-to-end testing has been completed.** Not claimed.
- Real Android SDK download/`sdkmanager` on a truly fresh device: **not verified** here (logic tested; already-installed components not re-downloaded).
- Termux `aapt2` + `android.aapt2FromMavenOverride`; aarch64 native-tool caveats possible; project wrapper handling preserved.
- `sdkmanager` may print a deprecation notice; still works. Full testing with many real Android projects in progress.

---

## 11. Developer and License

**Developer:** Al Amin · **Not an official Google product.**

A license has not yet been selected. Reuse and redistribution permissions are not explicitly granted until a license is added. (`LICENSE` file empty.)
