#!/usr/bin/env bash
# Builds what a GitHub release publishes, in OUT_DIR (default dist/):
#   d-cubby-VERSION.tar.gz (+ .sha256)  dcubby, install.sh, the Compose files, ...
#   d-cubby.tar.gz (+ .sha256)          the same under a fixed name, for
#                                       .../releases/latest/download/d-cubby.tar.gz
#   get-dcubby.sh                       installs exactly VERSION (pre-releases included)
#   release-notes.md                    packaging/release-notes.md for VERSION; the
#                                       workflow adds GitHub's generated notes after it
#
#   packaging/make-release-assets.sh VERSION [OUT_DIR]
#
# Used by .github/workflows/release.yml and by test/installer/release_channels_test.sh.

set -Eeuo pipefail

version="${1:?usage: packaging/make-release-assets.sh VERSION [OUT_DIR]}"
version="${version#v}"
printf '%s' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$' || { echo "✗ $version isn't a release version." >&2; exit 1; }
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="${2:-$REPO/dist}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"

sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi; }

# bundle NAME: a folder NAME/ with the install files, packed as NAME.tar.gz
bundle() {
    rm -rf "${out:?}/$1"
    mkdir -p "$out/$1/docker"
    cp "$REPO/dcubby" "$REPO/install.sh" "$REPO/docker-compose.yml" "$REPO/.env.example" "$REPO/LICENSE.md" "$out/$1/"
    cp "$REPO/docker/Caddyfile" "$out/$1/docker/"
    echo "$version" > "$out/$1/VERSION"
    cp "$REPO/DOCUMENTATION/01-INSTALL/README.md" "$out/$1/README.md"
    (cd "$out" && tar czf "$1.tar.gz" "$1" && sha256 "$1.tar.gz" > "$1.tar.gz.sha256")
    rm -rf "${out:?}/$1"
}
bundle "d-cubby-${version}"
bundle "d-cubby"

# get-dcubby.sh that installs this release unless told otherwise.
sed "s/^RELEASE_VERSION=\"\"$/RELEASE_VERSION=\"${version}\"/" "$REPO/packaging/get-dcubby.sh" > "$out/get-dcubby.sh"
grep -q "^RELEASE_VERSION=\"${version}\"$" "$out/get-dcubby.sh" || { echo "✗ Couldn't set the version in get-dcubby.sh." >&2; exit 1; }
chmod +x "$out/get-dcubby.sh"

sed "s/__VERSION__/${version}/g" "$REPO/packaging/release-notes.md" > "$out/release-notes.md"

echo "Release assets for ${version} in ${out}:"
for f in "d-cubby-${version}.tar.gz" "d-cubby-${version}.tar.gz.sha256" d-cubby.tar.gz d-cubby.tar.gz.sha256 get-dcubby.sh release-notes.md; do
    [ -s "$out/$f" ] || { echo "✗ $f is missing." >&2; exit 1; }
    echo "  $f"
done
