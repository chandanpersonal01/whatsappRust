#!/bin/sh
# whatsappRust uninstaller for Linux and macOS (installed per-user).
#
#   whatsapp --uninstall
#   whatsapp --uninstall --purge [--yes]
#
# Default removal: binaries, launchers, desktop entry, icon and the
# installer's own metadata directory. Personal data (archives,
# sessions, settings, caches) is preserved. --purge additionally
# removes this application's own data directories after an explicit
# confirmation prompt (pass --yes in scripts). Nothing outside the
# explicit whatsappRust paths below is ever touched, and no
# wildcard deletion is used.
set -eu

PURGE=0
YES=0
for arg in "$@"; do
  case "$arg" in
    --uninstall) ;;
    --purge) PURGE=1 ;;
    --yes | -y) YES=1 ;;
    *) echo "whatsapp-uninstall: unknown argument: $arg" >&2; exit 2 ;;
  esac
done

# Resolve the install prefix from this script's installed location:
# <prefix>/share/whatsappRust/uninstall.sh
self_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
case "$self_dir" in
  */packaging)
    # Running from a repository checkout (tests / manual use).
    PREFIX=${WHATSAPP_INSTALL_PREFIX:-"$HOME/.local"}
    ;;
  *)
    PREFIX=$(dirname "$(dirname "$self_dir")")
    ;;
esac

APP_ID="io.github.chandan0000001.whatsappRust"

# Purge confirmation happens before anything is removed, so
# declining (or a non-interactive refusal) leaves the whole
# installation untouched.
if [ "$PURGE" = 1 ] && [ "$YES" != 1 ]; then
  if [ ! -t 0 ]; then
    echo "whatsapp-uninstall: refusing --purge without confirmation in a non-interactive shell." >&2
    echo "Re-run in a terminal and confirm, or pass --yes to confirm explicitly." >&2
    exit 1
  fi
  printf '%s' "Purge ALL whatsappRust application data (archives, sessions, settings, caches)? Type 'yes' to confirm: "
  read -r answer
  case "$answer" in
    yes | YES | Yes) ;;
    *)
      echo "Aborted: nothing was removed."
      exit 0
      ;;
  esac
fi

remove_path() {
  if [ -e "$1" ] || [ -L "$1" ]; then
    echo "Removing $1"
    rm -rf -- "$1"
  fi
}

case "$(uname -s)" in
  Linux)
    # A Flatpak install of the same application is removed as an
    # application (its data under ~/.var/app is preserved by
    # default and deleted only with --purge --delete-data).
    if command -v flatpak >/dev/null 2>&1 \
      && flatpak list --app --columns=application 2>/dev/null | grep -qx "$APP_ID"; then
      if [ "$PURGE" = 1 ]; then
        flatpak uninstall -y --delete-data "$APP_ID"
      else
        flatpak uninstall -y "$APP_ID"
      fi
    fi
    ;;
esac

remove_path "$PREFIX/bin/whatsapp"
remove_path "$PREFIX/bin/whatsappRust"
remove_path "$PREFIX/share/applications/$APP_ID.desktop"
remove_path "$PREFIX/share/icons/hicolor/scalable/apps/whatsappRust.svg"

case "$(uname -s)" in
  Darwin)
    remove_path "$HOME/Applications/whatsappRust.app"
    ;;
esac

if [ "$PURGE" = 1 ]; then
  case "$(uname -s)" in
    Linux)
      remove_path "$HOME/.config/whatsappRust"
      remove_path "$HOME/.local/share/whatsapprust"
      remove_path "$HOME/.local/state/whatsapprust"
      remove_path "$HOME/.cache/whatsapprust"
      remove_path "$HOME/.var/app/$APP_ID"
      ;;
    Darwin)
      remove_path "$HOME/Library/Application Support/$APP_ID"
      remove_path "$HOME/Library/Caches/$APP_ID"
      remove_path "$HOME/Library/Logs/$APP_ID"
      remove_path "$HOME/Library/Preferences/$APP_ID.plist"
      remove_path "$HOME/Library/Saved Application State/$APP_ID.savedState"
      ;;
  esac
fi

# Install metadata last of the application files (this script lives
# in it; the running shell keeps its inode open, so unlinking the
# directory here is safe).
remove_path "$PREFIX/share/whatsappRust"

echo "whatsappRust application files removed."
if [ "$PURGE" = 1 ]; then
  echo "Application data purged. Other applications and unrelated files were not touched."
else
  echo "Your whatsappRust data was preserved (archives, sessions and settings)."
  echo "To delete it too, run: whatsapp --uninstall --purge"
fi
