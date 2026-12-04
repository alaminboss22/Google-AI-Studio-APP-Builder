<div align="center">

<img src="assets/google-ai-studio-app-builder-logo.png" width="220" alt="Google AI Studio APP Builder Logo">

# Google AI Studio APP Builder

### Android Build & APK Signer Toolkit

**Developed by Al Amin**

Build • Sign • Verify

</div>

---

## About

An independent Termux-based command-line toolkit for Android
application build and signing tasks.

This is not an official Google product and is not affiliated
with or endorsed by Google.

It is **beginner-friendly for a freshly installed Termux**: a single
command automatically detects and installs everything required, downloads
and configures the Android SDK, verifies the build environment, and then
opens the main menu. Nothing you already have is removed, renamed, or
overwritten, and no user Android project or signing key is ever touched.

## Features

- **Automatic first-time setup** (`setup.sh`) before the main menu
- Build Android Debug APK
- Build Android Release AAB
- Sign APK with your own keystore (passwords entered by `apksigner`, never stored)
- Verify APK signature and certificate
- Check build environment (menu option 5)
- Pick a ZIP file with the Android file picker (Termux:API) or a local list,
  then safely extract it and build a Debug APK
- **Install / Repair Dependencies** (menu option 7)
- **Update Toolkit** (menu option 8)
- Auto-detect + install required Termux packages (only what's missing)
- Auto-detect + reuse an existing Android SDK; download only missing components
- Install the Android platform + Build Tools versions **required by your project**
- Branded terminal menu
- Optional Termux command shortcut
- Copy generated files to Downloads
- Idempotent + resumable setup; safe repeated runs

---

## Fresh Termux installation

On a brand-new Termux, copy and paste:

```sh
pkg update
pkg install git
git clone https://github.com/alaminboss22/Google-AI-Studio-APP-Builder.git
cd Google-AI-Studio-APP-Builder
bash setup.sh
```

That's the whole setup. `bash setup.sh` automatically:

1. checks you're on Termux and checks **network** + **free storage**;
2. installs only the **missing** required packages
   (OpenJDK 17, Git, Python, curl/wget, unzip, zip, coreutils, findutils,
   grep, sed, gawk, tar, ca-certificates, Gradle, `aapt2`, `apksigner`, `d8`, …)
   using Termux-compatible `pkg` commands — already-installed packages are skipped;
3. **detects an existing Android SDK** (`ANDROID_HOME`, `ANDROID_SDK_ROOT`,
   `$HOME/android-sdk-staging`, `$HOME/android-sdk`, `$HOME/Android/Sdk`, …)
   and **reuses it**; otherwise downloads Android SDK **Command-line Tools**
   to `$HOME/android-sdk-staging`;
4. installs only **missing** SDK components: `platform-tools`, an Android
   platform, and Build Tools — choosing versions **required by your actual
   project** (`compileSdk`, `buildToolsVersion`) rather than blindly the newest;
5. **accepts Android SDK licenses transparently** (non-interactive; no secrets);
6. configures SDK paths for Gradle (`ANDROID_HOME`, `ANDROID_SDK_ROOT`,
   `JAVA_HOME`, PATH; and Termux-native `aapt2` via
   `android.aapt2FromMavenOverride` in `~/.gradle/gradle.properties`,
   appended guarded with a timestamped backup);
7. **verifies** Java, javac, keytool, JAVA_HOME, required utilities, SDK root,
   platform-tools, sdkmanager, Build Tools, Android platform, `android.jar`,
   `aapt2`, `apksigner`, Gradle, and free storage;
8. prints `[OK] Setup completed successfully.` **only if verification passes**.

### Required storage permission

Termux needs shared-storage access to read ZIPs from Downloads and to copy
built APK/AAB files to Downloads. Run once:

```sh
termux-setup-storage
```

and allow access in the Android popup. Everything works without it; output
files then stay inside the project/`$HOME`. Free space (a few GB) is required
for the Android SDK and Gradle.

---

## One-command setup

```sh
bash setup.sh
```

## Launch the toolkit

```sh
bash nova
```

or `bash install.sh` first to add an optional `google-ai-studio-app-builder`
shortcut, then run `google-ai-studio-app-builder`.

**The launcher runs setup automatically.** On first launch it completes full
automatic setup before showing the menu. On later launches it performs a quick
environment check and shows the menu immediately if everything is ready.
First-time setup **must** complete before the main menu opens. Setup is
resumable/repaired automatically after an interrupted run.

Advanced: `GAI_AB_SKIP_SETUP=1 bash nova` skips the launcher's setup check
(and `GAI_AB_SKIP_SDK_AUTO=1` disables per-project SDK top-up during builds).

---

## Menu

1. Build APK
2. Build AAB
3. Sign APK
4. Verify APK Signature
5. Check Build Environment
6. Pick ZIP File
7. Install / Repair Dependencies
8. Update Toolkit
0. Exit

Follow the prompts shown by each tool.

- **[7] Install / Repair Dependencies** re-runs `bash setup.sh --repair`:
  re-verifies everything and reinstalls **only** what is missing; never
  removes existing SDKs, keys, keystores, or user data.
- **[8] Update Toolkit** safely updates **this toolkit only** with
  `git pull --ff-only`; refuses over local changes; never touches your
  Android projects, keys, or SDK; then re-checks setup.

Option 6 opens the Android system file picker when Termux:API
is installed. Without it, the tool lists ZIP files found in shared
Downloads instead. You can then choose to build a Debug APK. The
ZIP is validated and extracted into a fresh directory under
`$HOME/.google-ai-studio-app-builder/workspaces`; the original ZIP
is never modified. Extraction rejects path traversal, absolute
paths, symlinks and encrypted entries. The Gradle project root is
detected automatically (including a single nested root folder), and
the build is delegated to the existing `tools/build-apk.sh`. A wrapper
is only accepted when `gradlew`, `gradle-wrapper.jar` and
`gradle-wrapper.properties` are all present. The final APK path and
build result are printed. Choosing "N" at the build prompt keeps the
original pick-only behavior.

When a valid SDK + `sdkmanager` are present, options 1, 2 and 6 also
non-fatally top-up any **missing** Android platform/Build Tools required by
the chosen project. Skippable with `GAI_AB_SKIP_SDK_AUTO=1`.

---

## Automatic dependency installation details

- Package manager: Termux `pkg` (falls back to `apt-get`); `pkg update`
  retried; clear mirror-error guidance (`termux-change-repo`).
- **Only missing** packages are installed; already-installed valid packages
  are skipped (`dpkg` + command checks). Nothing is reinstalled or removed.
- Android SDK **Command-line Tools** are downloaded with progress, retried,
  checked for connectivity and free space, and extracted **without
  overwriting** any existing files; missing SDK components only are installed.
- SDK location precedence: `ANDROID_HOME` → `ANDROID_SDK_ROOT` → existing
  valid `$HOME/android-sdk-staging` / `$HOME/android-sdk` / `$HOME/Android/Sdk`
  → `$HOME/android-sdk-staging` (created + populated if none).
- Versions: pinned fallbacks (not newest); project `compileSdk` /
  `compileSdkVersion` / `buildToolsVersion` override. Env overrides:
  `GAI_AB_ANDROID_PLATFORM`, `GAI_AB_BUILD_TOOLS_VERSION`,
  `ANDROID_CMDLINE_TOOLS_VERSION`, `ANDROID_CMDLINE_TOOLS_URL`.
- Generated (no-secret) `$HOME/.google-ai-studio-app-builder/env.sh` sets
  `ANDROID_HOME`, `ANDROID_SDK_ROOT`, `JAVA_HOME`, PATH; sourced by the
  launcher. Setup state: `$HOME/.google-ai-studio-app-builder/setup.state`.
- **Idempotent**: safe to run `bash setup.sh` any number of times.
- **Resumable**: incomplete previous setup is detected and resumed/repaired.
- Storage checked before large downloads; network checked; each installation
  verified; retry instructions printed; **success is never claimed if
  verification fails**.

### Advanced setup flags

```sh
bash setup.sh                 # full automatic setup / repair incomplete
bash setup.sh --auto          # quick check first; full setup if not ready
bash setup.sh --repair        # re-verify; reinstall only what's missing
bash setup.sh --quick         # verify only; change nothing
bash setup.sh --check-only    # detect only; change nothing
bash setup.sh --project DIR   # also satisfy an Android project's SDK needs
bash setup.sh --non-interactive
```

Modular scripts (usable directly):

```sh
bash scripts/check_environment.sh          # detect installed dependencies
bash scripts/install_dependencies.sh       # install missing Termux packages
bash scripts/setup_android_sdk.sh          # download + configure Android SDK
bash scripts/verify_environment.sh         # verify complete build environment
bash scripts/update_toolkit.sh             # safe toolkit update
```

---

## Security

- Never commit private JKS or keystore files.
- Never publish signing passwords or API keys.
- **Setup never reads, writes, logs, copies, or transmits** passwords,
  keystore credentials, API keys, or private signing information.
- Signing passwords are entered interactively by `apksigner`; they are not
  stored. Signed APKs are verified.
- Use your own Android project and signing credentials.
- Review Firebase and API configuration before publishing.
- Keep private signing keys securely backed up.
- **Nothing is deleted, renamed, or overwritten**; generated files are new.
  **Timestamped backups** (`<file>.bak.YYYYMMDD-HHMMSS`) are created before
  modifying any existing file (e.g. `~/.gradle/gradle.properties`,
  `~/.bashrc`, toolkit files). Backups + state live under
  `$HOME/.google-ai-studio-app-builder/`. No destructive cleanup is run.

---

## Troubleshooting

Run `bash setup.sh` again — it safely resumes/repairs. Or menu **[7]**.
Detailed logs print `[ERROR] What failed / Why / Next`.

**Common errors**

- `No network connectivity` → check Wi-Fi/mobile data; `pkg update`; retry.
  If everything is already installed, `bash setup.sh --quick`.
- `Package mirror failed` / `pkg install` errors → `pkg update`, or
  `termux-change-repo` to pick a working mirror, then `bash setup.sh`.
  Nothing was removed. See `$PREFIX/etc/apt/sources.list`.
- `Not enough free storage` → free space; `df -h`; `termux-setup-storage`;
  then `bash setup.sh`.
- `Java ... not working` / wrong version → `pkg install openjdk-17`; ensure
  `JAVA_HOME` points to a JDK 17+; `bash setup.sh --repair`.
- `Android SDK root not found` → `bash setup.sh` downloads it; or set
  `ANDROID_HOME=/path/to/sdk` / `ANDROID_SDK_ROOT=...`.
- `Build Tools` / `platform` missing → `bash setup.sh --repair` (installs
  only the missing `build-tools;X` / `platforms;android-N`; project
  `compileSdk`/`buildToolsVersion` honored).
- `sdkmanager` missing → `bash setup.sh` adds Android SDK Command-line
  Tools to the SDK (nothing existing is overwritten).
- `aapt2` not working → `pkg install aapt2`; `bash setup.sh`; Termux
  `android.aapt2FromMavenOverride` is configured automatically.
- `apksigner` not found → `pkg install apksigner`; `bash setup.sh`.
- SDK licenses → accepted transparently; review in `<sdk>/licenses`.
- `gradle` not found → `pkg install gradle`; or rely on your project's
  `gradlew`; `bash setup.sh` installs Gradle.
- ZIP-to-APK issues → see menu option 6 notes above; original ZIP is
  always preserved.
- `git pull` update failed (option 8) → commit/stash local toolkit changes;
  no force-pull is performed.

**Update or repair**

```sh
bash setup.sh --repair        # repair missing dependencies (safe)
bash setup.sh                 # re-run full setup
# menu option [7]
bash scripts/update_toolkit.sh  # or menu option [8]
```

---

## Testing Status

`bash -n` syntax checks pass. Regression suites (sandboxed; no real
installs, no network, no signing material, nothing removed):

```sh
bash tests/test-pick-zip.sh   # ZIP workflow (48 checks)
bash tests/test-setup.sh      # automatic setup system (45 checks)
```

Existing APK/AAB workflow compatibility is preserved. Full end-to-end
testing with many real Android projects is still in progress.

---

## Developer

Al Amin

## License

A license has not yet been selected.
Reuse and redistribution permissions are not explicitly
granted until a license is added.
