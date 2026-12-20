# whatsappRust installer for Windows (x86_64 and ARM64).
#
#   curl.exe -fL "https://raw.githubusercontent.com/chandanpersonal01/whatsappRust/integration/stable/packaging/install.ps1" -o "$env:TEMP\whatsapp-install.ps1"
#   powershell -ExecutionPolicy Bypass -File "$env:TEMP\whatsapp-install.ps1"
#
# Resolves the latest published release, downloads its MSI plus the
# signed checksum manifest, verifies the artifact SHA-256 and the
# manifest Ed25519 signature (trusted public key from
# assets/update-public-key.hex in this repository), installs the
# per-user MSI, and puts a `whatsapp` command shim on the user PATH
# (works from both PowerShell and CMD, including
# `whatsapp --uninstall`). No administrator rights are required for
# the per-user MSI. Existing application data is never touched.
$ErrorActionPreference = 'Stop'

$Repo = 'chandanpersonal01/whatsappRust'
$Raw = "https://raw.githubusercontent.com/$Repo/integration/stable"

function Get-Curl {
  $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
  if (-not $curl) { throw "curl.exe not found; Windows 10 or newer is required" }
  $curl.Source
}
$Curl = Get-Curl

function Invoke-Download([string]$Url, [string]$Out) {
  & $Curl -fsSL -o $Out $Url
  if ($LASTEXITCODE -ne 0) { throw "Download failed: $Url" }
}

# --- Ed25519 verification (RFC 8032, pure .NET BigInteger) ---
Add-Type -AssemblyName System.Numerics
$script:Q = [System.Numerics.BigInteger]::Pow(2, 255) - 19
$script:L = [System.Numerics.BigInteger]::Pow(2, 252) + [System.Numerics.BigInteger]::Parse('27742317777372353535851937790883648493')
function Mod-Q([System.Numerics.BigInteger]$x) {
  $r = $x % $script:Q
  if ($r -lt 0) { $r += $script:Q }
  return $r
}
function Inv-Q([System.Numerics.BigInteger]$x) {
  return [System.Numerics.BigInteger]::ModPow((Mod-Q $x), $script:Q - 2, $script:Q)
}
$script:D = Mod-Q ((-121665 * (Inv-Q 121666)))
function XRecover([System.Numerics.BigInteger]$y) {
  $y2 = $y * $y
  $xx = Mod-Q (($y2 - 1) * (Inv-Q ($script:D * $y2 + 1)))
  $x = [System.Numerics.BigInteger]::ModPow($xx, ($script:Q + 3) / 8, $script:Q)
  if ((Mod-Q ($x * $x - $xx)) -ne 0) {
    $I = [System.Numerics.BigInteger]::ModPow(2, ($script:Q - 1) / 4, $script:Q)
    $x = Mod-Q ($x * $I)
  }
  if (($x % 2) -ne 0) { $x = $script:Q - $x }
  return $x
}
function Point-Add($P, $Q) {
  $x1 = $P[0]; $y1 = $P[1]; $x2 = $Q[0]; $y2 = $Q[1]
  $t = Mod-Q ($script:D * $x1 * $x2 * $y1 * $y2)
  $x3 = Mod-Q (($x1 * $y2 + $x2 * $y1) * (Inv-Q (1 + $t)))
  $y3 = Mod-Q (($y1 * $y2 + $x1 * $x2) * (Inv-Q (1 - $t)))
  return ,@($x3, $y3)
}
function ScalarMult($P, [System.Numerics.BigInteger]$e) {
  $result = @([System.Numerics.BigInteger]::Zero, [System.Numerics.BigInteger]::One)
  $addend = $P
  while ($e -gt 0) {
    if (($e % 2) -eq 1) { $result = Point-Add $result $addend }
    $addend = Point-Add $addend $addend
    $e = $e / 2
  }
  return $result
}
function ConvertTo-BigInt([byte[]]$bytes) {
  # Little-endian unsigned into BigInteger (append zero byte for sign).
  $padded = New-Object byte[] ($bytes.Length + 1)
  [Array]::Copy($bytes, $padded, $bytes.Length)
  return [System.Numerics.BigInteger]::new($padded)
}
function Decode-Point([byte[]]$bytes) {
  $mask = [byte[]](0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff,0x7f)
  $yb = New-Object byte[] 32
  for ($i = 0; $i -lt 32; $i++) { $yb[$i] = $bytes[$i] -band $mask[$i] }
  $sign = ($bytes[31] -shr 7) -band 1
  $y = ConvertTo-BigInt $yb
  $x = XRecover $y
  if (($x.IsEven -and $sign -eq 1) -or (-not $x.IsEven -and $sign -eq 0)) { $x = $script:Q - $x }
  # On-curve check: -x^2 + y^2 = 1 + d x^2 y^2 (mod q)
  $lhs = Mod-Q ((0 - $x * $x) + $y * $y - 1 - $script:D * $x * $x * $y * $y)
  if ($lhs -ne 0) { throw "Ed25519 point decode failed (not on curve)" }
  return ,@($x, $y)
}
function Test-Ed25519([byte[]]$Sig, [byte[]]$Msg, [byte[]]$Pub) {
  if ($Sig.Length -ne 64 -or $Pub.Length -ne 32) { return $false }
  $R = Decode-Point $Sig[0..31]
  $A = Decode-Point $Pub
  $S = ConvertTo-BigInt $Sig[32..63]
  if ($S -ge $script:L) { return $false }
  $sha = [System.Security.Cryptography.SHA512]::Create()
  $hashInput = New-Object byte[] ($Sig.Length - 32 + $Pub.Length + $Msg.Length)
  [Array]::Copy($Sig, 0, $hashInput, 0, 32)
  [Array]::Copy($Pub, 0, $hashInput, 32, $Pub.Length)
  [Array]::Copy($Msg, 0, $hashInput, 32 + $Pub.Length, $Msg.Length)
  $h = ConvertTo-BigInt ($sha.ComputeHash($hashInput)) % $script:L
  $By = Mod-Q (4 * (Inv-Q 5))
  $B = ,@((XRecover $By), $By)
  $left = ScalarMult $B $S
  $right = Point-Add $R (ScalarMult $A $h)
  return ($left[0] -eq $right[0]) -and ($left[1] -eq $right[1])
}

