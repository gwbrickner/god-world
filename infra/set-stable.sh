#!/usr/bin/env bash
# Make a commit of main the version that Graeson plays (decision 0065).
#
#   infra/set-stable.sh [<commit>]     # the newest of main by default
#
# Moves the branch `stable` forward to it. The staging world follows within 10 minutes, and CI
# builds the Windows client that his launcher downloads. Only a commit whose CI passed on main is
# taken, and `stable` never goes back: a version that turns out bad is mended on main.
set -euo pipefail

fail() { echo "set-stable: $*" >&2; exit 1; }

git fetch --quiet origin main
if git ls-remote --exit-code origin refs/heads/stable >/dev/null; then
  git fetch --quiet origin stable
  now="$(git rev-parse FETCH_HEAD)"
else
  now=""
fi
commit="$(git rev-parse --verify --quiet "${1:-origin/main}^{commit}")" || fail "there's no commit ${1:-origin/main}"
short="${commit:0:7}"
git merge-base --is-ancestor "$commit" origin/main || fail "$short isn't on main"
[ "$commit" != "$now" ] || { echo "set-stable: stable is at $short already"; exit 0; }
[ -z "$now" ] || git merge-base --is-ancestor "$now" "$commit" || fail "$short is older than stable (${now:0:7})"
passed="$(gh run list --workflow ci --branch main --commit "$commit" --json conclusion --jq 'any(.[]; .conclusion == "success")')"
[ "$passed" = true ] || fail "CI hasn't passed for $short on main"
git push --quiet origin "$commit:refs/heads/stable"
echo "set-stable: stable moved from ${now:0:7} to $short"
