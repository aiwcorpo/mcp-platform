#!/bin/sh
# Fails when an image in compose.yaml, servers.example.yaml or connector.yaml has no @sha256 digest, or a chart image version has none.
# The one exception is a -SNAPSHOT tag of an aiwcorpo image, which is built on the delivering machine, never pushed, and so has no
# registry digest: its service must say "pull_policy: never # snapshot", so that it is never pulled by a mutable tag. scripts/pin-images.sh
# writes the digests at a release and removes those lines.
set -eu
cd "$(dirname "$0")/.."

status=0
for file in compose.yaml servers.example.yaml connector.yaml; do
  # "image: *alias" reuses an anchor and is checked at the anchor.
  grep -nE '^[[:space:]]*image:[[:space:]]' "$file" | grep -vE 'image:[[:space:]]+\*' | while IFS= read -r line; do
    case "$line" in
      *"/mcp-"*:*-SNAPSHOT*) continue ;;
      *@sha256:????????????????????????????????????????????????????????????????*) continue ;;
    esac
    echo "$file:$line: image without @sha256 digest" >&2
    exit 1
  done || status=1

  awk -v file="$file" '
    function flush() {
      if (image ~ /\/mcp-[^:]*:.*-SNAPSHOT/ && !never) {
        print file ": service " service " runs " image " without pull_policy: never # snapshot" > "/dev/stderr"
        bad = 1
      }
      image = ""; never = 0
    }
    /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { flush(); service = $1; next }
    /^[^ #]/ { flush(); service = "" }
    /^    image:/ { image = $0 }
    /^    pull_policy: never # snapshot$/ { never = 1 }
    END { flush(); exit bad }
  ' "$file" || status=1
done

# The chart pulls from a registry: every version, the nginx one too, carries its digest.
bad=$(grep -nE '^[[:space:]]+version:[[:space:]]' charts/mcp-platform/values.yaml | grep -vE '@sha256:[0-9a-f]{64}$' || true)
if [ -n "$bad" ]; then
  echo "charts/mcp-platform/values.yaml: image version without @sha256 digest:" >&2
  echo "$bad" >&2
  status=1
fi
exit $status
