# Phase 29 Completion Report: Universal Installer and One-Command Uninstaller

- **Repository:** `chandanpersonal01/whatsappRust`
- **Release consumed by the installer:** latest published stable (`v0.22.3` at audit time; resolution is dynamic, see below)
- **Commits:** `7dfae3a` (installers, uninstallers, README, installer workflow), `ad04361` (XRecover parentheses + Linux runtime libs in test), `44c4984` (flat point arrays, desktop-file-utils), `129b3ec` (delayed Windows shim deletion + test polling)

## Files created or modified

Created: `packaging/install.sh`, `packaging/uninstall.sh`, `packaging/install.ps1`, `packaging/uninstall.ps1`, `.github/workflows/installer.yml`, this report. Modified: `README.md` (new Installation section), `packaging/test-install.sh` (app-id desktop path and lowercase DEB name, from the packaging investigations), `.github/workflows/installer.yml` (runtime libraries, shim polling two small follow-ups). The `packaging/uninstall.sh` installed copy is the same file as the repository one (installer copies or downloads it, single source).

## Installation commands

Linux and macOS (same OS-aware script):

```sh
curl -fsSL https://raw.githubusercontent.com/chandanpersonal01/whatsappRust/integration/stable/packaging/install.sh | sh
```

Windows PowerShell:

```powershell
curl.exe -fL "https://raw.githubusercontent.com/chandanpersonal01/whatsappRust/integration/stable/packaging/install.ps1" -o "$env:TEMP\whatsapp-install.ps1"
powershell -ExecutionPolicy Bypass -File "$env:TEMP\whatsapp-install.ps1"
```

Windows CMD uses the same two lines (the second line is a `powershell` invocation from CMD).

## How latest-release detection works

Both installers resolve `https://github.com/<repo>/releases/latest` and read the final redirect target (`curl -w %{url_effective}` on sh, `curl.exe` on Windows), extract the `vX.Y.Z` tag, and validate its shape before downloading anything. No version is hardcoded, so future releases are picked up automatically. The trusted public key is fetched from this repository at `integration/stable/assets/update-public-key.hex` (or the local checkout copy when running from a clone).

## How checksums and signatures are verified

Downloads are HTTPS-only into a fresh temp directory. Before anything executes: the artifact SHA-256 is compared to its entry in the release `checksums.txt`; the Ed25519 signature over `checksums.txt` is verified against the committed public key (embedded RFC 8032 verifier in Python on Linux/macOS, proven against the published v0.22.3 manifest including a tamper negative test; pure-PowerShell BigInteger verifier on Windows, proven on the hosted Windows runner). Any mismatch aborts installation. Linux tar extraction also rejects absolute paths and `..` entries before unpacking. No private key material exists in any script; the signing private key lives only in the repository secret and the maintainer's local backup.

## How `whatsapp --uninstall` works

- **Linux:** the installed `whatsapp` launcher intercepts `--uninstall`/`--purge` and execs the installed `uninstall.sh`, which removes the binary, launcher, desktop entry, icon and installer metadata under the per-user prefix, and a Flatpak copy of the same app ID when present (`flatpak uninstall`, plus `--delete-data` only under `--purge`). No root needed.
- **macOS:** same launcher contract; removes `~/Applications/whatsappRust.app`, the launcher and installer metadata.
- **Windows:** `whatsapp.cmd` (on the user PATH, works from CMD and PowerShell) routes `--uninstall`/`--purge` to `uninstall.ps1`, which finds the registered MSI product code and runs `msiexec /x`, removes the shim and its PATH entry, and schedules shim/script deletion a few seconds out so CMD does not lose its batch file mid-execution (the failure seen in run `50583116380`).

By default all personal data is preserved: archives, sessions, settings and caches are untouched, and unrelated installations (including a real ZapFast install) are never touched. Removal lists are explicit per-application paths only; no wildcard deletion is used anywhere.

## How `--purge` works

`whatsapp --uninstall --purge` additionally deletes only whatsappRust's own data directories (Linux: config/state/share/cache under the `whatsappRust`/`whatsapprust` XDG names plus Flatpak data; macOS: Library Application Support/Caches/Logs/Preferences for the app ID; Windows: the `io.github.chandan0000001\whatsappRust` trees under AppData Roaming and Local). Confirmation is mandatory: an interactive `yes` prompt in a terminal, an explicit refusal in non-interactive shells, and `--yes` exists only as the scripted confirmation form. Declining or refusing leaves everything untouched (verified on this machine: a piped decline kept the full installation and data intact, because confirmation now happens before any removal).

## CI results and actual platform evidence

Installer workflow runs on hosted runners (install from the real published release, launcher checks, uninstall with seeded data markers, reinstall, purge):

| Run | Commit | Linux | macOS | Windows | Notes |
|---|---|---|---|---|---|
| 50582258855 | `7dfae3a` | fail | pass | fail | XRecover parse error; Linux runner lacked libpipewire for `--version` |
| 50582410232 | `ad04361` | fail | pass | fail | Point values double-wrapped as nested arrays |
| 50583116380 | `44c4984` | pass | pass | fail | MSI uninstall worked; CMD lost its deleted batch file |
| 50584486002 | `129b3ec` | **pass** | **pass** | **pass** | Delayed shim deletion plus polling in the test |

Real-device evidence on the maintainer's Arch Linux machine: installed from the published release into the real per-user locations, `whatsapp --version` prints `whatsappRust 0.22.3`, `whatsapp --uninstall` removed the application files while all 5 pre-existing state files were preserved (counted before and after, contents never read), and reinstall restored a working command. Purge behaviour was verified against seeded markers in an isolated temporary home, not against real data. Existing CI, packaging and release workflows are unchanged in behaviour (the packaging install-test script gained the desktop-filename and lowercase-DEB-name corrections from the earlier investigations).

## Remaining limitations

- Windows and macOS evidence covers the full installer lifecycle (download, verification, MSI/bundle install, shim/command invocation including `--version`, uninstall, purge) on hosted runners. GUI runtime, camera, microphone, D-Bus and screen-sharing on those platforms remain unverified and are not claimed from installer success.
- The Flatpak branch of `uninstall.sh` is implemented but was not exercised on any runner (no Flatpak app installed there); it is a short guarded call to `flatpak uninstall` and activates only when the app ID is listed.
- Linux `--version` needs the runtime libraries most desktop installs already have; the installer does not install system packages (per-user, no root by design), and the README troubleshooting notes the PATH and library cases.
- macOS installs to `~/Applications` by design (per-user, no admin prompt); a system-wide `/Applications` install is intentionally not offered.
