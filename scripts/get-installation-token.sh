#!/usr/bin/env bash
# Prints a GitHub App installation token (valid for one hour), for CI jobs that push tags,
# create releases or open PRs as the PooPals Jenkins GitHub App.
# Usage: get-installation-token.sh <app-id> <private-key.pem> <installation-id>
#   app-id           GitHub App ID or client ID (the JWT issuer)
#   private-key.pem  path to the App's private key; it is read, never printed
#   installation-id  the App's installation on the poopals org
# Needs bash, openssl, curl and jq. Exits non-zero, printing nothing on stdout, when GitHub
# returns no token. Run it with `set +x` so the token does not reach the build log.
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "usage: $0 <app-id> <private-key.pem> <installation-id>" >&2
  exit 2
fi
app_id="$1"
key_file="$2"
installation_id="$3"

b64url() { openssl base64 -A | tr -d '=' | tr '/+' '_-'; }

now="$(date +%s)"
iat=$((now - 60))  # 60 s in the past, against clock drift
exp=$((now + 540)) # GitHub accepts at most 10 minutes

header="$(printf '%s' '{"typ":"JWT","alg":"RS256"}' | b64url)"
payload="$(printf '{"iat":%d,"exp":%d,"iss":"%s"}' "$iat" "$exp" "$app_id" | b64url)"
signature="$(printf '%s' "$header.$payload" | openssl dgst -sha256 -sign "$key_file" | b64url)"
jwt="$header.$payload.$signature"

response="$(curl -sS -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer $jwt" \
  -H "X-GitHub-Api-Version: 2022-11-28" \
  "https://api.github.com/app/installations/$installation_id/access_tokens")"

token="$(jq -r '.token // empty' <<<"$response")"
if [ -z "$token" ]; then
  echo "get-installation-token: no token from GitHub: $(jq -r '.message // "unknown error"' <<<"$response" 2>/dev/null)" >&2
  exit 1
fi
printf '%s\n' "$token"
