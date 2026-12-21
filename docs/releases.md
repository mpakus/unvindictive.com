# Mobile releases

[Mobile release](https://github.com/mpakus/unvindictive.com/actions/workflows/release.yml) runs on pushed tags starting with `v`. A manual **Run workflow** builds both platforms and tests Android signing with a disposable key. It never publishes or loads the release environments.

## Cut a release

Tag a reviewed commit on `main` that contains the workflow. Push one tag at a time.

```sh
rtk git tag -a v0.2.0-beta.1 -m "Unvindictive 0.2.0 beta 1"
rtk git push origin v0.2.0-beta.1
```

Use `v0.2.0` for a stable release. Both examples set the app version to `0.2.0`. The build number on both platforms is the workflow run number plus one, since the first local beta used build 1. A suffix such as `-beta.1` marks the GitHub release as a prerelease. The workflow does not publish to Google Play or submit an app for App Store review.

After formatting, analysis and tests, Android and iOS run independently. Check **both** jobs. A public APK can exist even if the Apple upload fails. Unsigned intermediate files are GitHub Actions artifacts with one-day retention. Signing runs on fresh runners. Only give trusted maintainers permission to push tags or edit workflows. The two environment deployment rules allow tags matching `v*` only.

## Android

The `android-release` environment needs the following values.

| Name | Type | Content |
| --- | --- | --- |
| ANDROID_KEYSTORE_BASE64 | Secret | Single-line base64 PKCS#12 keystore with alias `unvindictive` |
| ANDROID_STORE_PASSWORD | Secret | Keystore and key password |
| ANDROID_CERT_SHA256 | Variable | Lowercase certificate SHA-256, no separators |

Keep a secure backup of the original key and password outside Git. The public APK and its .sha256 file appear under [Releases](https://github.com/mpakus/unvindictive.com/releases). Check the hash with `shasum -a 256 -c FILE.apk.sha256` from the download folder. A local APK signed with the debug key cannot be updated in place with the release key. Save any needed training images before removing a local beta. Removal deletes local records.

## TestFlight setup

If the Apple environment is empty, the workflow checks the iOS archive and reports a skipped upload in the job summary. Partial credentials fail the upload. Android publication runs independently in either case.

1. In [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list), select the same team used for the app. Register an explicit App ID for `com.unvindictive.target` if needed. Note the ten-character Team ID in your membership details.
2. In [App Store Connect](https://appstoreconnect.apple.com/apps), choose **Apps → + → New App**. Select iOS, Unvindictive, English (U.S.) and the matching bundle ID. Use a unique SKU such as `unvindictive-ios`. Resolve any pending Apple agreements as the account holder.
3. In **Users and Access → Integrations → App Store Connect API → Team Keys**, request API access if needed. Use a dedicated [team key](https://developer.apple.com/help/app-store-connect/get-started/app-store-connect-api/) with permissions for provisioning, [cloud signing](https://developer.apple.com/help/account/certificates/cloud-managed-certificates/) and build uploads. Team keys can affect all apps in the team. Copy the Issuer ID. Download the .p8 file once and store it securely outside the checkout.
4. Sign in to GitHub CLI with repository admin access. Run the helper locally, substituting the actual key path, issuer UUID and team ID. It reads the key from disk and configures only the [testflight environment](https://github.com/mpakus/unvindictive.com/settings/environments). It replaces existing values with these names.

```sh
rtk proxy bash tool/release/configure-apple.sh "$HOME/private_keys/AuthKey_KEYID.p8" ISSUER_UUID TEAM_ID
```

The helper stores the original PEM as the `ASC_PRIVATE_KEY` secret and sets `ASC_KEY_ID`, `ASC_ISSUER_ID` and `APPLE_TEAM_ID` as environment variables. Never paste the private key into a workflow, issue or chat. No personal Xcode login or development certificate is copied to CI.

5. Push a new version tag. Xcode signs the archive during export and [uploads the build](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/) to App Store Connect. After processing, open **TestFlight**, resolve any compliance questions and assign the build to testers. External testing may require Beta App Review. A successful upload alone does not grant tester access.

## GitHub Pages

The [Pages workflow](https://github.com/mpakus/unvindictive.com/actions/workflows/pages.yml) deploys the landing page and Flutter scoring demo on relevant changes to main, after tagged mobile runs and on manual request. It links the newest published APK that has a matching checksum, including prereleases. It never signs builds or accesses mobile credentials.

Build locally with `rtk proxy bash tool/build-pages.sh v0.1.0-beta.1`. Serve the build directory over HTTP and open `/unvindictive.com/`, or serve `build/unvindictive.com` at the root to mirror the custom domain. Keep demo assets relative so both paths work.

The build uses Python 3.9+ to render `docs/privacy.md` as `privacy.html`. Keep the policy in plain paragraphs and second-level headings for the offline app. The site and demo share `web/consent.js`. The demo in `lib/main_web.dart` keeps history in memory unless the visitor allows saving. Verify both choices, reload the demo and check that turning saving off leaves previously saved records intact.

## Recovery

If a job fails, inspect its Actions log. Retry only the failed jobs while their artifacts still exist. If Apple has already accepted the build, check its processing status first. Existing release assets are never overwritten automatically. For expired artifacts, a rejected binary or an already used build number, fix the issue and push a new version tag. Do not move a published tag. For a bad build, expire it in TestFlight and withdraw the affected APK from GitHub Releases. Ship the fix with a higher build number.
