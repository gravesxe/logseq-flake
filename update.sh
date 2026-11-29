#!/usr/bin/env bash
# Regenerate sources.json from the GitHub releases of Logseq (logseq/logseq) and Logseq OG (logseq/og).
#
# For each project this records:
#   releases - every release since its first tracked version, accumulated across runs so old
#              versions stay pinnable. The rolling "nightly" entry is replaced on each run.
#   channels - stable     = GitHub's "latest" release
#              prerelease = newest release of any kind, excluding the rolling "nightly"
#              nightly    = the rolling "nightly" release (upstream replaces its files in place)
#
# Hashes: every asset's hash is the sha256 digest GitHub records when the file is uploaded.
# "verified" means that digest also matches a checksum the Logseq team published themselves:
#   Linux - SHA256SUMS.txt (a mismatch stops the update)
#   macOS - latest-<arch>-mac.yml (sha512); the file is downloaded once to compare
# Assets with no upstream checksum (Logseq OG macOS, nightly macOS) are recorded "verified": false.
# Recorded releases are re-checked against GitHub's digests on every run, so a re-uploaded file
# stops the update instead of going unnoticed.
set -euo pipefail
cd "$(dirname "$0")"

SYSTEMS=(x86_64-linux aarch64-linux x86_64-darwin aarch64-darwin)

# Authenticated API calls avoid the rate limit that shared CI runner IPs hit.
auth=()
[[ -z "${GITHUB_TOKEN:-}" ]] || auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
repo=
api() { curl -fsSL "${auth[@]}" -H "Accept: application/vnd.github+json" "https://api.github.com/repos/$repo/$1"; }
download_url() { echo "https://github.com/$repo/releases/download/$1/$2"; }

die() { echo "$*" >&2; exit 1; }

# Asset file-name prefix for a project and system.
prefix() {
  case "$1:$2" in
    logseq:x86_64-linux) echo Logseq-linux-x86_64 ;;
    logseq:aarch64-linux) echo Logseq-linux-arm64 ;;
    logseq:x86_64-darwin) echo Logseq-darwin-x64 ;;
    logseq:aarch64-darwin) echo Logseq-darwin-arm64 ;;
    og:x86_64-linux) echo Logseq-OG-linux-x64 ;;
    og:aarch64-linux) echo Logseq-OG-linux-arm64 ;;
    og:x86_64-darwin) echo Logseq-OG-darwin-x64 ;;
    og:aarch64-darwin) echo Logseq-OG-darwin-arm64 ;;
    *) die "unknown project/system $1:$2" ;;
  esac
}

# Print the single line of $1 matching regex $2 (nothing if none). More than one match is an error.
pick() {
  local matches
  matches=$(grep -E "$2" <<<"$1" || true)
  [[ $(grep -c . <<<"$matches" || true) -le 1 ]] || die "several assets match $2: $matches"
  echo "$matches"
}

# Print {tag, published, assets: {<system>: {file, kind, hash[, verified]}}} for one release,
# or nothing when it has no desktop assets (for example an Android-only release).
# $1 = project, $2 = release JSON.
# GitHub's sha256 digest of an asset, as hex. $1 = release JSON, $2 = file name.
digest_hex() {
  local digest
  digest=$(jq -r --arg n "$2" '.assets[] | select(.name == $n) | .digest // empty' <<<"$1")
  [[ $digest == sha256:* ]] || die "$2: GitHub reports no sha256 digest (got '$digest')"
  echo "${digest#sha256:}"
}

release_record() {
  local project=$1 release=$2 tag names sums assets='{}' system pfx file kind hash verified hex sums_hex sha512 yml tmp
  tag=$(jq -r .tag_name <<<"$release")
  names=$(jq -r '.assets[].name' <<<"$release")
  sums=$(curl -fsSL "$(download_url "$tag" SHA256SUMS.txt)")
  for system in "${SYSTEMS[@]}"; do
    pfx=$(prefix "$project" "$system")
    if [[ $system == *-linux ]]; then
      kind=appimage
      file=$(pick "$names" "^$pfx-.*\\.AppImage$")
      if [[ -z $file ]]; then
        kind=linux-zip
        file=$(pick "$names" "^$pfx-.*\\.zip$")
      fi
      [[ -n $file ]] || continue
      hex=$(digest_hex "$release" "$file")
      sums_hex=$(awk -v f="$file" '$2==f {print $1}' <<<"$sums")
      [[ -n $sums_hex ]] || die "$tag: $file is not listed in SHA256SUMS.txt"
      [[ $sums_hex == "$hex" ]] || die "$tag: $file digest $hex does not match SHA256SUMS.txt ($sums_hex)"
      verified=true
    else
      kind=darwin-zip
      file=$(pick "$names" "^$pfx-.*\\.zip$")
      [[ -n $file ]] || continue
      hex=$(digest_hex "$release" "$file")
      # Upstream's latest-<arch>-mac.yml names files exactly as uploaded. Nightly files carry a
      # "-alpha+nightly..." suffix that the yml omits, so those have no upstream checksum.
      yml="latest-${pfx##*-}-mac.yml"
      sha512=
      if grep -qx "$yml" <<<"$names"; then
        sha512=$(curl -fsSL "$(download_url "$tag" "$yml")" \
          | awk -v f="$file" '$1=="-" && $2=="url:" {cur=$3} $1=="sha512:" && cur==f {print $2; exit}')
      fi
      if [[ -n $sha512 ]]; then
        echo "$tag: downloading $file to check it against $yml" >&2
        tmp=$(mktemp)
        curl -fsSL -o "$tmp" "$(download_url "$tag" "$file")"
        [[ $(sha256sum "$tmp" | cut -d' ' -f1) == "$hex" ]] || die "$tag: $file does not match GitHub's digest"
        [[ $(nix hash file --type sha512 --base64 "$tmp") == "$sha512" ]] || die "$tag: $file does not match $yml"
        rm -f "$tmp"
        verified=true
      else
        verified=false
      fi
    fi
    hash=$(nix hash convert --hash-algo sha256 --to sri "$hex")
    assets=$(jq --arg s "$system" --arg f "$file" --arg k "$kind" --arg h "$hash" --argjson v "$verified" \
      '.[$s] = {file: $f, kind: $k, hash: $h} + (if $v then {} else {verified: false} end)' <<<"$assets")
  done
  [[ $assets != '{}' ]] || return 0
  jq -n --arg t "$tag" --arg p "$(jq -r .published_at <<<"$release")" --argjson a "$assets" \
    '{tag: $t, published: $p, assets: $a}'
}

