#!/usr/bin/env bash
# Sign validated bundles on the isolated release runner, then notarize them.
# "sign" deletes its temporary keychain before exiting. "notarize" deletes its API key.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
tmp=${RUNNER_TEMP:-$(mktemp -d)}

case "${1:-}" in
sign)
  if [ -z "${MACOS_CERT_P12:-}" ]; then
    echo "Missing release signing certificate" >&2
    exit 1
  fi
  umask 077
  kc="$tmp/signing.keychain-db"
  trap 'rm -f "$tmp/cert.p12"; security delete-keychain "$kc" 2>/dev/null || true' EXIT
  pw=$(openssl rand -hex 16)
  security create-keychain -p "$pw" "$kc"
  security set-keychain-settings -lut 300 "$kc"
  security unlock-keychain -p "$pw" "$kc"
  printf '%s' "$MACOS_CERT_P12" | tr -d '[:space:]' | base64 -d > "$tmp/cert.p12"
  security import "$tmp/cert.p12" -k "$kc" -P "$MACOS_CERT_PASSWORD" -T /usr/bin/codesign
  rm -f "$tmp/cert.p12"
  # the intermediate, in case the .p12 holds only the leaf
  curl -fsSL https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer -o "$tmp/g2.cer"
  security import "$tmp/g2.cer" -k "$kc" || true
  # let codesign use the key without a prompt
  security set-key-partition-list -S apple-tool:,apple: -s -k "$pw" "$kc" > /dev/null
  # shellcheck disable=SC2046 # the existing list, one path per word
  security list-keychains -d user -s "$kc" $(security list-keychains -d user | tr -d '"')
  identity=$(security find-identity -v -p codesigning "$kc" |
    sed -n 's/.*"\(Developer ID Application: .*\)"$/\1/p' | head -1)
  if [ -z "$identity" ]; then
    echo "the .p12 holds no Developer ID Application identity with its private key"
    exit 1
  fi
  for ext in clap vst3 component; do
    codesign --force --options runtime --timestamp --sign "$identity" "target/bundled/CHIMERA.$ext"
  done
  echo "CHIMERA_RELEASE_SIGNED=true" >> "${GITHUB_ENV:-/dev/null}"
  echo "Developer ID signature applied"
  ;;

notarize)
  if [ "${CHIMERA_RELEASE_SIGNED:-}" != true ] || [ -z "${NOTARY_KEY_P8:-}" ]; then
    echo "not signed with a Developer ID, or no NOTARY_KEY_P8: not notarised"
    exit 0
  fi
  bundles=(target/bundled/CHIMERA.clap target/bundled/CHIMERA.vst3 target/bundled/CHIMERA.component)
  umask 077
  key="$tmp/notary.p8"
  trap 'rm -f "$key"' EXIT
  printf '%s\n' "$NOTARY_KEY_P8" > "$key"
  auth=(--key "$key" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")

  rm -rf "$tmp/notarize" && mkdir -p "$tmp/notarize/CHIMERA"
  cp -R "${bundles[@]}" "$tmp/notarize/CHIMERA/"
  ditto -c -k --keepParent "$tmp/notarize/CHIMERA" "$tmp/notarize/CHIMERA.zip"

  json="$tmp/notarize/result.json"
  xcrun notarytool submit "$tmp/notarize/CHIMERA.zip" "${auth[@]}" \
    --wait --timeout 30m --output-format json > "$json" || true
  cat "$json"; echo
  status=$(plutil -extract status raw -o - "$json" 2>/dev/null || echo "no result")
  if [ "$status" != Accepted ]; then
    # Apple's log names each file it rejected and why
    xcrun notarytool log "$(plutil -extract id raw -o - "$json")" "${auth[@]}" || true
    echo "notarisation: $status"
    exit 1
  fi

  for b in "${bundles[@]}"; do
    xcrun stapler staple "$b"
    xcrun stapler validate "$b"
  done
  codesign --verify --strict "${bundles[0]}"
  ;;

*)
  echo "usage: sign.sh sign | notarize" >&2
  exit 2
  ;;
esac
