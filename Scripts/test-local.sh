#!/usr/bin/env bash
#
# test-local.sh - full local test run: everything GitHub CI skips, in one command.
#
# Usage:
#   Scripts/test-local.sh [--results <dir>]
#   Scripts/test-local.sh --help
#
# Run it before merging plugin work, before every release tag and after each macOS update:
# GitHub runs only the lean root suite and the plugin unit tests.
#
# Steps, in order (the run stops at the first failure):
#   toolchain          Scripts/ci/check-macos-runner.sh: macOS 26+ arm64 and the Xcode pinned in .xcode-version
#   root               swift test --no-parallel, ungated (UI windows, timing budgets, heavy documents,
#                      packaging and script tests)
#   sdk                swift test for Plugins/SDK
#   template           swift test for Plugins/Template
#   package-template   Plugins/Scripts/package-plugin.sh on the Template
#   catalog-roundtrip  merge, sign and verify a catalog with an ephemeral key that lives only in a
#                      shell variable
#
# Outputs (default --results: .tmp/test-results/local):
#   summary.txt    one line per step: "PASS <step>" or "FAIL <step> (exit <code>)"
#   <step>.log     full output of each step
# Build scratch folders and packages go under .tmp/test-local/.
#
# Test hook: SWIFTEDIT_TEST_LOCAL_STEPS replaces the default steps with lines "<name><TAB><command>";
# each command runs with `bash -c`. TestLocalScriptTests uses it, because the default root step
# runs that very suite.
#
# Exit codes:
#   0  every step passed
#   2  usage error or malformed SWIFTEDIT_TEST_LOCAL_STEPS
#   N  exit code of the first failing step
set -euo pipefail
IFS=$'\n\t'

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly repo_root
readonly work_dir="${repo_root}/.tmp/test-local"
readonly step_name_pattern='^[a-z0-9-]+$'
results_dir="${repo_root}/.tmp/test-results/local"

usage() {
    printf 'usage: %s [--results <dir>]\n' "$0" >&2
    exit 2
}

help() {
    sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed -e '/^set -euo/d' -e 's/^# \{0,1\}//'
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --results) [[ $# -ge 2 ]] || usage; results_dir="$2"; shift 2 ;;
        -h|--help) help ;;
        *) usage ;;
    esac
done

step_toolchain() {
    "${repo_root}/Scripts/ci/check-macos-runner.sh"
}

step_root() {
    (cd "$repo_root" && env -u SWIFTEDIT_RELEASE_PIPELINE swift test --no-parallel)
}

step_sdk() {
    swift test --package-path "${repo_root}/Plugins/SDK" --scratch-path "${work_dir}/sdk"
}

step_template() {
    swift test --package-path "${repo_root}/Plugins/Template" --scratch-path "${work_dir}/template"
}

step_package_template() {
    "${repo_root}/Plugins/Scripts/package-plugin.sh" "${repo_root}/Plugins/Template" \
        --expect-id it.ph.template --out "${work_dir}/plugins"
}

step_catalog_roundtrip() {
    local catalog_dir="${work_dir}/catalog"
    local key
    rm -rf -- "${catalog_dir:?}"
    mkdir -p "${catalog_dir}/meta"
    cp "${work_dir}"/plugins/*.json "${catalog_dir}/meta/"
    key="$(swift run --quiet --package-path "${repo_root}/Plugins/SDK" --scratch-path "${work_dir}/sdk" \
        plugin-catalog keygen --public-key-out "${catalog_dir}/public-key.txt")"
    PLUGIN_CATALOG_SIGNING_KEY="$key" "${repo_root}/Plugins/Scripts/make-catalog.sh" \
        --input "${catalog_dir}/meta" --base-url "https://github.com/example/plugins/releases/download" \
        --output-dir "${catalog_dir}/out" --public-key "${catalog_dir}/public-key.txt"
}

names=()
commands=()
if [[ -n "${SWIFTEDIT_TEST_LOCAL_STEPS:-}" ]]; then
    while IFS= read -r line; do
        [[ "$line" == *$'\t'* ]] || usage
        name="${line%%$'\t'*}"
        [[ "$name" =~ $step_name_pattern ]] || usage
        names+=("$name")
        commands+=("${line#*$'\t'}")
    done <<< "$SWIFTEDIT_TEST_LOCAL_STEPS"
else
    names=(toolchain root sdk template package-template catalog-roundtrip)
fi

mkdir -p "$results_dir" "$work_dir"
summary="${results_dir}/summary.txt"
: > "$summary"

for index in "${!names[@]}"; do
    name="${names[$index]}"
    log="${results_dir}/${name}.log"
    printf '==> %s\n' "$name"
    status=0
    if [[ ${#commands[@]} -gt 0 ]]; then
        bash -c "${commands[$index]}" > "$log" 2>&1 || status=$?
    else
        "step_${name//-/_}" > "$log" 2>&1 || status=$?
    fi
    if [[ $status -ne 0 ]]; then
        printf 'FAIL %s (exit %d)\n' "$name" "$status" >> "$summary"
        printf 'Step %s failed with exit code %d; see %s\n' "$name" "$status" "$log"
        exit "$status"
    fi
    printf 'PASS %s\n' "$name" >> "$summary"
done

printf 'All %d steps passed; summary: %s\n' "${#names[@]}" "$summary"
