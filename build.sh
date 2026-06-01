#!/bin/bash
set -euo pipefail

echo "build.sh is kept as a compatibility wrapper."
echo "Use Scripts/install-local.sh for local installs or Scripts/package-release.sh for release packaging."
exec "$(cd "$(dirname "$0")" && pwd)/Scripts/install-local.sh" "$@"
