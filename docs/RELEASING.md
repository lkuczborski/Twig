# Releasing Twig

The app identifier is `com.luku.Twig`. `Support/Info.plist` is the shared source of bundle identity, version, build number, minimum macOS version, and icon metadata for development and distribution.

## Prerequisites

- Xcode 27.2 selected through `xcode-select` or `DEVELOPER_DIR`, and an unlocked Keychain.
- A valid **Developer ID Application** signing identity.
- An authenticated `notarytool` Keychain profile for the same Apple developer team.
- The Sparkle signing key in Keychain (see [Update signing key](#update-signing-key)).
- A clean, committed checkout and the checked-in logo exports.

Credentials stay in Keychain. Do not put passwords, certificates, private keys, or profile contents in the repository. `TWIG_SIGNING_IDENTITY` and `TWIG_NOTARY_PROFILE` hold names only; the script does not read a password from source or print one.

## Update signing key

Every update must be signed with one EdDSA key. The public half is `SUPublicEDKey` in `Support/Info.plist`; the private half exists only in the login Keychain of the release Mac, as **Private key for signing Sparkle updates**, account `com.luku.Twig`. Keep a backup outside that Mac, such as in a password manager, and never in the repository or on GitHub. After a build has fetched Sparkle, export the key, store the file's contents safely, and delete the file:

```sh
.build/artifacts/sparkle/Sparkle/bin/generate_keys --account com.luku.Twig -x ~/Desktop/twig-sparkle-key
```

On another Mac, import it with the same command and `-f` instead of `-x`. If the key is lost, installed copies refuse updates signed with a new one until Sparkle's key rotation rules allow it, and those require a notarized disk image signed with the same Developer ID certificate. Treat that as a last resort. Never change the key and the certificate in the same release.

## Build and verify

Update `CFBundleShortVersionString` and `CFBundleVersion` in `Support/Info.plist`, add the release notes, point the README download at the new version, and merge these changes into `main` through a pull request. Build from that merged commit on `main`, so the tag stays in `main`'s history. The `v0.4` Git tag corresponds to bundle version `0.4.0`, build `6`; the `v0.3` tag to `0.3.0`, build `4`; the `v0.2` tag to `0.2.0`, build `3`. The original v0.2 download was build `2`; the owner explicitly requested republishing v0.2 with the approved refinements. The earlier v0.1 release used Xcode 27.1; v0.2 is built with Xcode 27.2.

```sh
./script/release.sh v0.4 \
  --signing-identity "Developer ID Application: Your Name (TEAMID)" \
  --notary-profile "your-keychain-profile"
```

The script checks for Xcode 27.2, runs the release tests, builds a universal `arm64`/`x86_64` executable, stages `Twig.app` with its icon and MIT license, enables hardened runtime, and signs with a secure timestamp. It submits a ZIP to Apple's notary service, saves the result and log under ignored `dist/release/<tag>/`, staples the accepted ticket, and checks Gatekeeper acceptance. It then recreates the ZIP so the download includes the stapled ticket, writes a SHA-256 checksum, extracts it into a temporary directory, and checks its signature, staple, and Gatekeeper acceptance again.

Output:

- `dist/release/Twig-<tag>-macos-universal.zip`
- `dist/release/Twig-<tag>-macos-universal.zip.sha256`
- `dist/release/appcast.xml`, the signed update feed, with the release notes up to **Download and upgrade**

The script refuses to overwrite an existing release output. Keep submission metadata if a network interruption requires investigating or waiting for an existing submission; do not keep resubmitting an in-progress build. Inspect Apple's saved notarization log for warnings before publishing. Never upload the unstapled intermediate ZIP.

## Publish

The README on `main` links to the new download as soon as the pull request merges, so build and publish right after merging. After verification, create the annotated version tag at the exact source commit on `main`, push the tag, and create a draft GitHub release with the three verified assets and the corresponding release notes. Check the uploaded checksum, then publish the draft.

Installed copies read `releases/latest/download/appcast.xml`, so publishing the release is what offers the update to everyone. Every release marked **Latest** must include `appcast.xml`, or update checks fail until it does. Do not edit the file or replace the ZIP afterwards, because both are signed. Sparkle compares `CFBundleVersion`, so it must increase with every published build.

Normally issue a new version for changes instead of replacing a published binary. The owner explicitly requested a v0.2 replacement for build 3: increment the bundle build number, preserve the previous artifact and tag target locally, verify the new archive before replacing the published assets, move the annotated tag to the exact new source commit with a checked lease, and state the replacement in the release notes. The owner asked for the same with v0.4, whose build 6 adds built-in updates to the unannounced build 5. Keep intro media out of the release assets.

The script packages and verifies only. Repository publication is a separate explicit step so an unsuccessful notarization cannot publish an unverified artifact. Signing identities, notarization output, and temporary test data stay outside Git.
