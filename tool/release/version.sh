#!/usr/bin/env bash
set -euo pipefail

# The first local beta already used build 1. Keep both platforms in sync.
build=$((GITHUB_RUN_NUMBER + 1))
prerelease=false
case "$GITHUB_EVENT_NAME" in
  workflow_dispatch)
    version=$(sed -nE 's/^version: ([0-9.]+)\+.*/\1/p' pubspec.yaml)
    tag="v$version-preview"
    ;;
  push)
    [[ "$GITHUB_REF_TYPE" == tag ]] || exit 1
    tag=$GITHUB_REF_NAME
    ;;
  *) exit 1 ;;
esac

number='(0|[1-9][0-9]*)'
if [[ ! "$tag" =~ ^v$number\.$number\.$number(-[a-zA-Z0-9]+([.-][a-zA-Z0-9]+)*)?$ ]]; then
  echo 'Use vX.Y.Z or a prerelease such as vX.Y.Z-beta.1' >&2
  exit 1
fi
version=${tag#v}
if [[ $version == *-* ]]; then
  prerelease=true
fi
{
  echo "version=${version%%-*}"
  echo "build=$build"
  echo "prerelease=$prerelease"
} >> "$GITHUB_OUTPUT"
