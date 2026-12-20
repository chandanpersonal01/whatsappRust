#!/bin/sh
# whatsappRust per-user installer for Linux and macOS.
#
#   curl -fsSL https://raw.githubusercontent.com/chandanpersonal01/whatsappRust/integration/stable/packaging/install.sh | sh
#
# Resolves the latest published release, downloads the artifact for
# this OS/CPU, verifies it against the release SHA256SUMS manifest
# and that manifest's Ed25519 signature (trusted public key from
# assets/update-public-key.hex in this repository), then installs
# per-user (no root): the app binary, a `whatsapp` launcher command
# (which also handles `--uninstall`), desktop entry and icon on
# Linux, or the .app bundle in ~/Applications on macOS.
# Existing application data is never touched by installation.
set -eu

REPO="chandanpersonal01/whatsappRust"
RAW="https://raw.githubusercontent.com/$REPO/integration/stable"
PREFIX=${WHATSAPP_INSTALL_PREFIX:-"$HOME/.local"}

OS=$(uname -s)
ARCH_RAW=$(uname -m)
case "$ARCH_RAW" in
  x86_64 | amd64) ARCH="x86_64" ;;
  arm64 | aarch64) ARCH="arm64" ;;
  *) echo "install: unsupported CPU architecture: $ARCH_RAW" >&2; exit 1 ;;
esac
case "$OS" in
  Linux)
    if [ "$ARCH" = x86_64 ]; then TARGET="x86_64-unknown-linux-gnu"; else TARGET="aarch64-unknown-linux-gnu"; fi
    ASSET="whatsappRust-__TAG__-$TARGET.tar.gz"
    ;;
  Darwin)
    ASSET="whatsappRust-__TAG__-macos-universal.dmg"
    ;;
  *)
    echo "install: unsupported operating system: $OS (use packaging/install.ps1 on Windows)" >&2
    exit 1
    ;;
esac

EFFECTIVE=$(curl -fsSL -o /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest")
TAG=${EFFECTIVE##*/}
case "$TAG" in
  v[0-9]*.[0-9]*.[0-9]*) ;;
  *) echo "install: could not resolve a release tag from: $EFFECTIVE" >&2; exit 1 ;;
esac
ASSET=$(printf '%s' "$ASSET" | sed "s/__TAG__/$TAG/")
echo "Installing whatsappRust $TAG ($OS $ARCH_RAW)"

TMP=$(mktemp -d)
MOUNT=""
cleanup() {
  if [ -n "$MOUNT" ]; then hdiutil detach "$MOUNT" >/dev/null 2>&1 || true; fi
  rm -rf -- "$TMP"
}
trap cleanup EXIT INT TERM

BASE="https://github.com/$REPO/releases/download/$TAG"
curl -fsSL -o "$TMP/$ASSET" "$BASE/$ASSET"
curl -fsSL -o "$TMP/checksums.txt" "$BASE/checksums.txt"
curl -fsSL -o "$TMP/checksums.txt.sig" "$BASE/checksums.txt.sig"
curl -fsSL -o "$TMP/update-public-key.hex" "$RAW/assets/update-public-key.hex"

# --- Verify checksum of the artifact against the signed manifest ---
EXPECTED=$(awk -v a="$ASSET" '$2 == a || $2 == "./" a { print $1 }' "$TMP/checksums.txt")
if [ -z "$EXPECTED" ]; then
  echo "install: no checksum entry for $ASSET in $TAG checksums.txt" >&2
  exit 1
fi
if command -v sha256sum >/dev/null 2>&1; then
  ACTUAL=$(sha256sum "$TMP/$ASSET" | awk '{print $1}')
else
  ACTUAL=$(shasum -a 256 "$TMP/$ASSET" | awk '{print $1}')
fi
if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "install: checksum mismatch for $ASSET (expected $EXPECTED, got $ACTUAL)" >&2
  exit 1
fi

