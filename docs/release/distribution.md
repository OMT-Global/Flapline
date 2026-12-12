# Signed distribution

Both releases require review in the protected `prod` environment. Keep that
environment limited to the default branch and use manual dispatch there.
Do not move the branch between the macOS and Windows runs.

## macOS

Follow the [Apple prerequisites](public-launch.md#github-release-signing-and-notarization).
Dispatch **macOS Notarized Release** with the numeric version, for example
`1.2.3`. The staged saver receives that version and the GitHub workflow run
number as its build number before signing. Once notarization succeeds, the
workflow publishes the DMG and a SHA-256 file with the matching release tag.

Download the DMG and checksum into the same directory. Verify the checksum,
the stapled ticket and the mounted saver's metadata before installing.

```bash
shasum -a 256 -c Flapline-1.2.3-macOS.dmg.sha256
xcrun stapler validate Flapline-1.2.3-macOS.dmg
hdiutil attach -readonly Flapline-1.2.3-macOS.dmg
codesign --verify --deep --strict /Volumes/Flapline/Flapline.saver
plutil -p /Volumes/Flapline/Flapline.saver/Contents/Info.plist
```

## Windows prerequisites

Merge the .NET 10 Windows upgrade before releasing. Provision a Microsoft
Artifact Signing account with a public trust certificate profile. Follow the
[action's OIDC setup](https://github.com/Azure/artifact-signing-action/blob/c7ab2a863ab5f9a846ddb8265964877ef296ee82/docs/OIDC.md)
and scope the federated identity to this repository's `prod` environment.
Grant only the Artifact Signing Certificate Profile Signer role on that profile.
Keep the signing key with the provider.

Set these GitHub environment variables in `prod`.

| Variable | Value |
| --- | --- |
| `AZURE_CLIENT_ID` | Federated app registration client ID |
| `AZURE_TENANT_ID` | Microsoft Entra tenant ID |
| `AZURE_SUBSCRIPTION_ID` | Subscription that contains the signing account |
| `SIGNING_ENDPOINT` | Regional HTTPS endpoint of the account |
| `SIGNING_ACCOUNT` | Artifact Signing account name |
| `SIGNING_PROFILE` | Public trust certificate profile name |

## Windows release

Dispatch **Windows Signed Release** with the same version, without a leading
`v`. The release must already be published and its tag must resolve to the
checked-out workflow commit. The job builds both Windows architectures, signs
the two savers with SHA-256 and an RFC 3161 timestamp, verifies Authenticode
and uploads each saver with its own SHA-256 file. A failed upload may leave a
partial set. Inspect the release before retrying. Existing Windows assets are
never replaced automatically.

Download the two matching files for your architecture. For example, verify
an x64 download in PowerShell and confirm that the signer matches the
publisher identity on the approved profile.

```powershell
$file = '.\Flapline-1.2.3-win-x64.scr'
$expected = ((Get-Content -LiteralPath "$file.sha256" -Raw) -split '\s+')[0]
if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $expected) {
    throw 'Checksum mismatch'
}
$signature = Get-AuthenticodeSignature -LiteralPath $file
if ($signature.Status -ne 'Valid' -or !$signature.TimeStamperCertificate) {
    throw 'Invalid signature or missing timestamp'
}
$signature.SignerCertificate.Subject
```

Install a verified copy from an elevated, 64-bit PowerShell window at the
repository root with `./Windows/install.ps1 -ScreenSaverPath $file`. Confirm
configuration, preview and full-screen operation on Windows x64 and Arm64.
To uninstall, select another screen saver first. Run
`./Windows/uninstall.ps1 -WhatIf` and check the displayed system path.
Run `./Windows/uninstall.ps1` and confirm removal. Preferences remain in
`%LOCALAPPDATA%\Flapline`.

## Local release checks

```bash
bash scripts/ci/test-macos-notarized-release.sh
bash scripts/ci/check-action-pins.sh
pwsh -NoProfile -File Windows/test-release.ps1
```

The PowerShell 7 tests simulate signature checks, release metadata and
uploads. Production release verification still requires the real signed
artifacts on both operating systems.
