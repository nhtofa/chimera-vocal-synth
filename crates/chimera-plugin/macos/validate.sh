#!/usr/bin/env bash
# Validate the bundles from build.sh --install with each format's own validator. CI runs this; it
# downloads the pinned public validators and checks their digests before extraction.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
bundled="$root/target/bundled"
tools=$(mktemp -d)
cd "$tools"

echo "::group::clap-validator"
curl -fsSL --proto "=https" --proto-redir "=https" -o "./clap-validator-0.4.1-127-g152b982-macos-universal.zip" \
  "https://github.com/free-audio/clap-validator/releases/download/0.4.1/clap-validator-0.4.1-127-g152b982-macos-universal.zip"
echo "bbec8cd7d18274e549d5d8c12ece3cec54be966129388dd2e742b9957f2ba9f1  ./clap-validator-0.4.1-127-g152b982-macos-universal.zip" | shasum -a 256 -c -
unzip -q ./*.zip
for t in ./*.tar.gz; do [ -e "$t" ] && tar xzf "$t"; done
validator=$(find . -type f -name clap-validator -perm -u+x | head -1)
# excluded: failures nih-plug's own examples share (state reload with this validator version), and
# sample rates below 32 kHz, where the plugin is silent on purpose (the airway goes unstable)
"$validator" validate --only-failed \
  -x 'state-reproducibility-.*' -x state-invalid-random -x process-varying-sample-rates \
  "$bundled/CHIMERA.clap"
echo "::endgroup::"

echo "::group::auval"
# the registry takes a moment to notice a new component
for _ in 1 2 3 4 5 6 7 8 9 10; do
  auval -a | grep -q 'Voic Chma' && break
  sleep 3
done
auval -a | grep 'Voic Chma' || { echo "the AU registry doesn't list CHIMERA"; exit 1; }
auval -v aumu Voic Chma
echo "::endgroup::"

echo "::group::pluginval (VST3)"
curl -fsSL --proto "=https" --proto-redir "=https" -o "./pluginval_macOS.zip" \
  "https://github.com/Tracktion/pluginval/releases/download/v1.0.4/pluginval_macOS.zip"
echo "3c4c533bda0c5059eea3ddaea752d757ee2025041f0f47e6bcb0e87f6082b29f  ./pluginval_macOS.zip" | shasum -a 256 -c -
unzip -q pluginval_macOS.zip
# --skip-gui-tests: host-test/run.sh below opens the editor in a real host
./pluginval.app/Contents/MacOS/pluginval --strictness-level 5 --skip-gui-tests --validate "$bundled/CHIMERA.vst3"
echo "::endgroup::"

echo "::group::REAPER"
"$root/crates/chimera-plugin/host-test/run.sh"
echo "::endgroup::"
