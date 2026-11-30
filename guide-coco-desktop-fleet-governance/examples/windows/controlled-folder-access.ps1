<#
.SYNOPSIS
    Adds every local user's Downloads folder to Microsoft Defender Controlled Folder Access (CFA)
    and reports whether Cortex Code (CoCo) would be blocked from changing files there.

.DESCRIPTION
    Pair-programmed by SE Community + Cortex Code

    CFA blocks untrusted apps from modifying or deleting files in protected folders. It does not
    block reads, and Defender automatically trusts most apps by prevalence and reputation, so a
    signed, widely installed app may already be trusted. Run in Audit mode first and read the
    events this script prints before switching to Block.

    Prefer the Intune Endpoint security > Attack surface reduction profile for production;
    this script is for a pilot device. Run in an elevated PowerShell session.

.PARAMETER Mode
    Audit (default) logs what CFA would block (event 1124). Block enforces it (event 1123).

.EXAMPLE
    .\controlled-folder-access.ps1
    .\controlled-folder-access.ps1 -Mode Block
#>
[CmdletBinding()]
param(
    [ValidateSet('Audit', 'Block')]
    [string]$Mode = 'Audit'
)

$ErrorActionPreference = 'Stop'

$principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this script from an elevated PowerShell session (Run as administrator).'
}

# CFA accepts environment variables in protected folder paths but not wildcards,
# so add each existing profile's Downloads folder explicitly.
$downloads = Get-ChildItem -Path "$env:SystemDrive\Users" -Directory -ErrorAction SilentlyContinue |
    ForEach-Object { Join-Path $_.FullName 'Downloads' } |
    Where-Object { Test-Path -LiteralPath $_ }

if (-not $downloads) {
    throw "No Downloads folders found under $env:SystemDrive\Users. Check the profile location for this device."
}

$current = @((Get-MpPreference).ControlledFolderAccessProtectedFolders)
foreach ($folder in $downloads) {
    if ($current -notcontains $folder) {
        Add-MpPreference -ControlledFolderAccessProtectedFolders $folder
        Write-Host "Protected: $folder"
    }
    else {
        Write-Host "Already protected: $folder"
    }
}

$modeValue = if ($Mode -eq 'Block') { 'Enabled' } else { 'AuditMode' }
Set-MpPreference -EnableControlledFolderAccess $modeValue
Write-Host "Controlled Folder Access mode: $Mode"

# Show recent CFA events. 1123 = blocked, 1124 = audited (would have been blocked).
$events = Get-WinEvent -LogName 'Microsoft-Windows-Windows Defender/Operational' -MaxEvents 2000 -ErrorAction SilentlyContinue |
    Where-Object { $_.Id -in 1123, 1124 }

if (-not $events) {
    Write-Host 'No CFA events yet. Ask a pilot user to have the CoCo agent write a test file into Downloads, then rerun.'
}
else {
    $events | Select-Object -First 20 TimeCreated, Id, @{ n = 'Detail'; e = { ($_.Message -split "`n" | Select-String 'Process Name|Path').Line -join ' | ' } } |
        Format-Table -AutoSize -Wrap
    Write-Host 'If no event names the CoCo executable after a write attempt, Defender trusts it and CFA will not stop it.'
}
