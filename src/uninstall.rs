//! `whatsapprust --uninstall [--purge] [--yes]` handling.
//!
//! The installed `whatsapp` launcher intercepts these flags and
//! runs the platform uninstall script directly; the binary itself
//! accepts them too, so the command works however the user starts
//! it. This module only locates and runs that same uninstall
//! script (single source of truth for removal lists), with a
//! small direct-removal fallback for Unix when no script is
//! installed. Personal data is preserved unless `--purge` was
//! given and confirmed.

use std::path::{Path, PathBuf};
use std::process::Command;

/// Run the uninstall flow and return the process exit code.
pub fn run(purge: bool, yes: bool) -> i32 {
    #[cfg(windows)]
    {
        run_windows(purge, yes)
    }
    #[cfg(not(windows))]
    {
        run_unix(purge, yes)
    }
}

/// Candidate uninstall script locations, in preference order.
fn script_candidates(exe_dir: Option<&Path>, home: Option<&Path>) -> Vec<PathBuf> {
    let mut out = Vec::new();
    if let Some(dir) = exe_dir {
        // <prefix>/bin/<exe> -> <prefix>/share/whatsappRust/uninstall.sh
        out.push(
            dir.join("../share/whatsappRust/uninstall.sh")
                .clean_lexically(),
        );
        out.push(dir.join("uninstall.sh"));
    }
    if let Some(home) = home {
        out.push(
            home.join(".local/share/whatsappRust/uninstall.sh")
                .clean_lexically(),
        );
    }
    out.push(PathBuf::from("packaging/uninstall.sh"));
    out
}

trait CleanLexically {
    fn clean_lexically(&self) -> PathBuf;
}

impl CleanLexically for PathBuf {
    fn clean_lexically(&self) -> PathBuf {
        let mut out = PathBuf::new();
        for component in self.components() {
            match component {
                std::path::Component::ParentDir => {
                    out.pop();
                }
                std::path::Component::CurDir => {}
                other => out.push(other.as_os_str()),
            }
        }
        out
    }
}

#[cfg(not(windows))]
fn run_unix(purge: bool, yes: bool) -> i32 {
    let exe_dir = std::env::current_exe()
        .ok()
        .and_then(|exe| exe.parent().map(Path::to_path_buf));
    let home = std::env::var_os("HOME").map(PathBuf::from);
    for candidate in script_candidates(exe_dir.as_deref(), home.as_deref()) {
        if candidate.is_file() {
            let mut command = Command::new("sh");
            command.arg(&candidate).arg("--uninstall");
            if purge {
                command.arg("--purge");
            }
            if yes {
                command.arg("--yes");
            }
            return match command.status() {
                Ok(status) => status.code().unwrap_or(1),
                Err(error) => {
                    eprintln!(
                        "whatsappRust uninstall: cannot run {}: {error}",
                        candidate.display()
                    );
                    1
                }
            };
        }
    }
    eprintln!(
        "whatsappRust uninstall: no uninstall script found (looked next to the executable \
         and in ~/.local/share/whatsappRust). Reinstall with the installer and run \
         `whatsapp --uninstall`, or remove the files listed in packaging/uninstall.sh manually."
    );
    1
}

#[cfg(windows)]
fn run_windows(purge: bool, yes: bool) -> i32 {
    let exe_dir = std::env::current_exe()
        .ok()
        .and_then(|exe| exe.parent().map(Path::to_path_buf));
    let mut candidates = Vec::new();
    if let Some(dir) = &exe_dir {
        candidates.push(dir.join("uninstall.ps1"));
    }
    if let Ok(local) = std::env::var("LOCALAPPDATA") {
        candidates.push(PathBuf::from(local).join("Programs/whatsappRust/uninstall.ps1"));
    }
    for candidate in &candidates {
        if candidate.is_file() {
            let mut command = Command::new("powershell");
            command
                .args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File"])
                .arg(candidate)
                .arg("--uninstall")
                // The script must wait for this process to exit before
                // the MSI removes our files: Windows locks a running
                // exe, and an MSI uninstall attempted while we are
                // still alive to run the script fails with 1603.
                // Spawned detached (below) so we can exit at once.
                .args(["-WaitForProcessId", &std::process::id().to_string()]);
            if purge {
                command.arg("-Purge");
            }
            if yes {
                command.arg("-Yes");
            }
            return match command.spawn() {
                Ok(_) => {
                    println!(
                        "Uninstalling whatsappRust; this process exits now so the \
                             installer can remove its files."
                    );
                    0
                }
                Err(error) => {
                    eprintln!(
                        "whatsappRust uninstall: cannot run {}: {error}",
                        candidate.display()
                    );
                    1
                }
            };
        }
    }
    eprintln!(
        "whatsappRust uninstall: uninstall.ps1 not found next to the executable. \
         Remove whatsappRust from Settings > Apps instead."
    );
    1
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn candidates_prefer_installed_share_dir() {
        let exe_dir = Path::new("/home/tester/.local/bin");
        let home = Path::new("/home/tester");
        let found = script_candidates(Some(exe_dir), Some(home));
        assert_eq!(
            found[0],
            PathBuf::from("/home/tester/.local/share/whatsappRust/uninstall.sh")
        );
        assert_eq!(
            found[1],
            PathBuf::from("/home/tester/.local/bin/uninstall.sh")
        );
        assert_eq!(
            found[2],
            PathBuf::from("/home/tester/.local/share/whatsappRust/uninstall.sh")
        );
        assert_eq!(found[3], PathBuf::from("packaging/uninstall.sh"));
    }

    #[test]
    fn lexical_cleaning_resolves_parent_dirs() {
        let path = PathBuf::from("/a/b/../c/./uninstall.sh");
        assert_eq!(path.clean_lexically(), PathBuf::from("/a/c/uninstall.sh"));
    }
}
