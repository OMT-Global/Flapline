#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param()

$ErrorActionPreference = 'Stop'
if (![Environment]::Is64BitProcess) {
    throw 'Use a 64-bit elevated PowerShell window.'
}
$destination = Join-Path ([Environment]::SystemDirectory) 'Flapline.scr'
if (!(Test-Path -LiteralPath $destination -PathType Leaf)) {
    Write-Host 'Flapline is not installed in the system directory.'
    return
}
if ($PSCmdlet.ShouldProcess($destination, 'Remove Flapline screen saver and keep user preferences')) {
    Remove-Item -LiteralPath $destination
}
