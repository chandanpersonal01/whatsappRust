# Master Handoff Completion Report

- **Repository:** `chandanpersonal01/whatsappRust`
- **Upstream:** `crmne/zapfast` (default branch `main` at `1926cd8`, unchanged during this work)
- **Default branch:** `integration/stable`
- **Release:** [whatsappRust v0.22.3](https://github.com/chandanpersonal01/whatsappRust/releases/tag/v0.22.3), tag `v0.22.3` at `ebcbbe5`

## 1. Starting state

Work resumed from Phase 27 in progress: recovery PR #1 merged (`bf7e438`), repository transferred from `chandan0000001` to the `chandanpersonal01` organization (original account showed $0 owed; its Actions billing lock was not a debt), tag `v0.22.1` at `500e8b7` with a failed release run (unsigned macOS verification), and tag `v0.22.2` retargeted to `4129511` whose release run published an unsigned release and then failed only its post-release packaging job.

## 2. CI failures and exact root causes

| Run | Failure | Root cause (from logs) |
|---|---|---|
| 50482854873 | Clippy, Ubuntu/macOS/Windows tests, Windows ARM64, Nix x3 | One compile error E0499 in the screen-resize test loop from `0f55736`: decoded `Picture` borrowed the decoder across iterations |
| 50487341477 | Windows all-features, 1 test | `attachment_review_switches...` panicked "missing Edit picture": staged inspection thread had not reported a static picture within the probe frames |
| 50465656715 | macOS test job | Killed by its 60-minute job cap while queued ("exceeded maximum execution time of 1h0m0s"); same suites passed in 40-48 min in dispatch runs |
| 50473789499 | macOS all-features, 1 test | Screen-resize test expected the first post-resize AU at new dimensions; capture thread may emit one more old-size frame under load |
| 50510151509 | Publish job | `native-packages: missing signing key environment variable` (no secret configured) |
| 50516045294 | Packaging packages job | `missing release checksum`: generated `checksums.txt` used `./`-prefixed names the packaging tooling cannot match |
| 50516045294 | Packaging install legs (Debian/Ubuntu), then all legs on rerun | `test-install.sh` still expected `whatsappRust.desktop` (renamed to app-id name in Phase 26C), then `dpkg-query -W whatsappRust` against the lowercase DEB name `whatsapprust` |
| 50501030371 | All build jobs in dry run | Corrupt `Cargo.lock` stanza from the version-bump edit (dropped name/version keys, TOML parse error line 8533) |
| 50468707139 | macOS verify step | `stapler validate` exit 65 on an unsigned DMG (no Apple credentials) |
| 50468706971 | Docs build | `configure-pages` 404: GitHub Pages never enabled on this repository |

## 3. Fixes and commit hashes

| Commit | Fix |
|---|---|
| `e1d78f0` | Gate XDG isolated-profile test assertions to Linux/Unix-non-macOS, matching the function |
| `a917dd9` | Bounded wait for drawn controls in focus tests; packaging fixture repo correction (superseded by `f059a4a` approach) |
| `f059a4a` | Packaging PR runs validate configuration only (upstream fixture assets can never match fork names); install/AppImage jobs gated on explicit version |
| `8ba4f99` | Bounded probe loop in the demo review-button helper |
| `aac4792` | Build staged meta synchronously from already-known sniff result (all three inspection callers), plain `cargo fmt` applied |
| `4e7ce9f` | Drop each decoded picture before the next decode (E0499 fix) |
| `0f55736` | Screen-resize test receives frames until the resized picture arrives (monotonic assertions kept) |
| `83e1159` | Dry-run `SHA256SUMS` step uses `find` instead of `ls` globs under `pipefail` |
| `7e7f5a9` | Retry DMG `hdiutil verify` three times with backoff |
| `9b7ad51` | Explicit signed/unsigned macOS verification modes; Pages-optional docs workflow with build-only fallback |
| `4129511` | Remove mandatory update-manifest signing from publishing (superseded by signed restoration below) |
| `89386db` | Bare-filename checksum generation for packaging tooling |
| `793dd8f` | App-id desktop filename in package install test |
| `e7edadc` | Lowercase DEB package name in install test |
| `af612c3` | Fork-owned Ed25519 update key: new public key committed, conditional sign step restored, secret set in repository |
| `f7fec96` | Version bump to 0.22.3 (Cargo, lock, metainfo, docs versions, notes) |
| `d34da30` | Repair `Cargo.lock` stanza damaged by the bump edit |
| `ebcbbe5` | macOS CI test job timeout 60 to 90 minutes, matching Windows |

## 4. Verification evidence

- Push CI `50496345206` at `aac4792`: all 10 jobs passed.
- Full dispatch `50440686093` at `ebcbbe5`: all 10 jobs passed, including macOS tests, Windows tests (both feature sets), Debian 12, Windows ARM64 and all three Nix builds.
- Push CI `50571804249` at `ebcbbe5`: all 10 jobs passed (macOS test job 39m15s within its new limit).
- Release dry runs: `50446654217` (macOS unsigned-mode pass, checksum step failure diagnosed), `50452664000` (DMG verify flake diagnosed), `50460507779` and `50565704247` (0.22.3, full success, artifacts downloaded and checksum-verified locally).
- Docs workflow passes via the build-only fallback on every push since `9b7ad51`.
- Local checks on worthy commits: `cargo fmt --all --check`, `git diff --check`, YAML parsing, `cargo metadata --locked`. Local clippy/test execution remains blocked by the missing Arch `clang` package (libclang) on the maintainer machine; hosted CI is the test evidence.

## 5. Release tag and version

- `v0.22.1` at `500e8b7`: preserved, never moved or deleted. Its release run failed at macOS notarization verification.
- `v0.22.2` at `4129511`: retargeted once from `d34da30` with maintainer approval after its first run failed only at mandatory signing; that run then published the unsigned v0.22.2 release. Superseded by v0.22.3 below; left as published history.
- `v0.22.3` at `ebcbbe5`: current release. `Cargo.toml` and `Cargo.lock` agree on 0.22.3; metainfo and docs versions updated; app ID `io.github.chandan0000001.whatsappRust` and all installer upgrade identities unchanged.

## 6. Release URL

https://github.com/chandanpersonal01/whatsappRust/releases/tag/v0.22.3 (published 2026-12-20, tag run `50577248403`, every job passed including publish and all packaging install legs).

## 7. Artifact inventory (v0.22.3, verified by download)

`whatsappRust-v0.22.3-x86_64-unknown-linux-gnu.tar.gz`, `...-aarch64-unknown-linux-gnu.tar.gz`, `...-x86_64-pc-windows-msvc.zip`, `...-aarch64-pc-windows-msvc.zip`, `...-x86_64-pc-windows-msvc.msi`, `...-aarch64-pc-windows-msvc.msi`, `whatsappRust-v0.22.3-macos-universal.dmg`, `whatsappRust-v0.22.3-x86_64.flatpak`, `checksums.txt`, `SHA256SUMS`, `checksums.txt.sig`. Linux tarball contents inspected and the x86_64 binary executed (`whatsappRust 0.22.3`); DMG contents listed (app bundle, universal binary, Info.plist, icon, sounds); Windows zip contents listed. AppImage, DEB, RPM, Arch and Homebrew artifacts are built by the packaging job as workflow artifacts only and are deliberately **not** attached to the release.

## 8. Checksum and signature verification

Downloaded published assets re-hashed locally: every entry in `checksums.txt` matches (`sha256sum -c` OK for all 8 payload assets). `checksums.txt.sig` verified with OpenSSL against the committed public key (`assets/update-public-key.hex`, the fork key generated in `af612c3`): "Signature Verified Successfully". The private key exists only as the repository secret `ZAPFAST_UPDATE_SIGNING_KEY` and in the maintainer-machine backup at `~/.local/share/whatsappRust/signing/` (mode 600); it was never printed or committed. The in-app updater remains disabled until a reviewed fork mechanism ships, so the signature currently serves release integrity for manual verification.

## 9. Platform limitations (honest distinctions)

- Compiled and test-verified: Linux (Ubuntu, Debian 12, Nix x86_64/ARM64), Windows (tests, ARM64 compile check), macOS (tests, Nix ARM64 build).
- Packaging verified: Windows MSI build plus real install/update/uninstall test on `windows-latest`; Linux DEB/RPM install tests on Debian, Ubuntu, Fedora and openSUSE legs (all passed in the v0.22.3 tag run); Flatpak source and bundle builds; macOS DMG creation and structural verification.
- Runtime-verified: Linux on the maintainer's Arch machine; macOS demo smoke step runs in CI on dispatch. Windows and macOS GUI, camera, microphone, D-Bus and screen-sharing runtime behaviour are **not** independently verified and are not claimed from compilation alone.
- Unsigned platform builds: Windows executables are not Authenticode-signed and the macOS app is ad-hoc signed only, explicitly not notarized (unsigned-mode warning annotation in the release run). Users may see SmartScreen/Gatekeeper first-run prompts; the release notes say so.
- Hosted-runner limits encountered and worked around honestly: AppVeyor 60-minute quota (abandoned), GitHub macOS runner capacity delays, GitHub account billing lock on the original account ($0 owed, bypassed by organization transfer).

## 10. Upstream PR links and status

- **PR #1522** (already existed, no duplicate created): https://github.com/crmne/zapfast/pull/1522, commit `6f88ff9` on upstream `main` `1926cd8`. Upstream CI on it: advisories, quality, Ubuntu tests, Nix Linux and policy all passed; Debian/Windows ARM64 skipped by upstream PR design. Open, awaiting maintainer review. Never merge it ourselves.
- No other upstream PR has been opened. The memfd and offer-bound ports were investigated and reclassified: their target features do not exist upstream (no PipeWire/memfd code, no video-upgrade consent code), so they are fork-only improvements, not portable PRs.
- Next portable candidates, in order: LID atomic name merge (`put_lid` exists upstream), status reupload classification (`request_reupload` exists upstream), animation inbox generation guard (`Inbox` exists upstream), history visible-top tracking (`first_row_top` exists upstream). Each needs a manual port onto current upstream `main`, its fork tests, and a green upstream CI run on its own PR before review is requested.

## 11. Independent features added in this handoff

None. This handoff was stabilization and release engineering only: CI timeout repair, decoder-borrow and staged-inspection fixes, checksum-format fixes, signed/unsigned macOS modes, Pages-optional docs, fork signing key creation, and the v0.22.3 signed release. Product feature development resumes independently of upstream acceptance.

## 12. Remaining technical debt

- Fork signing custody: keep the backup private key safe; losing both copies means rotating to a new key and a new release. Platform code signing (Authenticode, Apple notarization) still needs fork-owned credentials before artifacts can be signed binaries rather than signed-manifest-only releases.
- External distribution (Homebrew tap, AUR, hosted apt/dnf/pacman repositories, Flathub, winget) is configured in files but points at upstream-owned destinations and stays disabled until fork-owned destinations and credentials exist.
- The in-app updater is disabled; re-enabling it needs this fork's signed feed reviewed end to end.
- Local Arch test execution needs the `clang` package for libclang; until then hosted CI is the test evidence of record.
- The macOS all-features screen-resize test remains timing-sensitive by design fix (bounded receive loop); if it flakes again on a loaded runner, investigate capture-thread delivery rather than raising the bound silently.
