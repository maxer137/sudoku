#!/usr/bin/env bash
# Builds, signs and publishes the version of the Android app in
# app/build.gradle.kts as a GitHub release. Bump versionCode and versionName
# and push to main first.
#
#   android/release.sh             publish
#   android/release.sh --dry-run   only build and sign
#
# KEYSTORE overrides the location of the signing key.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

die() { echo "error: $*" >&2; exit 1; }

dry_run=false
case "${1-}" in
    "") ;;
    --dry-run) dry_run=true ;;
    *) die "unknown argument '$1' (only --dry-run is supported)" ;;
esac

keystore="${KEYSTORE:-$HOME/keystores/sudoku-release.jks}"
sdk="${ANDROID_HOME:-$HOME/Android/Sdk}"
gradle_file=app/build.gradle.kts

version_code() { sed -nE 's/^ *versionCode = ([0-9]+).*/\1/p'; }

# Prints the versionCode of a tag. Releases up to v1.0 are from before the app
# had a directory of its own.
released_version_code() {
    local file files
    files=$(gh api "repos/{owner}/{repo}/git/trees/$1?recursive=1" --jq '.tree[].path') || return
    for file in "android/$gradle_file" "$gradle_file"; do
        if grep -qxF "$file" <<< "$files"; then
            gh api -H "Accept: application/vnd.github.raw" \
                "repos/{owner}/{repo}/contents/$file?ref=$1" | version_code
            return
        fi
    done
}

[ -f "$keystore" ] || die "no keystore at $keystore"
build_tools=$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 | sort -V | tail -n 1)
apksigner="$build_tools/apksigner"
[ -x "$apksigner" ] || die "no apksigner in $sdk/build-tools"

code=$(version_code < "$gradle_file")
name=$(sed -nE 's/^ *versionName = "(.*)".*/\1/p' "$gradle_file")
[ -n "$code" ] && [ -n "$name" ] || die "could not read the version from $gradle_file"
tag="v$name"
commit=$(git rev-parse HEAD)

if ! $dry_run; then
    # The published APK must match the published source.
    [ -z "$(git status --porcelain)" ] || die "there are uncommitted changes"
    remote=$(git ls-remote origin refs/heads/main | cut -f1)
    [ "$commit" = "$remote" ] || die "the current commit is not origin/main, push first"

    releases=$(gh release list --limit 1000 --json tagName --jq '.[].tagName')
    ! grep -qxF "$tag" <<< "$releases" || die "$tag is already released, bump the version"

    # Android refuses to update to an APK without a higher versionCode.
    previous=$(gh release list --limit 1 --exclude-drafts --json tagName --jq '.[].tagName')
    if [ -n "$previous" ]; then
        previous_code=$(released_version_code "$previous")
        [ -n "$previous_code" ] || die "could not read the versionCode of $previous"
        [ "$code" -gt "$previous_code" ] ||
            die "versionCode $code must be higher than $previous_code, used by $previous"
    fi
fi

cargo test --locked
./gradlew clean testDebugUnitTest assembleRelease

out=app/build/outputs/apk/release
apk="$out/sudoku-$name.apk"
"$apksigner" sign --ks "$keystore" --out "$apk" "$out/app-release-unsigned.apk"
"$apksigner" verify --print-certs "$apk"
echo "Signed $apk (versionCode $code)"

if ! $dry_run; then
    gh release create "$tag" "$apk" --target "$commit" --title "Sudoku $name" --generate-notes
fi
