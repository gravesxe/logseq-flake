#!/usr/bin/env bash
# Point version.json at Logseq's latest (non-prerelease) GitHub release.
set -euo pipefail
cd "$(dirname "$0")"
# Authenticated API calls avoid the rate limit that shared CI runner IPs hit.
auth=()
[[ -z "${GITHUB_TOKEN:-}" ]] || auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
tag=$(curl -fsSL "${auth[@]}" https://api.github.com/repos/logseq/logseq/releases/latest | jq -r .tag_name)
hex=$(curl -fsSL "https://github.com/logseq/logseq/releases/download/$tag/SHA256SUMS.txt" \
  | awk -v f="Logseq-linux-x86_64-$tag.AppImage" '$2==f {print $1}')
[[ -n "$hex" ]] || { echo "no AppImage checksum for $tag" >&2; exit 1; }
hash=$(nix hash convert --hash-algo sha256 --to sri "$hex")
jq -n --arg v "$tag" --arg h "$hash" '{version:$v, hash:$h}' > version.json
echo "logseq $tag $hash"
