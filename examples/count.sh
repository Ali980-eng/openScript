#!/usr/bin/env bash
set -euo pipefail

example_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
bash "$example_dir/../script/count.sh" count-lines "$example_dir/sample.cpp"
