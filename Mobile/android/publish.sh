#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "::error::$*" >&2
  exit 1
}

repo=AIM-os/parfit-downloads
[[ "${GH_REPO:-}" == "$repo" ]] || fail "Expected $repo"
artifact=$1
manifest="$artifact/version.json"
name=$(jq -er '.version_name | strings | select(test("^(0|[1-9][0-9]{0,5})\\.(0|[1-9][0-9]?)\\.(0|[1-9][0-9]?)$"))' "$manifest")
code=$(jq -er '.version_code | numbers | select(floor == . and . > 102 and . <= 2100000000)' "$manifest")
tag="android-v$name"
apk_name="parfit-$name.apk"
apk="$artifact/$apk_name"
url="https://github.com/$repo/releases/download/$tag/$apk_name"
sha=$(jq -er --arg url "$url" '
  select(.apk_url == $url)
  | select(.min_supported_version_code == null or
      (.min_supported_version_code | type == "number" and floor == . and . > 0)
      and .min_supported_version_code <= .version_code)
  | .sha256 | strings | select(test("^[0-9a-f]{64}$"))' "$manifest")
[[ $(sha256sum "$apk" | cut -d ' ' -f1) == "$sha" ]] || fail "APK does not match the manifest"

tools=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
certs=$("$tools/apksigner" verify --verbose --print-certs "$apk")
signer=$(printf '%s\n' "$certs" | sed -n 's/^.* certificate SHA-256 digest: //p' | sort -u)
[[ "$certs" == *"Number of signers: 1"$'\n'* ]] || fail "Expected one APK signer"
# Certificate of the previously distributed Android release, 0.1.2.
[[ "$signer" == 4d4c4d945d7709e375dd0e97e04b8c81f65d7c7cb5cee41c569229399fb41d27 ]] || fail "Wrong Android release signing certificate"
badging=$("$tools/aapt2" dump badging "$apk")
[[ "${badging%%$'\n'*}" == "package: name='ai.parfit.app' versionCode='$code' versionName='$name' "* ]] || fail "APK package or version differs from the manifest"

temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
feed=Mobile/android/version.json
feed_sha=$(gh api "repos/$repo/contents/Mobile/android?ref=main" --jq '.[] | select(.name == "version.json") | .sha')
if [[ -n "$feed_sha" ]]; then
  gh api "repos/$repo/git/blobs/$feed_sha" --jq .content | base64 --decode > "$temp/current.json"
  current=$(jq -er '.version_code | numbers | select(floor == . and . > 102)' "$temp/current.json")
  [[ "$code" -ge "$current" ]] || fail "Version code must increase from $current"
  if [[ "$code" == "$current" ]] && ! cmp -s "$manifest" "$temp/current.json"; then
    fail "Version code $code is already published with a different manifest"
  fi
fi

release_marker="<!-- parfit-version-code:$code -->"
marker_format='^<!-- parfit-version-code:([1-9][0-9]{0,9}) -->$'
# A Release may already be visible while the stable feed still points at the previous version.
published=$(gh api "repos/$repo/releases?per_page=100" --paginate --jq '
  .[] | select(.draft == false and (.tag_name | startswith("android-v")))
  | [.tag_name, ((.body // "") | split("\n")[0])] | @tsv')
while IFS=$'\t' read -r published_tag marker; do
  [[ -n "$published_tag" ]] || continue
  [[ "$marker" =~ $marker_format ]] ||
    fail "Missing version code on published release $published_tag"
  published_code=${BASH_REMATCH[1]}
  [[ "$published_code" -gt 102 && "$published_code" -le 2100000000 ]] ||
    fail "Invalid version code on published release $published_tag"
  if [[ "$published_tag" == "$tag" ]]; then
    [[ "$code" == "$published_code" ]] || fail "Release $tag already uses version code $published_code"
  else
    [[ "$code" -gt "$published_code" ]] || fail "Version code must increase from $published_code ($published_tag)"
  fi
done <<< "$published"

# Resume a partial draft, or verify an already published release before retrying the feed write.
if release=$(gh release view "$tag" --json isDraft,body --jq '[.isDraft, ((.body // "") | split("\n")[0])] | @tsv' 2>"$temp/view.err"); then
  IFS=$'\t' read -r draft marker <<< "$release"
  [[ "$draft" == true || "$draft" == false ]] || fail "Invalid release status for $tag"
  [[ "$marker" == "$release_marker" ]] || fail "Release $tag already uses a different version code"
elif [[ $(cat "$temp/view.err") == "release not found" ]]; then
  gh release create "$tag" --draft --latest=false --target main --title "Parfit Android $name" \
    --notes "$(printf '%s\n\n%s' "$release_marker" "$(jq -r '.release_notes // ""' "$manifest")")"
  draft=true
else
  cat "$temp/view.err" >&2
  exit 1
fi

if [[ "$draft" == true ]]; then
  gh release upload "$tag" "$apk" "$manifest" --clobber
  gh release edit "$tag" --draft=false --latest=false
fi

# Verify both public assets before a device can discover the new version.
public="https://github.com/$repo/releases/download/$tag"
for asset in "$apk_name" version.json; do
  curl --fail --silent --show-error --location --retry 2 --retry-all-errors --max-time 180 \
    --proto '=https' --proto-redir '=https' "$public/$asset" --output "$temp/$asset"
  cmp -s "$artifact/$asset" "$temp/$asset" || fail "Published asset differs: $asset"
done

if [[ -f "$temp/current.json" ]] && cmp -s "$manifest" "$temp/current.json"; then
  exit 0
fi
jq -n --arg message "Publish Android $name update feed" --arg content "$(base64 < "$manifest" | tr -d '\n')" \
  --arg sha "$feed_sha" '{message: $message, content: $content, branch: "main"} + (if $sha == "" then {} else {sha: $sha} end)' |
  gh api "repos/$repo/contents/$feed" --method PUT --input - --silent
