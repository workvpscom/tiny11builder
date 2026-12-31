#!/bin/bash
# Run the Windows tests and packaging on GitHub Actions for the pushed HEAD and wait for the result.
# Usage: windows-ci.sh <owner/repo>      (GH_USER selects the gh account; default: the active one)
set -Eeuo pipefail
REPO=${1:?usage: windows-ci.sh <owner/repo>}
if [ -n "${GH_USER:-}" ]; then GH_TOKEN=$(gh auth token -u "$GH_USER"); export GH_TOKEN; fi
BRANCH=$(git symbolic-ref --short HEAD)
HEAD=$(git rev-parse HEAD)
[ -z "$(git status --porcelain)" ] || { echo "commit your changes first; GitHub tests the pushed commit" >&2; exit 1; }
PUSHED=$(gh api "repos/$REPO/branches/$BRANCH" --jq .commit.sha) || { echo "push '$BRANCH' to $REPO first" >&2; exit 1; }
[ "$PUSHED" = "$HEAD" ] || { echo "'$BRANCH' on $REPO is at $PUSHED, not at $HEAD; push first" >&2; exit 1; }

URL=$(gh workflow run build.yml -R "$REPO" --ref "$BRANCH" | grep -oE 'https://[^ ]+/actions/runs/[0-9]+') ||
  { echo "GitHub did not return a run URL; update gh" >&2; exit 1; }
echo "$URL"
gh run watch "${URL##*/}" -R "$REPO" --exit-status --compact --interval 15 >/dev/null || { echo "Windows CI failed: $URL" >&2; exit 1; }
echo "Windows CI passed: $URL"
