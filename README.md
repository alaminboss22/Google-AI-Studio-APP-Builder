<div align="center">

<img src="assets/google-ai-studio-app-builder-logo.png" width="200" alt="Google AI Studio APP Builder Logo">

# Google AI Studio APP Builder

### Android Build & APK Signer Toolkit

**Build • Sign • Verify**

**Developed by Al Amin**

*Independent project, not an official Google product.*

</div>

---

## Install on Termux

Copy and paste:

```sh
pkg update
pkg install git
git clone https://github.com/alaminboss22/Google-AI-Studio-APP-Builder.git
cd Google-AI-Studio-APP-Builder
bash setup.sh
```

Optional: run `termux-setup-storage` once if you want access to **Downloads**. Tap **Allow**.

GitHub: https://github.com/alaminboss22/Google-AI-Studio-APP-Builder

---

## Launch the Toolkit

```sh
bash nova
```

The **Main Menu** opens. Choose a number and press Enter.

---

## Main Menu

- [1] Build APK
- [2] Build AAB
- [3] Sign APK
- [4] Verify APK
- [5] Check Environment
- [6] Pick ZIP File
- [7] Repair Dependencies
- [8] Update Toolkit
- [9] Setup / Install
- [0] Exit

---

## Simple Workflow

```text
Clone → Setup → Launch → Select Menu Option
```

---

## Important Safety Note

- Never share your keystore or passwords.
- Original project files are not intentionally modified by the toolkit.
- APK/AAB real-world build compatibility is not fully verified.
- No secrets are read or shown; nothing is deleted, renamed, or overwritten; timestamped backups are made before changes.

---

## Troubleshooting

Re-run setup. It installs only what is missing and never deletes your SDK, keys, keystores, or projects.

```sh
bash setup.sh
bash setup.sh --repair
bash setup.sh --quick
```