# --- Resolve latest release tag via the releases/latest redirect ---
$effective = (& $Curl -fsSL -o NUL -w '%{url_effective}' "https://github.com/$Repo/releases/latest").Trim()
$tag = $effective.Split('/')[-1]
if ($tag -notmatch '^v[0-9]+\.[0-9]+\.[0-9]+') { throw "Could not resolve a release tag from: $effective" }
Write-Host "Installing whatsappRust $tag"

# --- Architecture and asset ---
$arch = $env:PROCESSOR_ARCHITECTURE
if (-not $arch -or $arch -eq 'x86') { $arch = $env:PROCESSOR_ARCHITEW6432 }
$asset = switch ($arch) {
  'AMD64' { "whatsappRust-$tag-x86_64-pc-windows-msvc.msi" }
  'ARM64' { "whatsappRust-$tag-aarch64-pc-windows-msvc.msi" }
  default { throw "Unsupported Windows architecture: $arch" }
}

$tmp = Join-Path $env:TEMP ("whatsappRust-install-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $tmp | Out-Null
try {
  $base = "https://github.com/$Repo/releases/download/$tag"
  $msi = Join-Path $tmp $asset
  $manifest = Join-Path $tmp 'checksums.txt'
  $sig = Join-Path $tmp 'checksums.txt.sig'
  $pubHexFile = Join-Path $tmp 'update-public-key.hex'
  Invoke-Download "$base/$asset" $msi
  Invoke-Download "$base/checksums.txt" $manifest
  Invoke-Download "$base/checksums.txt.sig" $sig
  $localPub = Join-Path $PSScriptRoot '..\assets\update-public-key.hex'
  if (Test-Path $localPub) {
    Copy-Item $localPub $pubHexFile -Force
  } else {
    Invoke-Download "$Raw/assets/update-public-key.hex" $pubHexFile
  }

  # SHA-256 against the manifest entry for this asset.
  $expected = $null
  foreach ($line in Get-Content $manifest) {
    $parts = $line.Trim() -split '\s+'
    if ($parts.Count -ge 2 -and ($parts[1].TrimStart('./') -eq $asset)) { $expected = $parts[0].ToLower(); break }
  }
  if (-not $expected) { throw "No checksum entry for $asset in $tag checksums.txt" }
  $actual = (Get-FileHash $msi -Algorithm SHA256).Hash.ToLower()
  if ($actual -ne $expected) { throw "Checksum mismatch for $asset (expected $expected, got $actual)" }

  # Ed25519 signature over checksums.txt with the committed public key.
  $pubHex = (Get-Content $pubHexFile -Raw).Trim()
  $pub = New-Object byte[] 32
  for ($i = 0; $i -lt 32; $i++) { $pub[$i] = [Convert]::ToByte($pubHex.Substring($i * 2, 2), 16) }
  $sigBytes = [IO.File]::ReadAllBytes($sig)
  $msgBytes = [IO.File]::ReadAllBytes($manifest)
  if (-not (Test-Ed25519 $sigBytes $msgBytes $pub)) {
    throw "Signature verification failed for $tag checksums.txt; refusing to install"
  }
  Write-Host "Checksum and signature verified for $asset"

  # Install through the per-user MSI.
  $proc = Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /passive /norestart" -Wait -PassThru
  if ($proc.ExitCode -notin 0, 3010, 1641) { throw "MSI installation failed with exit code $($proc.ExitCode)" }
} finally {
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

$installDir = Join-Path $env:LOCALAPPDATA 'Programs\whatsappRust'
if (-not (Test-Path (Join-Path $installDir 'whatsappRust.exe'))) {
  throw "MSI reported success but $installDir\whatsappRust.exe was not found"
}

# Uninstaller next to the app (single source: packaging/uninstall.ps1).
$uninstallLocal = Join-Path $PSScriptRoot 'uninstall.ps1'
if (Test-Path $uninstallLocal) {
  Copy-Item $uninstallLocal (Join-Path $installDir 'uninstall.ps1') -Force
} else {
  Invoke-Download "$Raw/packaging/uninstall.ps1" (Join-Path $installDir 'uninstall.ps1')
}

# Command shim: works from both PowerShell and CMD.
$shimLines = @(
  '@echo off',
  'if "%~1"=="--uninstall" goto uninstall',
  'if "%~1"=="--purge" goto uninstall',
  '"%~dp0whatsappRust.exe" %*',
  'exit /b %ERRORLEVEL%',
  ':uninstall',
  'powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1" %*',
  'exit /b %ERRORLEVEL%'
)
Set-Content -Path (Join-Path $installDir 'whatsapp.cmd') -Value $shimLines -Encoding ASCII

# User PATH (per-user, no admin needed).
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$entries = @()
if ($userPath) { $entries = $userPath -split ';' | Where-Object { $_ } }
if ($entries -notcontains $installDir) {
  [Environment]::SetEnvironmentVariable('Path', (($entries + $installDir) -join ';'), 'User')
  Write-Host "note: open a new terminal so the updated PATH takes effect."
}

Write-Host "Installed whatsappRust $tag."
Write-Host "Run it with: whatsapp"
Write-Host "Uninstall (keeps your data): whatsapp --uninstall"
