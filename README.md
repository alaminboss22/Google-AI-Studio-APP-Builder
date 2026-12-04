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

## Features

- Build Android Debug APK
- Build Android Release AAB
- Sign APK with your own keystore
- Verify APK signature and certificate
- Check build environment
- Pick a ZIP file with the Android file picker (Termux:API) or a local list,
  then safely extract it and build a Debug APK
- Branded terminal menu
- Optional Termux command shortcut
- Copy generated files to Downloads

## Requirements

- Android device with Termux
- Bash, Java JDK and Git
- Android SDK and Build Tools
- Gradle or an Android project's Gradle Wrapper
- Termux:API (optional, for the native Android file picker in option 6)

## Installation

Clone the repository after its GitHub URL is available:

    git clone https://github.com/alaminboss22/Google-AI-Studio-APP-Builder.git
    cd Google-AI-Studio-APP-Builder
    bash install.sh

Launch directly:

    bash nova

Optional shortcut:

    google-ai-studio-app-builder

## Menu

1. Build APK
2. Build AAB
3. Sign APK
4. Verify APK Signature
5. Check Build Environment
6. Pick ZIP File
0. Exit

Follow the prompts shown by each tool.

Option 6 opens the Android system file picker when Termux:API is
installed. Without it, the tool lists ZIP files found in shared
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

## Security

- Never commit private JKS or keystore files.
- Never publish signing passwords or API keys.
- Use your own Android project and signing credentials.
- Review Firebase and API configuration before publishing.
- Keep private signing keys securely backed up.

## Testing Status

The scripts have passed Bash syntax checks.
Full end-to-end testing with different Android projects
is still in progress.

## Developer

Al Amin

## License

A license has not yet been selected.
Reuse and redistribution permissions are not explicitly
granted until a license is added.