# --- Verify the manifest signature (Ed25519, RFC 8032) ---
cat > "$TMP/verify_ed25519.py" <<'PYEOF'
import hashlib, sys
q = 2**255 - 19
l = 2**252 + 27742317777372353535851937790883648493
def H(m): return hashlib.sha512(m).digest()
def inv(x): return pow(x, q - 2, q)
d = (-121665 * inv(121666)) % q
I = pow(2, (q - 1) // 4, q)
def xrecover(y):
    xx = (y * y - 1) * inv(d * y * y + 1)
    x = pow(xx, (q + 3) // 8, q)
    if (x * x - xx) % q != 0: x = (x * I) % q
    if x % 2 != 0: x = q - x
    return x
By = (4 * inv(5)) % q
Bx = xrecover(By)
B = (Bx % q, By % q)
def edwards(P, Q):
    x1, y1 = P; x2, y2 = Q
    x3 = (x1 * y2 + x2 * y1) * inv(1 + d * x1 * x2 * y1 * y2)
    y3 = (y1 * y2 + x1 * x2) * inv(1 - d * x1 * x2 * y1 * y2)
    return (x3 % q, y3 % q)
def scalarmult(P, e):
    if e == 0: return (0, 1)
    Q = scalarmult(P, e // 2)
    Q = edwards(Q, Q)
    if e & 1: Q = edwards(Q, P)
    return Q
def decodeint(s): return int.from_bytes(s, 'little')
def decodepoint(s):
    y = decodeint(s) & ((1 << 255) - 1)
    sign = (decodeint(s) >> 255) & 1
    x = xrecover(y)
    if (x & 1) != sign: x = q - x
    if (-x * x + y * y - 1 - d * x * x * y * y) % q != 0: raise ValueError('bad point')
    return (x, y)
def checkvalid(sig, m, pk):
    if len(sig) != 64 or len(pk) != 32: return False
    try:
        R = decodepoint(sig[:32]); A = decodepoint(pk)
    except ValueError:
        return False
    S = decodeint(sig[32:])
    if S >= l: return False
    h = decodeint(H(sig[:32] + pk + m)) % l
    return scalarmult(B, S) == edwards(R, scalarmult(A, h))
pub = bytes.fromhex(open(sys.argv[1]).read().strip())
sig = open(sys.argv[2], 'rb').read()
msg = open(sys.argv[3], 'rb').read()
sys.exit(0 if checkvalid(sig, msg, pub) else 1)
PYEOF
if ! python3 "$TMP/verify_ed25519.py" "$TMP/update-public-key.hex" "$TMP/checksums.txt.sig" "$TMP/checksums.txt"; then
  echo "install: signature verification failed for $TAG checksums.txt; refusing to install" >&2
  exit 1
fi
echo "Checksum and signature verified for $ASSET"

# --- The uninstaller, shipped next to the installed app ---
mkdir -p "$PREFIX/share/whatsappRust" "$PREFIX/bin"
if [ -f packaging/uninstall.sh ]; then
  cp packaging/uninstall.sh "$PREFIX/share/whatsappRust/uninstall.sh"
else
  curl -fsSL -o "$PREFIX/share/whatsappRust/uninstall.sh" "$RAW/packaging/uninstall.sh"
fi
chmod +x "$PREFIX/share/whatsappRust/uninstall.sh"

write_launcher() {
  # $1 = command the launcher ultimately execs with the user args
  cat > "$PREFIX/bin/whatsapp" <<EOF
#!/bin/sh
case "\${1:-}" in
  --uninstall|--purge) exec "$PREFIX/share/whatsappRust/uninstall.sh" "\$@" ;;
esac
exec $1 "\$@"
EOF
  chmod +x "$PREFIX/bin/whatsapp"
}

case "$OS" in
  Linux)
    if tar tzf "$TMP/$ASSET" | grep -E '^/' >/dev/null; then
      echo "install: refusing archive with absolute paths" >&2; exit 1
    fi
    if tar tzf "$TMP/$ASSET" | grep -E '(^|/)\.\.(/|$)' >/dev/null; then
      echo "install: refusing archive with parent-directory paths" >&2; exit 1
    fi
    mkdir -p "$TMP/extract"
    tar xzf "$TMP/$ASSET" -C "$TMP/extract"
    SRC="$TMP/extract/whatsappRust-$TAG-$TARGET"
    [ -x "$SRC/whatsappRust" ] || { echo "install: binary missing in archive" >&2; exit 1; }
    DE_SZ=$(dirname "$SRC/packaging/applications/io.github.chandan0000001.whatsappRust.desktop")
    DESKTOP_SRC="$DE_SZ/io.github.chandan0000001.whatsappRust.desktop"
    [ -f "$DESKTOP_SRC" ] || { echo "install: desktop entry missing in archive" >&2; exit 1; }

    install -Dm755 "$SRC/whatsappRust" "$PREFIX/bin/whatsappRust"
    install -Dm644 "$SRC/packaging/icons/whatsappRust.svg" "$PREFIX/share/icons/hicolor/scalable/apps/whatsappRust.svg"
    mkdir -p "$PREFIX/share/applications"
    EXEC_PATH="$PREFIX/bin/whatsapp" awk '
      function quote(path,   out, i, c) {
        out = "\""
        for (i = 1; i <= length(path); i++) {
          c = substr(path, i, 1)
          if (c == "\"" || c == "`" || c == "$" || c == "\\") out = out "\\"
          if (c == "%") out = out "%"
          out = out c
        }
        return out "\""
      }
      /^Exec=/ {
        rest = $0
        sub(/^Exec=[^ ]*[ ]*/, "", rest)
        print "Exec=" quote(ENVIRON["EXEC_PATH"]) (rest != "" ? " " rest : "")
        next
      }
      { print }
    ' "$DESKTOP_SRC" > "$PREFIX/share/applications/io.github.chandan0000001.whatsappRust.desktop"
    write_launcher "\"$PREFIX/bin/whatsappRust\""
    ;;
  Darwin)
    hdiutil verify "$TMP/$ASSET" >/dev/null
    MOUNT="$TMP/mount"
    mkdir -p "$MOUNT"
    hdiutil attach "$TMP/$ASSET" -readonly -nobrowse -mountpoint "$MOUNT" >/dev/null
    [ -d "$MOUNT/whatsappRust.app" ] || { echo "install: whatsappRust.app missing in DMG" >&2; exit 1; }
    mkdir -p "$HOME/Applications"
    rm -rf -- "$HOME/Applications/whatsappRust.app"
    cp -R "$MOUNT/whatsappRust.app" "$HOME/Applications/whatsappRust.app"
    hdiutil detach "$MOUNT" >/dev/null
    MOUNT=""
    write_launcher "\"$HOME/Applications/whatsappRust.app/Contents/MacOS/whatsappRust\""
    ;;
esac

case ":$PATH:" in
  *":$PREFIX/bin:"*) ;;
  *)
    echo "note: $PREFIX/bin is not on your PATH. Add it with:"
    echo "  export PATH=\"$PREFIX/bin:\$PATH\""
    ;;
esac
echo "Installed whatsappRust $TAG."
echo "Run it with: whatsapp"
echo "Uninstall (keeps your data): whatsapp --uninstall"
