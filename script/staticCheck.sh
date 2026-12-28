ccheck_lib() {
    local include_dir="$1"
    local target_dir="$2"

    cppcheck \
        --std=c11 \
        --enable=warning,style,performance,portability \
        -I "$include_dir" \
        --suppress=unusedFunction \
        --suppress=missingInclude \
        --suppress=missingIncludeSystem \
        "$target_dir"
}

cxxcheck_lib() {
    local include_dir="$1"
    local target_dir="$2"

    cppcheck \
        --std=c++20 \
        --enable=warning,style,performance,portability \
        -I "$include_dir" \
        --suppress=unusedFunction \
        --suppress=missingInclude \
        --suppress=missingIncludeSystem \
        "$target_dir"
}

cppcheck_lib() {
    local includes="$1"
    local target="$2"

    local IARGS=()
    for dir in $includes; do
        IARGS+=(-I "$dir")
    done

    cppcheck \
        --std=c++20 \
        --enable=warning,style,performance,portability \
        "${IARGS[@]}" \
        --suppress=unusedFunction \
        --suppress=missingInclude \
        --suppress=missingIncludeSystem \
        "$target"
}

usage() {
    cat <<EOF
Usage: $0 <command> <include-dir> <target-dir>
Commands:
  ccheck   Run the C checker using the C11 standard.
  cxxcheck Run the C++ checker using the C++20 standard.
  cppcheck Run the C++ checker with whitespace-separated include directories.
EOF
}

if [[ $# -ne 3 ]]; then
    usage >&2
    exit 2
fi

command_name="$1"
include_dir="$2"
target_dir="$3"

case "$command_name" in
    ccheck)
        ccheck_lib "$include_dir" "$target_dir"
        ;;
    cxxcheck)
        cxxcheck_lib "$include_dir" "$target_dir"
        ;;
    cppcheck)
        cppcheck_lib "$include_dir" "$target_dir"
        ;;
    *)
        echo "Unknown command: $command_name" >&2
        usage >&2
        exit 2
        ;;
esac