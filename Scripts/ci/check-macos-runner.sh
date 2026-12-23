#!/bin/sh
#
# check-macos-runner.sh - fail fast when a CI test job lands on a runner that cannot run the tests.
#
# The package targets macOS 26 (`.macOS(.v26)`), so test binaries load only on macOS 26 or later, and the
# project builds for Apple silicon. The test workflows take their runner from the MACOS_RUNNER repository
# variable (default macos-26); this guard turns a wrong label into one clear error instead of build noise.
#
# Usage: Scripts/ci/check-macos-runner.sh
#
# Test overrides (used instead of the real tools when set, even if empty):
#   SWIFTEDIT_RUNNER_OS_VERSION  replaces `sw_vers -productVersion`
#   SWIFTEDIT_RUNNER_ARCH        replaces `uname -m`
#
# Exit codes:
#   0  macOS 26 or later on arm64
#   1  any other OS version, an unparsable version, or another architecture (prints a GitHub ::error::)
set -eu

version="${SWIFTEDIT_RUNNER_OS_VERSION-$(sw_vers -productVersion 2>/dev/null || true)}"
arch="${SWIFTEDIT_RUNNER_ARCH-$(uname -m)}"
major="${version%%.*}"

case "$major" in
    '' | *[!0-9]*) supported=no ;;
    *) if [ "$major" -ge 26 ] && [ "$arch" = "arm64" ]; then supported=yes; else supported=no; fi ;;
esac

if [ "$supported" != yes ]; then
    printf '::error::Runner is macOS %s %s; tests need macOS 26 or later on arm64. Check the MACOS_RUNNER repository variable.\n' \
        "${version:-unknown}" "${arch:-unknown}"
    exit 1
fi
printf 'Runner OK: macOS %s %s\n' "$version" "$arch"
