#!/bin/bash
# Checks the shell scripts with ShellCheck, or with its Docker image if ShellCheck is not installed.
set -euo pipefail
cd "$(dirname "$0")/.."

files=(run.sh scripts/*.sh test/*.bash test/*.bats test/integration/*.bats test/fakes/*)
if command -v shellcheck >/dev/null; then
    shellcheck "${files[@]}"
else
    docker run --rm -v "$PWD:/mnt:ro" koalaman/shellcheck:v0.11.0 "${files[@]}"
fi
echo "ShellCheck found no problems in ${#files[@]} files."
