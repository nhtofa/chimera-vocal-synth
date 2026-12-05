#!/usr/bin/env bash
# Download a reviewed release asset and verify its exact bytes before extraction.
set -euo pipefail
tool=${1:?validator}
platform=${2:?platform}
destination=${3:?directory}
case "$tool/$platform" in
  clap/macos) asset=clap-validator-0.4.1-127-g152b982-macos-universal.zip; sha=bbec8cd7d18274e549d5d8c12ece3cec54be966129388dd2e742b9957f2ba9f1 ;;
  clap/linux) asset=clap-validator-0.4.1-127-g152b982-ubuntu-22.04.zip; sha=49edadcfb407ea0dd946ce418300e853fbd2660fa4b0d00e4f19ff8eef24ad90 ;;
  clap/windows) asset=clap-validator-0.4.1-127-g152b982-windows.zip; sha=d935c3af0a45c3911ea2e900f4aa5d6709dac82bb485f0c4ce28648ab2cd0c10 ;;
  pluginval/macos) asset=pluginval_macOS.zip; sha=3c4c533bda0c5059eea3ddaea752d757ee2025041f0f47e6bcb0e87f6082b29f ;;
  pluginval/linux) asset=pluginval_Linux.zip; sha=c01c49d8063965c4c2dea8324468336768f5c9139e0b1caebde14c2400b55352 ;;
  pluginval/windows) asset=pluginval_Windows.zip; sha=c08e61ce3b96db41636f8ec7e76f4c7e2c13ebdac7fa1b5a1f52b4f32ec715ab ;;
  *) echo "Unsupported validator or platform" >&2; exit 1 ;;
esac
if [ "$tool" = clap ]; then
  repo=free-audio/clap-validator; tag=0.4.1
else
  repo=Tracktion/pluginval; tag=v1.0.4
fi
mkdir -p "$destination"
temporary=$(mktemp "$destination/.validator.XXXXXX")
trap 'rm -f "$temporary"' EXIT
curl --proto '=https' --fail --silent --show-error --location \
  "https://github.com/$repo/releases/download/$tag/$asset" --output "$temporary"
if command -v sha256sum >/dev/null; then
  actual=$(sha256sum "$temporary")
else
  actual=$(shasum -a 256 "$temporary")
fi
[ "${actual%% *}" = "$sha" ] || { echo "Validator digest mismatch" >&2; exit 1; }
mv "$temporary" "$destination/$asset"
