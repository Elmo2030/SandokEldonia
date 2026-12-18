#!/bin/bash
# Publishes the version in VERSION as GitHub release v<VERSION> with IPTVMac.dmg attached.
# Usage: scripts/release.sh path/to/release-notes.md
# The release notes get two final lines that installed apps require:
#   SHA-256 of IPTVMac.dmg: `<hash>`        (detects a corrupted download)
#   Signature: `<base64>`                   (ssh-keygen -Y sign over "sandokeldonia-release\n<tag>\n<hash>\n", made with a key that is NOT on GitHub)
# so a stolen GitHub token alone cannot publish an installable update. The same values are attached as release.txt (tag=, sha256=, signature=).
# The private key: ~/.ssh/sandokeldonia_release (override with SANDOK_RELEASE_KEY). See SECURITY.md.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/bin:$PATH"
NOTES_FILE="${1:?usage: scripts/release.sh release-notes.md}"
VERSION="$(cat VERSION)"; TAG="v$VERSION"
KEY="${SANDOK_RELEASE_KEY:-$HOME/.ssh/sandokeldonia_release}"
[ -f "$KEY" ] || { echo "Signing key not found: $KEY (see SECURITY.md)"; exit 1; }
# What is released must be exactly a commit: an untracked file (a forgotten debug driver) would be compiled into the DMG.
[ -z "$(git status --porcelain --untracked-files=all)" ] || { echo "The working tree is not clean (untracked files count): commit or remove them first."; git status --short; exit 1; }
# The public key pinned in the app must be the one that matches the private key we sign with.
[ -f scripts/sandok-release-key.pub ] || { echo "Missing owner public signing key"; exit 1; }
PUB="$(awk '$1 == "ssh-ed25519" {print $2}' scripts/sandok-release-key.pub)"
[ "$PUB" != "AAAAC3NzaC1lZDI1NTE5AAAAIPYoXjKoZvOnw2h3ks4sAtdmjORMoYFi/2WOuO8q13sh" ] || { echo "Upstream signing key is forbidden"; exit 1; }
[ -n "$PUB" ] && [ "$(ssh-keygen -y -f "$KEY" | cut -d' ' -f2)" = "$PUB" ] || { echo "Signing key mismatch"; exit 1; }
COMMIT="$(git rev-parse HEAD)"
REMOTE="$(git ls-remote https://github.com/Elmo2030/SandokEldonia.git refs/heads/main | awk '{print $1}')"
[ "$COMMIT" = "$REMOTE" ] || { echo "Release must be the published main commit"; exit 1; }
[ -n "${IPTVMAC_SIGN_IDENTITY:-}" ] || echo "NOTE: IPTVMAC_SIGN_IDENTITY is not set: this release will be ad-hoc signed and not notarized."
scripts/make-dmg.sh
SHA="$(shasum -a 256 build/IPTVMac.dmg | cut -c1-64)"
MSG="$(mktemp)"; trap 'rm -f "$MSG" "$MSG.sig" "$MSG.allowed"' EXIT
printf 'sandokeldonia-release\n%s\n%s\n' "$TAG" "$SHA" > "$MSG"
ssh-keygen -Y sign -q -f "$KEY" -n sandokeldonia-release "$MSG"
echo "sandokeldonia-release $(cut -d' ' -f1,2 scripts/sandok-release-key.pub)" > "$MSG.allowed"
ssh-keygen -Y verify -f "$MSG.allowed" -I sandokeldonia-release -n sandokeldonia-release -s "$MSG.sig" < "$MSG" > /dev/null   # never publish what we cannot verify
SIG="$(grep -v -- '-----' "$MSG.sig" | tr -d '\n')"
# release.txt lets the app read the signed checksum from github.com, which has no API rate limit (the API allows 60 requests an hour per IP).
MANIFEST_DIR="$(mktemp -d)"; trap 'rm -f "$MSG" "$MSG.sig" "$MSG.allowed"; rm -rf "$MANIFEST_DIR"' EXIT
printf 'tag=%s\nsha256=%s\nsignature=%s\n' "$TAG" "$SHA" "$SIG" > "$MANIFEST_DIR/release.txt"
gh release create "$TAG" --repo Elmo2030/SandokEldonia build/IPTVMac.dmg "$MANIFEST_DIR/release.txt" --target "$COMMIT" --title "SandokEldonia $VERSION" \
  --notes "$(cat "$NOTES_FILE")

SHA-256 of IPTVMac.dmg: \`$SHA\`
Signature: \`$SIG\`"
echo "Released $TAG from commit ${COMMIT:0:8} ($SHA)"
