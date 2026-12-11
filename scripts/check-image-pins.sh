#!/bin/sh
# Fails when an image in compose.yaml or servers.example.yaml has no @sha256 digest.
# The one exception is a -SNAPSHOT tag of an aiwcorpo image: it is built on the machine that delivers it, never pushed, so no registry
# digest exists. A release replaces it with scripts/pin-images.sh, which writes the digest.
set -eu
cd "$(dirname "$0")/.."

status=0
for file in compose.yaml servers.example.yaml; do
  # "image: *alias" reuses an anchor and is checked at the anchor.
  grep -nE '^[[:space:]]*image:[[:space:]]' "$file" | grep -vE 'image:[[:space:]]+\*' | while IFS= read -r line; do
    case "$line" in
      *"/mcp-"*:*-SNAPSHOT*) continue ;;
      *@sha256:????????????????????????????????????????????????????????????????*) continue ;;
    esac
    echo "$file:$line: image without @sha256 digest" >&2
    exit 1
  done || status=1
done
exit $status
