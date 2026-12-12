#!/usr/bin/env bash
set -euo pipefail

[[ "${RELEASE_VERSION:-}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
  echo "Expected a numeric major.minor.patch release version." >&2
  exit 1
}
[[ "${RELEASE_BUILD:-}" =~ ^[1-9][0-9]*$ ]] || {
  echo "Expected a positive release build number." >&2
  exit 1
}
[[ "$1" != --check ]] || exit 0

# Update only the staged copy. Both values must survive plist serialization.
plist="$1"
plutil -replace CFBundleShortVersionString -string "$RELEASE_VERSION" "$plist"
plutil -replace CFBundleVersion -string "$RELEASE_BUILD" "$plist"
[[ "$(plutil -extract CFBundleShortVersionString raw "$plist")" == "$RELEASE_VERSION" ]]
[[ "$(plutil -extract CFBundleVersion raw "$plist")" == "$RELEASE_BUILD" ]]
