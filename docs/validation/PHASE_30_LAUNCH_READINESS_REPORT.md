# Phase 30 Launch Readiness Report

- **Repository:** `chandanpersonal01/whatsappRust`, branch `integration/stable` at `cdccf77` plus this report
- **Current release:** v0.22.3 (unchanged in this phase; no new version, tag or assets)
- **Scope:** independent product only. No upstream work was done.

## 1. Installation verification matrix

Evidence levels are kept separate: **static** = script/configuration inspection,
**install** = hosted-runner or local installation lifecycle executed,
**runtime** = the application itself actually ran.

| Platform | Static | Install lifecycle | Runtime |
|---|---|---|---|
| Arch Linux (maintainer machine) | Installer scripts reviewed | **Done locally**: real download of latest release, signature+checksum verification, per-user install, launcher, `whatsapp --uninstall` with data preserved (5 pre-existing state files intact), reinstall | **Limited**: launched to login/link screen only (no account linked by design in this audit); `--version` works; see section 5 measurements |
| Ubuntu 24.04 (hosted) | ✓ | **Done**: installer workflow Linux job (install, launcher, desktop entry validation, uninstall, reinstall, purge) run `50584486002` | `--version` only |
| Debian 12 and 13 (hosted containers) | ✓ | **Done**: packaging install legs in dispatch run `50592269829` at `cdccf77`, all legs passed including runtime-library dlopen checks and removal checks | `--version` inside install test |
| Fedora 41 and latest (hosted containers) | ✓ | **Done**: same dispatch, both legs passed on x86_64 and ARM64 runners | `--version` inside install test |
| openSUSE Leap 16 (hosted container) | ✓ | **Done**: same dispatch, both legs passed | `--version` inside install test |
| Windows 11 x64 (hosted `windows-latest`) | WiX sources validated by building | **Done**: installer workflow Windows job (MSI install, `whatsapp.cmd` from CMD and PowerShell, uninstall preserving seeded data, reinstall, purge) | `--version` via shim only; GUI runtime not tested on Windows |
| Windows ARM64 | MSI asset exists and checksum-verified from the published release | **Not executed**: no ARM64 Windows runner was used; the installer script's architecture detection is static-reviewed only | Not tested |
| macOS Apple Silicon (hosted `macos-latest`) | Universal DMG inspected (app bundle, universal binary, Info.plist, icon, sounds) | **Done**: installer workflow macOS job (DMG download and verification, install to `~/Applications`, launcher, uninstall, reinstall, purge) | `--version` only; GUI runtime not tested |
| macOS Intel | `lipo` slice verification in CI/release jobs (x86_64 slice present in the universal binary) | **Not executed on Intel hardware**; the same universal DMG installs on Apple Silicon runners | Not tested |

Flatpak: source and bundle builds pass in CI. The per-user installer's Flatpak uninstall branch is implemented but was not exercised on a runner (no Flatpak app installed there); on Linux the script uninstalls a Flatpak copy only when the app ID is listed.

## 2. Universal uninstall verification

- `whatsapp --uninstall` verified end-to-end on Linux (local Arch machine and isolated test home), macOS hosted runner, and Windows hosted runner from both CMD and PowerShell invocation paths. It removes binaries, launchers, desktop entry, icon and installer metadata, runs the MSI uninstaller on Windows, and preserves all seeded/existing personal data. No unrelated files are touched: removal lists are explicit application-owned paths only.
- `whatsapp --uninstall --purge` verified in isolated test homes and on runners: confirmation is required before any data deletion (interactive prompt, or `--yes` in scripts; non-interactive shells without `--yes` refuse before removing anything, a behaviour change made during testing so declining leaves the whole installation intact). Purge removes only whatsappRust's own config/state/share/cache data roots. Real user data on the maintainer machine was never purged during this audit.

## 3. README audit