# Update sources.json for one project. $1 = project, $2 = GitHub repo, $3 = first version to track (or "").
track() {
  local project=$1 min=$3 old releases listing tags tag rel record latest prerelease nightly published base nver
  repo=$2
  old=$(jq -c --arg p "$project" '.[$p].releases // {}' sources.json)
  releases=$old
  listing=$(api 'releases?per_page=100')

  # Re-check recorded releases: a file whose digest changed since it was recorded stops the update.
  # Releases that upstream has since deleted keep their record, so existing pins still evaluate.
  local recorded file hash current
  while IFS=$'\t' read -r tag file hash; do
    [[ -n $tag ]] || continue
    rel=$(jq --arg t "$tag" '.[] | select(.tag_name == $t)' <<<"$listing")
    [[ -n $rel ]] || { echo "$project $tag: no longer on GitHub, keeping its record" >&2; continue; }
    current=$(nix hash convert --hash-algo sha256 --to sri "$(digest_hex "$rel" "$file")")
    [[ $current == "$hash" ]] || die "$project $tag: $file changed upstream (recorded $hash, now $current)"
  done < <(jq -r 'to_entries[] | select(.value.tag != "nightly") | .key as $t | .value.assets[] | [$t, .file, .hash] | @tsv' <<<"$old")

  tags=$(jq -r '.[] | select((.draft | not) and .tag_name != "nightly") | .tag_name' <<<"$listing")
  while read -r tag; do
    [[ $tag =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]] || continue
    if [[ -n $min && $(printf '%s\n%s\n' "$min" "$tag" | sort -V | head -n1) != "$min" ]]; then continue; fi
    if jq -e --arg t "$tag" 'has($t)' <<<"$releases" >/dev/null; then continue; fi
    rel=$(jq --arg t "$tag" '.[] | select(.tag_name == $t)' <<<"$listing")
    record=$(release_record "$project" "$rel")
    [[ -n $record ]] || { echo "$project $tag: no desktop assets, skipped" >&2; continue; }
    releases=$(jq -c --arg t "$tag" --argjson r "$record" '.[$t] = $r' <<<"$releases")
  done <<<"$tags"

  # Nightly: re-recorded on every run from GitHub's current digests, so files replaced in place
  # are picked up. This downloads nothing, since nightly files never match the mac yml.
  nightly=$(api releases/tags/nightly)
  published=$(jq -r .published_at <<<"$nightly")
  base=$(jq -r --arg p "$(prefix "$project" x86_64-linux)" \
    '[.assets[].name | capture("^" + $p + "-(?<v>[0-9]+\\.[0-9]+\\.[0-9]+)")] | first | .v' <<<"$nightly")
  [[ $base != null ]] || die "$project nightly: cannot find the base version in the x86_64 Linux asset name"
  nver="$base-unstable-${published:0:10}"
  record=$(release_record "$project" "$nightly")
  [[ -n $record ]] || die "$project nightly: no desktop assets"
  releases=$(jq -c 'with_entries(select(.value.tag != "nightly"))' <<<"$releases")
  releases=$(jq -c --arg k "$nver" --argjson r "$record" '.[$k] = $r' <<<"$releases")

  latest=$(api releases/latest | jq -r .tag_name)
  prerelease=$(jq -r '[.[] | select((.draft | not) and .tag_name != "nightly")] | sort_by(.published_at) | last | .tag_name' <<<"$listing")
  for tag in "$latest" "$prerelease"; do
    jq -e --arg t "$tag" 'has($t)' <<<"$releases" >/dev/null || die "$project: channel release $tag has no recorded assets"
  done

  jq --arg p "$project" --argjson r "$releases" --arg s "$latest" --arg pr "$prerelease" --arg n "$nver" \
    '.[$p] = {channels: {stable: $s, prerelease: $pr, nightly: $n}, releases: ($r | to_entries | sort_by(.key) | from_entries)}' \
    sources.json > sources.json.tmp
  mv sources.json.tmp sources.json
}

[[ -f sources.json ]] || echo '{}' > sources.json
track logseq logseq/logseq 2.0.1
track og logseq/og ""
jq -r 'to_entries[] | .key as $p | .value | "\($p)\tchannels \(.channels | tostring)\treleases \(.releases | keys | join(","))"' sources.json
