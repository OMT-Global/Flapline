$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
foreach ($runtime in 'win-x64', 'win-arm64') {
    ./Windows/build.ps1 -Runtime $runtime
    $output = "artifacts/$runtime"
    $saver = Get-Item "$output/Flapline.scr"
    if ($saver.Length -eq 0 -or
        (Get-FileHash $saver.FullName).Hash -ne (Get-FileHash "$output/Flapline.exe").Hash) {
        throw "Invalid $runtime screen saver"
    }

    # Check the PE machine code so a renamed x64 binary cannot pass as Arm64.
    $reader = [IO.BinaryReader]::new($saver.OpenRead())
    try {
        $reader.BaseStream.Position = 0x3c
        $reader.BaseStream.Position = $reader.ReadUInt32()
        $expected = if ($runtime -eq 'win-x64') { 0x8664 } else { 0xaa64 }
        if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne $expected) {
            throw "Unexpected PE architecture for $runtime"
        }
    } finally {
        $reader.Dispose()
    }
}

# The signing workflow has its own offline mocks when present on this branch.
if (Test-Path ./Windows/test-release.ps1) {
    ./Windows/test-release.ps1
}

if (Test-Path ./Windows/Flapline.Windows.Tests/BuildScript.Tests.ps1) {
    ./Windows/Flapline.Windows.Tests/BuildScript.Tests.ps1
}
