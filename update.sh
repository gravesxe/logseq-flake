#!/usr/bin/env bash
# Regenerate sources.json from Logseq's GitHub releases.
#   stable     - GitHub's "latest" release (no pre-releases)
#   prerelease - newest release of any kind, excluding the rolling "nightly" tag
#   nightly    - the rolling "nightly" release (assets are replaced in place)
set -euo pipefail
cd "$(dirname "$0")"

repo=logseq/logseq
# Authenticated API calls avoid the rate limit that shared CI runner IPs hit.
auth=()
[[ -z "${GITHUB_TOKEN:-}" ]] || auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
api() { curl -fsSL "${auth[@]}" -H "Accept: application/vnd.github+json" "https://api.github.com/repos/$repo/$1"; }

# Print one channel's JSON: {version, tag, assets: {<nix system>: {file, hash}}}.
# $1 = release JSON, $2 = version string.
channel() {
  local release=$1 version=$2 tag sums assets='{}' arch system line count
  tag=$(jq -r .tag_name <<<"$release")
  sums=$(curl -fsSL "https://github.com/$repo/releases/download/$tag/SHA256SUMS.txt")
  for pair in x86_64:x86_64-linux arm64:aarch64-linux; do
    arch=${pair%%:*} system=${pair#*:}
    line=$(grep -E "  Logseq-linux-$arch-[^ ]*\.AppImage$" <<<"$sums" || true)
    count=$(grep -c . <<<"$line" || true)
    [[ $count -le 1 ]] || { echo "$tag: $count $arch AppImages in SHA256SUMS.txt" >&2; exit 1; }
    [[ $count -eq 1 ]] || continue
    assets=$(jq --arg s "$system" --arg f "${line##* }" \
      --arg h "$(nix hash convert --hash-algo sha256 --to sri "${line%% *}")" \
      '.[$s] = {file: $f, hash: $h}' <<<"$assets")
  done
  [[ $assets != '{}' ]] || { echo "$tag: no Linux AppImages" >&2; exit 1; }
  jq -n --arg v "$version" --arg t "$tag" --argjson a "$assets" '{version: $v, tag: $t, assets: $a}'
}

stable=$(api releases/latest)
prerelease=$(api 'releases?per_page=50' \
  | jq '[.[] | select((.draft | not) and .tag_name != "nightly")] | sort_by(.published_at) | last')
nightly=$(api releases/tags/nightly)

# Nightly has no version tag: take the base version from the x86_64 asset name and the build date.
nightly_base=$(jq -r '[.assets[].name | capture("^Logseq-linux-x86_64-(?<v>[0-9]+\\.[0-9]+\\.[0-9]+)")] | first | .v' <<<"$nightly")
[[ $nightly_base != null ]] || { echo "nightly: cannot find base version" >&2; exit 1; }
nightly_version="$nightly_base-unstable-$(jq -r '.published_at[:10]' <<<"$nightly")"

jq -n \
  --argjson stable "$(channel "$stable" "$(jq -r .tag_name <<<"$stable")")" \
  --argjson prerelease "$(channel "$prerelease" "$(jq -r .tag_name <<<"$prerelease")")" \
  --argjson nightly "$(channel "$nightly" "$nightly_version")" \
  '{stable: $stable, prerelease: $prerelease, nightly: $nightly}' > sources.json
jq -r 'to_entries[] | "\(.key)\t\(.value.version)\t\(.value.assets | keys | join(","))"' sources.json
