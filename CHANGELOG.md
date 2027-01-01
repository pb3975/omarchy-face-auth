# Changelog

Versions match the `version` field in `manifest.json`.

After you update, rerun `bash scripts/install.sh` from the plugin checkout. The `omarchy` commands are root-owned copies, so they stay on the old version until you do.

## Unreleased

- Added ARM (`aarch64`) support, contributed and tested on one laptop by [digitizellc](https://github.com/digitizellc). On ARM, build dependencies come from the Arch Linux ARM repositories. See [Security](README.md#security).
- Setup now builds `howdy-next` in a private folder under `~/.cache` instead of `/tmp`, also by digitizellc. In `/tmp`, 11 of Howdy's own tests failed and stopped setup, on x86_64 as well as ARM.
- Setup now stops before the build, and lists the folders to fix, if the group or other users can write to `~/.cache` or a folder above it.
- Added tests for `omarchy remove security face`, which CI now runs.
- Fixed the CI syntax check. It parsed only the first script it was given, and now parses all of them.
- Fixed the install and removal steps in the README so they work as written.

## 1.0.2 (2026-09-29)

- Fixed `omarchy remove security face`. In 1.0.1 it left the `pam_howdy.so` lines in `/etc/pam.d/sudo` and `/etc/pam.d/polkit-1`, then removed the `howdy-next` package those lines load.
- Removal now keeps `howdy-next` installed, and lists the files, if anything in `/etc/pam.d` still uses `pam_howdy.so`.

If you removed face auth with 1.0.1, check for leftover lines:

```
grep pam_howdy /etc/pam.d/*
```

If this prints anything, update to 1.0.2, rerun `bash scripts/install.sh`, then run `omarchy remove security face` again.

## 1.0.1 (2026-09-18)

- `howdy-next` 3.4.0 is now built from a pinned upstream commit, checked by SHA-256, instead of from the AUR.
- The face models are checked by SHA-256 and size before enrollment.
- Setup, removal and detection commands are installed as root-owned copies instead of links into the plugin checkout.
- Removal replaces each PAM file in one atomic step.
- Added a systemd drop-in that lets the polkit 127 helper use the camera.

Known problem: removal leaves `pam_howdy.so` lines behind. Use 1.0.2.

## 1.0.0 (2026-08-30)

- First version: IR face authentication for `sudo`, polkit and the lock screen.
