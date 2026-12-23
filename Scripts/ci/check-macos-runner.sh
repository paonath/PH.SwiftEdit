#!/usr/bin/env bash
#
# check-macos-runner.sh - make sure tests run on the same platform and Xcode in CI and locally.
#
# Checks, in order:
#   1. macOS 26 or later on arm64 (the package targets `.macOS(.v26)`; test binaries load nowhere else).
#   2. The active Xcode equals the version pinned in `.xcode-version` at the repository root.
#      In GitHub Actions (GITHUB_ACTIONS=true), when `<apps>/Xcode_<pin>.app` exists, it is selected first and
#      `DEVELOPER_DIR` is appended to GITHUB_ENV so every later step uses it. A runner without that app passes
#      only if its active Xcode already is the pinned version (for example a self-hosted Mac).
#
# Runs as the first step after checkout in every workflow and as the first step of Scripts/test-local.sh, so a
# local run on another Xcode fails exactly like CI would. To move to a new Xcode, update `.xcode-version`
# after checking that the runner image (default label `xcode-27`, or the MACOS_RUNNER variable) ships it.
#
# Usage: Scripts/ci/check-macos-runner.sh
#
# Test overrides (used instead of the real tools when set, even if empty):
#   SWIFTEDIT_RUNNER_OS_VERSION     replaces `sw_vers -productVersion`
#   SWIFTEDIT_RUNNER_ARCH           replaces `uname -m`
#   SWIFTEDIT_RUNNER_XCODE_VERSION  replaces the version reported by `xcodebuild -version`
#   SWIFTEDIT_XCODE_APPS_DIR        folder searched for Xcode_<pin>.app (default /Applications)
#
# Exit codes:
#   0  supported runner and pinned Xcode active
#   1  unsupported OS or architecture, missing or malformed .xcode-version, or another Xcode (prints ::error::)
set -euo pipefail
IFS=$'\n\t'

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
readonly repo_root

fail() {
    printf '::error::%s\n' "$1"
    exit 1
}

pinned="$(tr -d '[:space:]' < "${repo_root}/.xcode-version" 2>/dev/null || true)"
[[ "$pinned" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || fail ".xcode-version is missing or is not an Xcode version like 27.2."

os_version="${SWIFTEDIT_RUNNER_OS_VERSION-$(sw_vers -productVersion 2>/dev/null || true)}"
arch="${SWIFTEDIT_RUNNER_ARCH-$(uname -m)}"
major="${os_version%%.*}"
if [[ ! "$major" =~ ^[0-9]+$ ]] || (( major < 26 )) || [[ "$arch" != "arm64" ]]; then
    fail "Runner is macOS ${os_version:-unknown} ${arch:-unknown}; tests need macOS 26 or later on arm64. Check the MACOS_RUNNER repository variable."
fi

selected=""
if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
    candidate="${SWIFTEDIT_XCODE_APPS_DIR:-/Applications}/Xcode_${pinned}.app/Contents/Developer"
    if [[ -d "$candidate" ]]; then
        selected="$candidate"
        export DEVELOPER_DIR="$selected"
    fi
fi

xcode="${SWIFTEDIT_RUNNER_XCODE_VERSION-$(xcodebuild -version 2>/dev/null | awk 'NR == 1 { print $2 }' || true)}"
if [[ "$xcode" != "$pinned" ]]; then
    fail "Xcode ${xcode:-unknown} is active but .xcode-version pins ${pinned}. Install or select Xcode ${pinned}, or update .xcode-version (on CI, check the runner label or MACOS_RUNNER)."
fi

if [[ -n "$selected" ]]; then
    printf 'DEVELOPER_DIR=%s\n' "$selected" >> "${GITHUB_ENV:?GITHUB_ENV is not set}"
fi
printf 'Runner OK: macOS %s %s, Xcode %s%s\n' "$os_version" "$arch" "$xcode" "${selected:+ ($selected)}"
