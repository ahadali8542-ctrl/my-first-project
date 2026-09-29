<#
  cleanup.ps1 - Remove Docker Desktop completely and clear junk files on C:

  HOW TO RUN (on your Windows laptop):
    1. Right-click Start -> "Terminal (Admin)" or "Windows PowerShell (Admin)"
    2. cd to the folder that contains this file
    3. Run:
         Set-ExecutionPolicy -Scope Process Bypass -Force
         .\cleanup.ps1

  The script asks before each step that deletes something you might care about.
  Save your work and close other apps first.
#>

#Requires -RunAsAdministrator
$ErrorActionPreference = 'SilentlyContinue'

function Get-FreeGB { [math]::Round((Get-PSDrive C).Free / 1GB, 2) }

function Confirm-Step($question) {
    $answer = Read-Host "$question [y/N]"
    return $answer -match '^(y|yes)$'
}

function Remove-Folder($path) {
    if (Test-Path $path) {
        Write-Host "  Deleting $path"
        Remove-Item -LiteralPath $path -Recurse -Force
    }
}

function Clear-FolderContents($path) {
    if (Test-Path $path) {
        Write-Host "  Emptying $path"
        Get-ChildItem -LiteralPath $path -Force | Remove-Item -Recurse -Force
    }
}

$startFree = Get-FreeGB
Write-Host "`nFree space on C: before cleanup: $startFree GB`n" -ForegroundColor Cyan

# ---------------------------------------------------------------------------
# 1. Docker Desktop - full removal
# ---------------------------------------------------------------------------
Write-Host "=== STEP 1: Remove Docker Desktop completely ===" -ForegroundColor Yellow
Write-Host "This deletes ALL Docker images, containers and volumes (including any databases in them)."
if (Confirm-Step "Uninstall Docker Desktop and delete all its data?") {

    Write-Host "  Stopping Docker processes..."
    Get-Process 'Docker Desktop', 'com.docker.*', 'dockerd', 'vpnkit*' | Stop-Process -Force
    Stop-Service com.docker.service -Force

    Write-Host "  Shutting down WSL..."
    wsl --shutdown

    # Remove Docker's WSL distros (these hold the big .vhdx disk files)
    foreach ($distro in 'docker-desktop', 'docker-desktop-data') {
        Write-Host "  Unregistering WSL distro $distro"
        wsl --unregister $distro 2>$null | Out-Null
    }

    # Run the official uninstaller if present, otherwise try winget
    $installer = "$env:ProgramFiles\Docker\Docker\Docker Desktop Installer.exe"
    if (Test-Path $installer) {
        Write-Host "  Running Docker Desktop uninstaller (may take a few minutes)..."
        Start-Process -FilePath $installer -ArgumentList 'uninstall', '--quiet' -Wait
    } elseif (Get-Command winget) {
        Write-Host "  Uninstalling Docker Desktop via winget..."
        winget uninstall --id Docker.DockerDesktop --silent --accept-source-agreements
    }

    # Leftover folders
    Remove-Folder "$env:ProgramFiles\Docker"
    Remove-Folder "$env:LOCALAPPDATA\Docker"
    Remove-Folder "$env:APPDATA\Docker"
    Remove-Folder "$env:APPDATA\Docker Desktop"
    Remove-Folder "$env:USERPROFILE\.docker"
    Remove-Folder "$env:ProgramData\Docker"
    Remove-Folder "$env:ProgramData\DockerDesktop"

    Write-Host "  Docker removed." -ForegroundColor Green
} else {
    Write-Host "  Skipped."
}

# ---------------------------------------------------------------------------
# 2. Temp files, Recycle Bin, Windows Update download cache
# ---------------------------------------------------------------------------
Write-Host "`n=== STEP 2: Temp files, Recycle Bin, update cache ===" -ForegroundColor Yellow
Clear-FolderContents $env:TEMP
Clear-FolderContents "$env:SystemRoot\Temp"

Write-Host "  Emptying Recycle Bin"
Clear-RecycleBin -Force

Write-Host "  Clearing Windows Update download cache"
Stop-Service wuauserv, bits -Force
Clear-FolderContents "$env:SystemRoot\SoftwareDistribution\Download"
Start-Service wuauserv, bits

Write-Host "  Clearing Delivery Optimization cache"
Delete-DeliveryOptimizationCache -Force

# ---------------------------------------------------------------------------
# 3. Windows Disk Cleanup (system files) run silently
# ---------------------------------------------------------------------------
Write-Host "`n=== STEP 3: Windows Disk Cleanup (system files) ===" -ForegroundColor Yellow
$cleanupKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches'
$categories = @(
    'Temporary Files', 'Temporary Setup Files', 'Old ChkDsk Files',
    'Update Cleanup', 'Windows Upgrade Log Files', 'Setup Log Files',
    'Windows Error Reporting Files', 'Delivery Optimization Files',
    'Device Driver Packages', 'Thumbnail Cache', 'Internet Cache Files',
    'D3D Shader Cache', 'System error memory dump files',
    'System error minidump files', 'Recycle Bin'
)
if (Confirm-Step "Also delete 'Previous Windows installation(s)' (Windows.old)? You won't be able to roll back Windows.") {
    $categories += 'Previous Installations'
}
foreach ($c in $categories) {
    if (Test-Path "$cleanupKey\$c") {
        Set-ItemProperty -Path "$cleanupKey\$c" -Name StateFlags0099 -Value 2 -Type DWord
    }
}
Write-Host "  Running cleanmgr (this can take 5-20 minutes)..."
Start-Process cleanmgr.exe -ArgumentList '/sagerun:99' -Wait

Write-Host "  Cleaning component store with DISM (can take a while)..."
Dism.exe /Online /Cleanup-Image /StartComponentCleanup | Out-Null

# ---------------------------------------------------------------------------
# 4. Developer caches (only if the tools are installed)
# ---------------------------------------------------------------------------
Write-Host "`n=== STEP 4: Developer caches ===" -ForegroundColor Yellow
if (Get-Command npm)   { Write-Host "  npm cache";   npm cache clean --force 2>$null | Out-Null }
if (Get-Command yarn)  { Write-Host "  yarn cache";  yarn cache clean 2>$null | Out-Null }
if (Get-Command pnpm)  { Write-Host "  pnpm store";  pnpm store prune 2>$null | Out-Null }
if (Get-Command pip)   { Write-Host "  pip cache";   pip cache purge 2>$null | Out-Null }
if (Get-Command conda) { Write-Host "  conda cache"; conda clean -a -y 2>$null | Out-Null }
Remove-Folder "$env:USERPROFILE\.gradle\caches"

# ---------------------------------------------------------------------------
# 5. Hibernation file (optional)
# ---------------------------------------------------------------------------
Write-Host "`n=== STEP 5: Hibernation file ===" -ForegroundColor Yellow
Write-Host "hiberfil.sys is about the size of your RAM. Turning it off disables Hibernate and Fast Startup (Sleep still works)."
if (Confirm-Step "Turn off hibernation?") {
    powercfg -h off
    Write-Host "  Hibernation off." -ForegroundColor Green
} else {
    Write-Host "  Skipped."
}

# ---------------------------------------------------------------------------
$endFree = Get-FreeGB
Write-Host "`nFree space on C: after cleanup: $endFree GB" -ForegroundColor Cyan
Write-Host "Recovered: $([math]::Round($endFree - $startFree, 2)) GB" -ForegroundColor Green
Write-Host "Restart your laptop to finish (some files are released only after a reboot)."
