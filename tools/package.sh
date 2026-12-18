#!/usr/bin/env bash
# Build the independent alpha from a clean checkout. No third-party Go modules.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  echo "Tracked files have uncommitted changes. Commit them first." >&2
  exit 1
fi
LUA="$(command -v lua5.1 || command -v lua)"
LUAC="$(command -v luac5.1 || command -v luac)"
"$LUA" -e 'assert(_VERSION=="Lua 5.1","Lua 5.1 required")'
out="$PWD/dist"
mkdir -p "$out"
find NativeEconomy -name '*.lua' -print0 | xargs -0 -r -n1 "$LUAC" -p
(
  cd tools/companion
  "$LUA" prices_test.lua
  go test ./...
  go vet ./...
)
"$LUA" tools/benchmark.lua | tee "$out/benchmark.txt"
git archive --format=zip -o "$out/NativeEconomy-0.1.0-alpha.1.zip" HEAD NativeEconomy/
(
  cd tools/companion
  export GOOS=windows GOARCH=amd64 CGO_ENABLED=0
  go build -trimpath -ldflags="-s -w" -o "$out/NativeEconomy-Companion.exe" .
  go build -trimpath -ldflags="-s -w -X main.mode=migrate" -o "$out/NativeEconomy-Migrate.exe" .
)
(
  cd "$out"
  sha256sum NativeEconomy-0.1.0-alpha.1.zip NativeEconomy-Companion.exe NativeEconomy-Migrate.exe > SHA256SUMS.txt
  git -C .. rev-parse HEAD > COMMIT.txt
)
ls -lh "$out"
echo "Validation and packaging complete: $out"
if [[ "${1:-}" == "--publish" ]]; then
  gh release create v0.1.0-alpha.1 \
    "$out/NativeEconomy-0.1.0-alpha.1.zip" "$out/NativeEconomy-Companion.exe" \
    "$out/NativeEconomy-Migrate.exe" "$out/SHA256SUMS.txt" "$out/COMMIT.txt" "$out/benchmark.txt" \
    --repo buelbuel/NativeEconomy --target "$(git rev-parse HEAD)" --prerelease \
    --title "NativeEconomy 0.1.0-alpha.1" --notes-file RELEASE.md
fi
