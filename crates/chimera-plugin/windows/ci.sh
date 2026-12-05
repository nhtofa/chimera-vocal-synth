#!/usr/bin/env bash
# What CI runs on Windows, in Git Bash: the core's tests, a build, the validators, then the plugin
# in REAPER. A failure anywhere fails the run.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
cd "$here/../.."
tools=$(mktemp -d)

echo "::group::tests"
cargo test -p chimera-plugin --release
echo "::endgroup::"

echo "::group::build"
"$here/windows/build.sh" --install --package
echo "::endgroup::"

echo "::group::clap-validator"
mkdir -p "$tools/clap-validator"
curl -fsSL --proto "=https" --proto-redir "=https" -o "$tools/clap-validator/clap-validator-0.4.1-127-g152b982-windows.zip" \
  "https://github.com/free-audio/clap-validator/releases/download/0.4.1/clap-validator-0.4.1-127-g152b982-windows.zip"
echo "d935c3af0a45c3911ea2e900f4aa5d6709dac82bb485f0c4ce28648ab2cd0c10  $tools/clap-validator/clap-validator-0.4.1-127-g152b982-windows.zip" | sha256sum -c -
(cd "$tools/clap-validator" && unzip -q ./*.zip && for t in ./*.tar.gz; do [ -e "$t" ] && tar xzf "$t"; done; true)
validator=$(find "$tools/clap-validator" -iname 'clap-validator.exe' | head -1)
# the same exclusions as macos/validate.sh, for the same reasons
"$validator" validate --only-failed \
  -x 'state-reproducibility-.*' -x state-invalid-random -x process-varying-sample-rates \
  "$(cygpath -w "$PWD/target/bundled/CHIMERA.clap")"
echo "::endgroup::"

echo "::group::pluginval (VST3)"
mkdir -p "$tools/pluginval"
curl -fsSL --proto "=https" --proto-redir "=https" -o "$tools/pluginval/pluginval_Windows.zip" \
  "https://github.com/Tracktion/pluginval/releases/download/v1.0.4/pluginval_Windows.zip"
echo "c08e61ce3b96db41636f8ec7e76f4c7e2c13ebdac7fa1b5a1f52b4f32ec715ab  $tools/pluginval/pluginval_Windows.zip" | sha256sum -c -
(cd "$tools/pluginval" && unzip -q pluginval_Windows.zip)
"$(find "$tools/pluginval" -iname 'pluginval.exe' | head -1)" --strictness-level 5 --skip-gui-tests \
  --validate "$(cygpath -w "$PWD/target/bundled/CHIMERA.vst3")"
echo "::endgroup::"

echo "::group::REAPER"
"$here/host-test/run.sh"
echo "::endgroup::"
