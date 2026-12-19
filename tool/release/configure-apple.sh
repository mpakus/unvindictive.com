#!/usr/bin/env bash
set -euo pipefail
# Read the private key only from a local file and send it to gh on stdin.
key=${1:?Pass the path to AuthKey_KEYID.p8}
issuer=${2:?Pass your team key issuer UUID}
team=${3:?Pass the Apple development team ID}
[[ $(basename "$key") =~ ^AuthKey_([A-Z0-9]{10})\.p8$ ]] || {
  echo 'Keep the original AuthKey_KEYID.p8 file name.' >&2
  exit 1
}
id=${BASH_REMATCH[1]}
[[ "$issuer" =~ ^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$ && "$team" =~ ^[A-Z0-9]{10}$ ]] || {
  echo 'Check the issuer UUID and the ten-character Apple team ID.' >&2
  exit 1
}
openssl pkey -in "$key" -noout
target=(--repo mpakus/unvindictive.com --env testflight)
gh secret set ASC_PRIVATE_KEY "${target[@]}" < "$key"
gh variable set ASC_KEY_ID "${target[@]}" --body "$id"
gh variable set ASC_ISSUER_ID "${target[@]}" --body "$issuer"
gh variable set APPLE_TEAM_ID "${target[@]}" --body "$team"
echo 'Configured the testflight environment.'
