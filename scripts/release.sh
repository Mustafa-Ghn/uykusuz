#!/bin/bash
# Publish a version that is already committed and pushed: tag v<version> on
# HEAD and create its GitHub release from that version's CHANGELOG.md lines.
# It refuses, before anything is tagged, unless HEAD's Resources/Info.plist
# says that version, CHANGELOG.md has a section for it, HEAD is on origin/main
# and the tag does not exist yet. Run from the repository's root:
#
#   ./scripts/release.sh 0.29.0
set -euo pipefail

version="${1:-}"
fail() { echo "release: $*" >&2; exit 1; }
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "usage: $0 <MAJOR.MINOR.PATCH>"
cd "$(git rev-parse --show-toplevel)"
tag="v$version"

plist_version=$(git show HEAD:Resources/Info.plist | plutil -extract CFBundleShortVersionString raw -o - -)
[[ "$plist_version" == "$version" ]] || fail "HEAD's Info.plist says $plist_version, not $version"
notes=$(git show HEAD:CHANGELOG.md | awk -v v="$version" '$0 ~ "^## "v" " {f=1; next} /^## / {f=0} f' | sed '/./,$!d')
[[ -n "$notes" ]] || fail "CHANGELOG.md at HEAD has no section for $version"
git fetch --quiet origin main --tags
git merge-base --is-ancestor HEAD origin/main || fail "HEAD is not on origin/main; push it first"
! git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null || fail "$tag already exists locally"
[[ -z "$(git ls-remote --tags origin "refs/tags/$tag")" ]] || fail "$tag already exists on origin"

git tag "$tag" HEAD
git push --quiet origin "refs/tags/$tag"
gh release create "$tag" --verify-tag --title "Uykusuz $version" --notes "$notes"
