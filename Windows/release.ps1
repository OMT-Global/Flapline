# Run from the protected Windows Signed Release workflow on a fresh checkout.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Check', 'Publish')][string]$Step,
    [Parameter(Mandatory)][ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')][string]$Version
)

$ErrorActionPreference = 'Stop'
$tag = "v$Version"
$root = Split-Path -Parent $PSScriptRoot
$releaseDirectory = Join-Path $root 'dist/windows'
$runtimes = 'win-x64', 'win-arm64'

function Assert-ReleaseTarget {
    $commit = git rev-parse HEAD
    if ($LASTEXITCODE -ne 0 -or !$env:GITHUB_SHA -or $commit -ne $env:GITHUB_SHA) {
        throw 'The checkout must match the workflow commit.'
    }
    $refs = git ls-remote origin "refs/tags/$tag" "refs/tags/$tag^{}"
    if ($LASTEXITCODE -ne 0) { throw 'Could not check the release tag.' }

    # Prefer the peeled commit for an annotated tag.
    $targets = @{}
    foreach ($line in $refs) {
        $sha, $ref = $line -split "\s+", 2
        $targets[$ref] = $sha
    }
    $target = $targets["refs/tags/$tag^{}"] ?? $targets["refs/tags/$tag"]
    if ($target -ne $commit) { throw "Tag $tag does not match the checkout." }

    $metadata = gh release view $tag --json tagName,isDraft,assets
    if ($LASTEXITCODE -ne 0) { throw 'An existing GitHub release is required.' }
    $release = $metadata | ConvertFrom-Json
    if ($release.tagName -cne $tag -or $release.isDraft -ne $false) {
        throw "Expected a published release for $tag."
    }
    foreach ($runtime in $runtimes) {
        if ($release.assets.name -like "Flapline-$Version-$runtime.scr*") {
            throw "The $runtime release assets already exist. Refusing to replace them."
        }
    }
}

if ($Step -eq 'Check') {
    Assert-ReleaseTarget
    return
}

New-Item -ItemType Directory -Path $releaseDirectory -Force | Out-Null
$assets = foreach ($runtime in $runtimes) {
    $name = "Flapline-$Version-$runtime.scr"
    $file = Join-Path $releaseDirectory $name
    Copy-Item -LiteralPath (Join-Path $root "artifacts/$runtime/Flapline.scr") -Destination $file
    $signature = Get-AuthenticodeSignature -LiteralPath $file
    if ($signature.Status -ne 'Valid' -or !$signature.SignerCertificate -or !$signature.TimeStamperCertificate) {
        throw "Missing or invalid Authenticode signature or timestamp on $name."
    }
    $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
    Set-Content -LiteralPath "$file.sha256" -Encoding ascii -Value "$hash  $name"
    $file
    "$file.sha256"
}

# The tag or release may have changed during the build. Never overwrite assets.
Assert-ReleaseTarget
gh release upload $tag @assets
if ($LASTEXITCODE -ne 0) { throw 'Release upload failed. Inspect the release for partial uploads.' }
