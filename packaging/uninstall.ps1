# whatsappRust uninstaller for Windows (per-user MSI install).
#
#   whatsapp --uninstall
#   whatsapp --uninstall --purge
#
# Default: uninstalls the MSI (removing the application files and
# shortcuts), removes the whatsapp command shim and its PATH entry,
# and preserves all personal data. --purge additionally removes
# whatsappRust's own application-data directories after explicit
# confirmation (pass -Yes in scripts). Nothing outside the explicit
# whatsappRust paths below is touched.
[CmdletBinding()]
param(
  [switch]$Purge,
  [switch]$Yes,
  [int]$WaitForProcessId = 0,
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$Remaining
)
$ErrorActionPreference = 'Stop'

# The whatsapp.cmd shim forwards `--uninstall`/`--purge` verbatim;
# accept them (and -Purge/-Yes switch forms) from any source.
foreach ($arg in $Remaining) {
  if ($arg -eq '--purge') { $Purge = $true }
  elseif ($arg -eq '--yes' -or $arg -eq '-yes') { $Yes = $true }
}

if ($Purge -and -not $Yes) {
  if ([Console]::IsInputRedirected) {
    Write-Error "Refusing --purge without confirmation in a non-interactive shell. Re-run in a terminal and confirm, or pass -Yes to confirm explicitly."
    exit 1
  }
  $answer = Read-Host "Purge ALL whatsappRust application data (archives, sessions, settings, caches)? Type 'yes' to confirm"
  if ($answer -ne 'yes') {
    Write-Host "Aborted: nothing was removed."
    exit 0
  }
}

$installDir = $PSScriptRoot
if (-not $installDir) { $installDir = Join-Path $env:LOCALAPPDATA 'Programs\whatsappRust' }

# When the app binary itself started us (whatsappRust.exe --uninstall),
# it passed its own pid and exited at once: wait for it to be gone
# before touching the MSI, because Windows locks a running exe and
# the removal would fail with 1603. The launcher shim does not pass
# a pid and needs no wait.
if ($WaitForProcessId -gt 0) {
  Wait-Process -Id $WaitForProcessId -ErrorAction SilentlyContinue
}

# Uninstall the MSI by its registered product code.
$uninstallRoots = @(
  'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$product = Get-ItemProperty $uninstallRoots -ErrorAction SilentlyContinue |
  Where-Object { $_.DisplayName -eq 'whatsappRust' } |
  Select-Object -First 1
if ($product) {
  Write-Host "Uninstalling whatsappRust MSI $($product.PSChildName) ..."
  $msiLog = Join-Path $env:TEMP 'whatsappRust-uninstall.log'
  $proc = Start-Process msiexec.exe -ArgumentList "/x $($product.PSChildName) /passive /norestart /l*v `"$msiLog`"" -Wait -PassThru
  if ($proc.ExitCode -notin 0, 3010, 1641) {
    if (Test-Path $msiLog) {
      Get-Content $msiLog | Select-String -Pattern 'Error|Return value 3|RefuseWhileRunning|WHATSAPPRUNNING' | Select-Object -Last 20 | ForEach-Object { Write-Host $_.Line }
    }
    Write-Error "MSI uninstall failed with exit code $($proc.ExitCode) (log: $msiLog)"
    exit $proc.ExitCode
  }
  Remove-Item $msiLog -Force -ErrorAction SilentlyContinue
} else {
  Write-Host "No registered whatsappRust MSI found; removing command shim files only."
}

# Command shim and PATH entry (the MSI removes its own files and
# shortcuts; the shim and this script are installer-added files).
# The shim is a batch file CMD is still executing when this script
# runs, so deleting it now makes CMD lose its place and report
# "The system cannot find the path specified". Schedule its
# deletion (and this script's) a few seconds out, after the shim
# has exited, instead of removing them inline.
$shim = Join-Path $installDir 'whatsapp.cmd'
$selfPath = $PSCommandPath
if (Test-Path $shim) {
  $deleteCmd = "timeout /t 3 /nobreak >nul & del /f `"$shim`""
  if ($selfPath) { $deleteCmd += " & del /f `"$selfPath`"" }
  $deleteCmd += " & rmdir `"$installDir`" 2>nul"
  Start-Process cmd.exe -ArgumentList "/c $deleteCmd" -WindowStyle Hidden
}
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if ($userPath) {
  $entries = $userPath -split ';' | Where-Object { $_ -and $_ -ne $installDir }
  [Environment]::SetEnvironmentVariable('Path', ($entries -join ';'), 'User')
}

if ($Purge) {
  $dataRoots = @(
    (Join-Path $env:APPDATA 'io.github.chandan0000001\whatsappRust')
    (Join-Path $env:LOCALAPPDATA 'io.github.chandan0000001\whatsappRust')
  )
  foreach ($dir in $dataRoots) {
    if (Test-Path $dir) {
      Write-Host "Purging $dir"
      Remove-Item $dir -Recurse -Force
    }
  }
}

# This script and the install directory are removed by the
# delayed deleter scheduled above, after the shim has exited.

Write-Host "whatsappRust application files removed."
if ($Purge) {
  Write-Host "Application data purged. Other applications and unrelated files were not touched."
} else {
  Write-Host "Your whatsappRust data was preserved (archives, sessions and settings)."
  Write-Host "To delete it too, run: whatsapp --uninstall --purge"
}