Checked item by item against the current `README.md`: project description ✓, fork differences ✓, one-command Linux/macOS install ✓, Windows PowerShell and CMD instructions ✓, manual download table with correct asset names ✓, architecture handling (installer auto-detection plus per-architecture assets) ✓, Flatpak file install ✓, update instructions (re-run installer; in-app updater disabled) ✓, common uninstall command shown prominently with data-preservation explanation ✓, `--purge` complete removal ✓, troubleshooting (PATH, Gatekeeper, SmartScreen, verification failure, Flatpak coexistence) ✓, checksum verification instructions ✓, known limitations section ✓, license and upstream attribution ✓, screenshots in the closing details block ✓. All documented URLs are the verified existing release/script paths; no URL was invented. No README gap requiring a code change was found; the only stale item is the pre-existing status prose, which still describes itself as a fork differing from ZapFast and remains accurate.

## 4. Documentation website status

GitHub Pages is **not enabled** on this repository (Pages API returns 404, verified in this audit and in CI). The docs workflow therefore builds the site and uploads it as a workflow artifact with a clear warning, and skips deployment. To enable the website, the maintainer needs only repository settings, no code change:

1. Repository **Settings → Pages**.
2. Under **Build and deployment**, set **Source** to **GitHub Actions**.
3. Save, then re-run the Docs workflow (Actions → Docs → Run workflow); the existing `pages-check` job will detect the site and the shared publisher will deploy it.

Until step 2 is done there is deliberately no website URL to claim. The docs build itself (all pages) passes in CI either way (Docs run `50565657078` and its successors).

## 5. Product quality audit (measurements taken this phase)

Measured on the maintainer Arch machine with an isolated profile, linked account absent by design, release binary:

- **Startup:** log shows the link screen state about 2 seconds after launch.
- **Idle memory:** 176,668 KB RSS after 12 seconds at the login screen, 35 threads. For scale, the Phase 17 baseline at the QR/link screen was 161,440 KB RSS; the current build is the same order of magnitude.
- **Idle CPU:** 6 scheduler ticks over a 5-second idle sample, about 1.2% of one core; lifetime average including startup about 2.5%.
- **Shutdown:** SIGTERM terminates immediately (13 ms) with no hang, but the process dies by signal rather than exiting through a clean handler (exit reported as terminated-by-signal). This is the one concrete wart found: a graceful SIGTERM/SIGINT handler is a small, well-scoped first fix for the next cycle.
- **Media playback, calls, screen sharing, notifications, themes, error handling:** not re-exercised live in this audit (no account linking by automation, per standing rules). Existing evidence stands from the validation reports: demo-mode layout tests for every screen run in CI on Linux/Windows/macOS, media/call unit tests pass in the full suites on all three hosted platforms, and live-account behaviours remain maintainer checklist items in `INTERACTIVE_TESTING_REPORT.md`. No claim beyond that is made here.

## 6. Release policy compliance

v0.22.3, its tag and its published assets are unchanged by this phase. No new version was created, no asset was regenerated, and no external publishing destination was enabled.

## 7. Proposed next independent development cycle (for approval, not started)

In the maintainer's priority order, with the first measurable step for each:

1. **Idle RAM:** keep the measurement method used here (isolated profile, `/proc` RSS sampling) as a scripted baseline, then profile texture/image caches at the login and chat screens.
2. **Background CPU:** extend the same sampling to a linked account idle session (maintainer-run), and audit wakeups from animation, network polling and timers.
3. **GIF/sticker smoothness:** frame-budget checks for animated stickers/GIFs in the demo harness before/after any change.
4. **Call stability:** live two-account call tests are maintainer-run; code work should be limited to logged failure modes from those sessions.
5. **Upload/download reliability:** existing size-limit and re-upload paths already have tests; next step is field-failure triage from user reports, not speculative rewrites.
6. **Startup/shutdown:** add graceful SIGTERM/SIGINT handling (found in section 5) plus a startup-time regression check in CI using the demo shot timing already present in the macOS job.

Stopping here for maintainer approval of the next cycle, as instructed.
