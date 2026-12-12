# Exercise the real build script without a compiler or previously built artifacts.
$ErrorActionPreference = 'Stop'
function dotnet {
    $script:LASTEXITCODE = if ($args[0] -eq $failAt) { 1 } else { 0 }
}

function Copy-Item {
    throw "Attempted to copy a stale build after $failAt failed."
}

foreach ($failAt in 'run', 'publish') {
    $expected = if ($failAt -eq 'run') { 'core tests' } else { 'publish' }
    try {
        & (Join-Path $PSScriptRoot '../build.ps1')
        throw "Build did not report failure of $failAt."
    }
    catch {
        if ($_.Exception.Message -ne "Flapline $expected failed (1).") {
            throw
        }
    }
}
Write-Host 'Build failure checks passed.'
