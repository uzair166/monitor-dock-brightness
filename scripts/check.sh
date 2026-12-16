#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
xcrun swift build -Xswiftc -warnings-as-errors
xcrun swift test -Xswiftc -warnings-as-errors 2>&1 | tail -n 25
echo "check: all deterministic checks passed"
