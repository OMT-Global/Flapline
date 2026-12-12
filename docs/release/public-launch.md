# Flapline Public Launch

This is the public-facing launch checklist for Flapline.

## Name And Domain

- Product name: **Flapline**
- Canonical domain: **flapline.app**
- macOS bundle identifier: **app.flapline.screensaver**
- Public tagline: **A split-flap screensaver with somewhere to be.**
- Short description: **A quiet split-flap screensaver for macOS and Windows with custom messages, clocks, dates, Unicode, and themes.**

Use only `flapline.app` for the public site. Do not launch a parallel `www`
site.

## Domain Registration

Register only:

```text
flapline.app
```

Suggested DNS for GitHub Pages apex hosting:

```text
A     @    185.199.108.153
A     @    185.199.109.153
A     @    185.199.110.153
A     @    185.199.111.153
AAAA  @    2606:50c0:8000::153
AAAA  @    2606:50c0:8001::153
AAAA  @    2606:50c0:8002::153
AAAA  @    2606:50c0:8003::153
```

Keep the domain locked after registration. Enable auto-renew if the registrar
account has a safe payment method.

## Website

The Publish Website workflow deploys `website/` from the default branch.
Pull requests run offline checks only. A maintainer can use these steps to
recover a failed Configure Pages job. Both preflight commands are read-only.
Changing settings, DNS records and deployment state requires separate approval.

1. Confirm the registrar account controls `flapline.app` and verify ownership
   in the GitHub organization’s Pages settings using the requested TXT record.
   Keep that record in place. See [GitHub’s domain verification guide](https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/verifying-your-custom-domain-for-github-pages).
2. Set **Settings → Pages → Build and deployment → Source** to **GitHub Actions**.
   Set the custom domain to `flapline.app` before changing DNS. The file
   `website/CNAME` records the intended host. The repository setting controls
   Actions deployments. Preserve the `github-pages` environment and its deployment restrictions.
3. With Node 20+ and GitHub CLI authenticated for Pages read access, run
   `node scripts/ci/site-preflight.cjs` from the repository root. A missing site
   or insufficient Pages access blocks publication. Fix the setting or access
   and rerun the check.
4. Point the apex at the A records above. If publishing IPv6 records, use the
   matching AAAA set. Verify public answers with `dig +short A flapline.app`
   and `dig +short AAAA flapline.app`. Resolve conflicting records before continuing.
   See [GitHub’s custom domain guide](https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/managing-a-custom-domain-for-your-github-pages-site).
5. Once approved, run **Publish Website** on `main`. After DNS propagation and
   certificate issuance, turn on **Enforce HTTPS**. Run
   `node scripts/ci/site-preflight.cjs --live` to verify the Pages settings,
   DNS answers, TLS and the public Flapline page. Confirm both installation
   links and the keyboard preview at [flapline.app](https://flapline.app).
   Save the successful run URL and verification result before closing the issue.

Do not switch source-build links to downloads until the matching signed
artifacts are published and independently verified for that platform.

## Apple Signing Answer

Yes. Public downloads should be signed with a Developer ID certificate and
notarized before release.

Unsigned local builds are fine for development and personal testing, but a
public `.saver` download should avoid Gatekeeper friction. Apple documents that
Gatekeeper checks Developer ID certificates for software distributed outside the
Mac App Store, and Apple recommends notarization for additional trust on modern
macOS.

For this project, plan on:

1. Build a Release `.saver`.
2. Sign with Developer ID Application.
3. Package as a `.zip`, `.dmg`, or `.pkg`.
4. Submit to Apple notary service with `xcrun notarytool`.
5. Staple the ticket when the package format supports it.
6. Attach the notarized artifact to the GitHub Release.

## GitHub release signing and notarization

The `macOS Notarized Release` workflow runs on an exact `vX.Y.Z` tag or by
manual dispatch. It uses the protected `prod` GitHub environment and requires
these environment secrets:

- `APPLE_DEVELOPER_CERT_P12`: base64-encoded Developer ID Application P12.
- `APPLE_CERT_PASSWORD`: password for that P12.
- `APPLE_DEVELOPER_IDENTITY`: exact Developer ID Application certificate name.
- `APPLE_NOTARY_PRIVATE_KEY`: base64-encoded App Store Connect API-key P8.
- `APPLE_NOTARY_KEY_ID`: App Store Connect API key ID.
- `APPLE_NOTARY_KEY_ISSUER`: App Store Connect issuer ID.

These names match APW CLI's existing release contract. The workflow imports the certificate into a temporary keychain, signs the
bundle with hardened runtime and a secure timestamp, creates a DMG, notarizes
it with `notarytool`, staples the resulting ticket, and uploads the DMG plus a
SHA-256 checksum to the matching GitHub Release. No Apple credential belongs in
the repository or in unprotected repository-level secrets.

## Release Checklist

Before `v1.0.0`:

- [ ] Confirm `flapline.app` is registered and DNS is configured.
- [ ] Confirm GitHub Pages serves `https://flapline.app`.
- [ ] Confirm `make build` produces `Flapline.saver`.
- [ ] Confirm `make install` installs `~/Library/Screen Savers/Flapline.saver`.
- [ ] Confirm the settings sheet opens and saves options.
- [ ] Confirm idle CPU behavior after ScreenSaverEngine stops.
- [ ] Sign with Developer ID.
- [ ] Notarize the release artifact.
- [ ] Create a GitHub Release with the signed/notarized artifact.
- [ ] Update `website/index.html` download links if the release artifact path changes.

## Suggested First Release Copy

Title:

```text
Flapline 1.0.0
```

Release summary:

```text
Flapline is a macOS screensaver inspired by classic split-flap departure boards.
It supports custom messages, clock and date modes, Unicode text, themes,
configurable wave timing, and idle-friendly Core Animation rendering.
```

Install note:

```text
Download the signed release, open it, and install Flapline.saver into
~/Library/Screen Savers. Then choose Flapline from System Settings -> Screen Saver.
```
