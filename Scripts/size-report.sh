#!/usr/bin/env bash
# ==============================================================================
# size-report.sh
# Measures the staged Release SwiftEdit.app and compares it with the previous
# release (local only; GitHub CI never runs it).
#
# Usage:
#   ./Scripts/size-report.sh [--build] [--write-baseline] [--build-root <dir>] [--out <dir>] [--help]
#
# Measures (bytes): whole app, executable, __TEXT segment, Contents/Resources,
# and per-module __TEXT from <version>/SwiftEdit.app.linkmap when present
# (written by build-app.sh when SWIFTEDIT_LINK_MAP is set).
# "Current" is the newest build/<x.y.z>/SwiftEdit.app (pre-releases ignored);
# "previous" is the one before it.
#
# Outputs: <out>/size-report.json and <out>/size-report.md (default .tmp/output).
#
# Exit Codes:
#   0 - Report written
#   1 - Invalid arguments, missing Release app or tool, or build failure
# ==============================================================================
set -euo pipefail
IFS=$'\n\t'

print_help() {
    sed -n '3,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

fail() {
    printf 'Error: %s\n' "$1" >&2
    exit 1
}

# Sum of regular file sizes below a path (0 when absent); du would report blocks, not bytes.
tree_bytes() {
    local path="$1"
    [[ -e "$path" ]] || { printf '0'; return; }
    find "$path" -type f -exec stat -f%z {} + | awk '{ total += $1 } END { printf "%d", total }'
}

text_segment_bytes() {
    local executable="$1"
    size -m -arch "$(uname -m)" "$executable" 2>/dev/null \
        | awk '/^Segment __TEXT:/ { print $3; found = 1; exit } END { if (!found) print 0 }'
}

# Per-module __TEXT bytes from an ld64 link map, as a JSON array sorted by size (largest first).
module_json() {
    local link_map="$1"
    [[ -f "$link_map" ]] || { printf '[]'; return; }
    # Symbol names may hold non-UTF-8 bytes: parse as raw bytes.
    LC_ALL=C awk '
        function hex(value,    digits, i, n, c) {
            digits = "0123456789abcdef"; n = 0; value = tolower(value); sub(/^0x/, "", value)
            for (i = 1; i <= length(value); i++) { c = index(digits, substr(value, i, 1)); n = n * 16 + c - 1 }
            return n
        }
        function module_name(path,    name) {
            name = path; sub(/.*\//, "", name)
            if (name ~ /^lib.*\.a\(/) { sub(/^lib/, "", name); sub(/\.a\(.*$/, "", name) } else { sub(/\.o$/, "", name) }
            return name
        }
        /^# Object files:/ { mode = "objects"; next }
        /^# Sections:/ { mode = "sections"; next }
        /^# Symbols:/ { mode = "symbols"; next }
        /^#/ { next }
        mode == "objects" && match($0, /^\[ *[0-9]+\] /) {
            id = $0; sub(/^\[ */, "", id); sub(/\].*$/, "", id)
            path = substr($0, RLENGTH + 1); objects[id] = module_name(path); next
        }
        mode == "sections" && $3 == "__TEXT" { starts[++ranges] = hex($1); ends[ranges] = hex($1) + hex($2); next }
        mode == "symbols" && match($0, /\[ *[0-9]+\]/) {
            id = substr($0, RSTART + 1, RLENGTH - 2); gsub(/ /, "", id); address = hex($1)
            for (r = 1; r <= ranges; r++) if (address >= starts[r] && address < ends[r]) { bytes[objects[id]] += hex($2); break }
        }
        END { for (m in bytes) if (m != "" && bytes[m] > 0) printf "%d\t%s\n", bytes[m], m }
    ' "$link_map" | LC_ALL=C sort -rn | LC_ALL=C awk -F '\t' '
        BEGIN { printf "[" }
        { gsub(/["\\]/, "", $2); printf "%s{\"name\":\"%s\",\"textBytes\":%d}", (NR > 1 ? "," : ""), $2, $1 }
        END { printf "]" }
    '
}

# JSON object describing one staged app.
measure_json() {
    local app="$1"
    local version="$2"
    local executable="${app}/Contents/MacOS/SwiftEdit"
    [[ -f "$executable" ]] || fail "executable missing in ${app}"
    printf '{"version":"%s","appBytes":%s,"executableBytes":%s,"textBytes":%s,"resourcesBytes":%s,"modules":%s}' \
        "$version" "$(tree_bytes "$app")" "$(stat -f%z "$executable")" "$(text_segment_bytes "$executable")" \
        "$(tree_bytes "${app}/Contents/Resources")" "$(module_json "${app}.linkmap")"
}

json_field() {
    /usr/bin/plutil -extract "$2" raw -o - -- "$1" 2>/dev/null || printf '0'
}

write_markdown() {
    local json="$1"
    local markdown="$2"
    {
        printf '# Size report %s\n\n' "$(json_field "$json" current.version)"
        printf '| Metric | Current | Previous | Delta |\n|---|---:|---:|---:|\n'
        local key
        for key in appBytes executableBytes textBytes resourcesBytes; do
            printf '| %s | %s | %s | %s |\n' "$key" "$(json_field "$json" "current.${key}")" \
                "$(json_field "$json" "previous.${key}")" "$(json_field "$json" "delta.${key}")"
        done
        printf '\n## Modules (__TEXT, current)\n\n| Module | Bytes |\n|---|---:|\n'
        local count index
        count="$(json_field "$json" current.modules)"
        for ((index = 0; index < count; index++)); do
            printf '| %s | %s |\n' "$(json_field "$json" "current.modules.${index}.name")" \
                "$(json_field "$json" "current.modules.${index}.textBytes")"
        done
    } >"$markdown"
}

main() {
    local script_dir repo_root
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    repo_root="$(cd "${script_dir}/.." && pwd)"
    local build_root="${repo_root}/build"
    local out_dir="${repo_root}/.tmp/output"
    local do_build="false"
    local write_baseline="false"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --build) do_build="true" ;;
            --write-baseline) write_baseline="true" ;;
            --build-root) [[ $# -ge 2 ]] || fail "--build-root requires a directory"; build_root="$2"; shift ;;
            --out) [[ $# -ge 2 ]] || fail "--out requires a directory"; out_dir="$2"; shift ;;
            -h|--help) print_help; return 0 ;;
            *) fail "unknown argument $1" ;;
        esac
        shift
    done
    command -v size >/dev/null 2>&1 || fail "size (Xcode command line tools) not found"

    if [[ "$do_build" == "true" ]]; then
        local version
        version="$(/usr/bin/plutil -extract version raw -o - "${repo_root}/version.json" | tr -d '[:space:]')"
        SWIFTEDIT_LINK_MAP="${build_root}/${version}/SwiftEdit.app.linkmap" \
            "${script_dir}/build-app.sh" --configuration Release --derived-data "${repo_root}/.tmp/DerivedData"
    fi

    local versions=()
    local candidate
    for candidate in "$build_root"/*/SwiftEdit.app; do
        [[ -d "$candidate" ]] || continue
        candidate="$(basename "$(dirname "$candidate")")"
        [[ "$candidate" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && versions+=("$candidate")
    done
    [[ ${#versions[@]} -gt 0 ]] || fail "No Release app found under ${build_root}/<x.y.z>/SwiftEdit.app (run with --build)"
    local sorted
    sorted="$(printf '%s\n' "${versions[@]}" | sort -t. -k1,1n -k2,2n -k3,3n)"
    local current previous=""
    current="$(printf '%s\n' "$sorted" | tail -n 1)"
    [[ ${#versions[@]} -gt 1 ]] && previous="$(printf '%s\n' "$sorted" | tail -n 2 | head -n 1)"

    local current_json previous_json="null" delta_json="null"
    current_json="$(measure_json "${build_root}/${current}/SwiftEdit.app" "$current")"
    mkdir -p "$out_dir"
    local json="${out_dir}/size-report.json"
    if [[ -n "$previous" ]]; then
        previous_json="$(measure_json "${build_root}/${previous}/SwiftEdit.app" "$previous")"
        printf '{"current":%s,"previous":%s}' "$current_json" "$previous_json" >"$json"
        local key parts=()
        for key in appBytes executableBytes textBytes resourcesBytes; do
            parts+=("\"${key}\":$(( $(json_field "$json" "current.${key}") - $(json_field "$json" "previous.${key}") ))")
        done
        delta_json="{$(IFS=,; printf '%s' "${parts[*]}")}"
    fi
    printf '{"current":%s,"previous":%s,"delta":%s}\n' "$current_json" "$previous_json" "$delta_json" >"$json"
    write_markdown "$json" "${out_dir}/size-report.md"

    if [[ "$write_baseline" == "true" ]]; then
        printf '{\n  "version": "%s",\n  "executableBytes": %s\n}\n' "$current" \
            "$(json_field "$json" current.executableBytes)" >"${script_dir}/size-baseline.json"
    fi
    printf 'Size report: %s\n' "${out_dir}/size-report.md"
}

main "$@"
