# PowerShell 7. Use disposable files and mock every GitHub and signature call.
$ErrorActionPreference = 'Stop'
$previousSha = $env:GITHUB_SHA
$scratch = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString())
$fixture = @{}
$fixture.uploaded = @()
$fixture.peeled = $true
$fixture.revision = 'a' * 40
$fixture.draft = $false
$fixture.asset = 'Flapline-1.2.3-macOS.dmg'
$fixture.signatureStatus = 'Valid'
$fixture.timestamp = $true
$fixture.uploadExit = 0

function git {
    $global:LASTEXITCODE = 0
    if ($args[0] -eq 'rev-parse') { return $env:GITHUB_SHA }
    if ($args[0] -ne 'ls-remote') { throw 'Unexpected git invocation.' }
    if ($fixture.peeled) {
        "$('f' * 40)`trefs/tags/v1.2.3"
        "$($fixture.revision)`trefs/tags/v1.2.3^{}"
    } else {
        "$($fixture.revision)`trefs/tags/v1.2.3"
    }
}

function gh {
    $global:LASTEXITCODE = 0
    if ($args[0] -ne 'release' -or $args[2] -ne 'v1.2.3') { throw 'Unexpected GitHub operation.' }
    if ($args[1] -eq 'view') {
        return @{ tagName = 'v1.2.3'; isDraft = $fixture.draft; assets = @(@{ name = $fixture.asset }) } | ConvertTo-Json -Depth 4
    }
    if ($args[1] -ne 'upload') { throw 'Unexpected release operation.' }
    $fixture.uploaded = $args[3..($args.Length - 1)]
    $global:LASTEXITCODE = $fixture.uploadExit
}

function Get-AuthenticodeSignature([string]$LiteralPath) {
    if (!(Test-Path -LiteralPath $LiteralPath)) { throw 'Missing file.' }
    return @{ Status = $fixture.signatureStatus; SignerCertificate = $true; TimeStamperCertificate = $fixture.timestamp }
}

function Expect-Failure([string]$Reason) {
    try { & $releaseScript -Step Publish -Version '1.2.3' }
    catch {
        if ($_.Exception.Message -notlike "*$Reason*") { throw }
        return
    }
    throw "Expected release failure containing $Reason."
}

try {
    $env:GITHUB_SHA = $fixture.revision
    $releaseScript = Join-Path $scratch 'Windows/release.ps1'
    New-Item -Path (Split-Path $releaseScript) -ItemType Directory -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'release.ps1') -Destination $releaseScript
    foreach ($rid in 'win-x64', 'win-arm64') {
        $folder = New-Item -Path (Join-Path $scratch "artifacts/$rid") -ItemType Directory -Force
        Set-Content -LiteralPath (Join-Path $folder.FullName 'Flapline.scr') -Value $rid
    }
    & $releaseScript -Step Check -Version '1.2.3'
    $fixture.peeled = $false
    & $releaseScript -Step Check -Version '1.2.3'
    $fixture.revision = 'b' * 40
    Expect-Failure 'does not match'
    $fixture.revision = $env:GITHUB_SHA
    $fixture.draft = $true
    Expect-Failure 'published release'
    $fixture.draft = $false
    $fixture.asset = 'Flapline-1.2.3-win-arm64.scr.sha256'
    Expect-Failure 'already exist'
    $fixture.asset = 'Flapline-1.2.3-macOS.dmg'
    $fixture.timestamp = $false
    Expect-Failure 'timestamp'
    $fixture.timestamp = $true
    $fixture.signatureStatus = 'HashMismatch'
    Expect-Failure 'signature'
    if ($fixture.uploaded.Count) { throw 'Unsafe uploads were attempted.' }
    $fixture.signatureStatus = 'Valid'
    $fixture.uploadExit = 1
    Expect-Failure 'upload failed'
    $fixture.uploadExit = 0
    & $releaseScript -Step Publish -Version '1.2.3'
    if ($fixture.uploaded.Count -ne 4) { throw 'Expected exactly four Windows assets.' }
    foreach ($rid in 'win-x64', 'win-arm64') {
        $name = "Flapline-1.2.3-$rid.scr"
        $file = Join-Path $scratch "dist/windows/$name"
        if ($file -notin $fixture.uploaded -or "$file.sha256" -notin $fixture.uploaded) { throw 'Asset missing.' }
        $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
        if ((Get-Content -LiteralPath "$file.sha256") -ne "$hash  $name") { throw 'Invalid portable checksum.' }
    }
    Write-Host 'Windows release checks passed.'
} finally {
    $env:GITHUB_SHA = $previousSha
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
