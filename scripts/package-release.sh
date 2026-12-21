#!/usr/bin/env bash
# Builds the files attached to a GitHub release, into build/release:
#   TrailTrack-<tag>-source.zip   the code at the tag
#   TrailTrack-<tag>-docs.zip     the backend and app code documentation
#   TrailTrack-<tag>-<abi>.apk    the signed app, one for each CPU
#                                 architecture, connecting to the hosted backend
# Needs the upload key made by scripts/create-signing-key.sh.
# Usage: ./scripts/package-release.sh <tag> [API base URL]
# Example: ./scripts/package-release.sh v0.2

set -euo pipefail

tag="${1:?Usage: $0 <tag>, e.g. $0 v0.2}"
api="${2:-https://trailtrack-api-d99178422c41.herokuapp.com}"
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/build/release"
name="TrailTrack-$tag"

# The docs and APK are built from the working tree, so it must match the tag.
if ! git -C "$root" rev-parse -q --verify "refs/tags/$tag" > /dev/null; then
  echo "Tag $tag does not exist." >&2
  exit 1
fi
if [ "$(git -C "$root" rev-parse HEAD)" != "$(git -C "$root" rev-parse "$tag^{commit}")" ]; then
  echo "Check out $tag first: git checkout $tag" >&2
  exit 1
fi
if [ -n "$(git -C "$root" status --porcelain)" ]; then
  echo "The working tree has uncommitted changes." >&2
  exit 1
fi
# v0.2 is version 0.2.0 in the backend and the app.
version="${tag#v}"
[[ "$version" == *.*.* ]] || version="$version.0"
if ! grep -q "^version: $version+" "$root/mobile/pubspec.yaml" \
    || ! grep -q "^version = '$version'$" "$root/backend/build.gradle"; then
  echo "mobile/pubspec.yaml and backend/build.gradle must both say version $version." >&2
  exit 1
fi

# Checked before the last release's files are removed.
for tool in flutter dart doxygen dot zip; do
  if ! command -v "$tool" > /dev/null; then
    echo "$tool is not installed. See docs/development.md and docs/getting-started.md." >&2
    exit 1
  fi
done

rm -rf "$out"
mkdir -p "$out"

# First, as it stops straight away without the upload key.
echo "Signed APKs for $api"
"$root/scripts/build-release-apk.sh" "$api" > /dev/null
for abi in arm64-v8a armeabi-v7a x86_64; do
  cp "$root/mobile/build/app/outputs/flutter-apk/app-$abi-release.apk" "$out/$name-$abi.apk"
done

echo "Source zip"
git -C "$root" archive --format=zip --prefix="$name/" -o "$out/$name-source.zip" "$tag"

echo "Code documentation"
"$root/scripts/build-docs.sh" > /dev/null
staging="$out/$name-docs"
mkdir -p "$staging"
cp -R "$root/backend/build/docs/doxygen/html" "$staging/backend"
cp -R "$root/mobile/build/docs/api" "$staging/app"
(cd "$out" && zip -qr "$name-docs.zip" "$name-docs")
rm -rf "$staging"

echo
ls -lh "$out"
