#!/bin/bash
# Creates dist/simple-steem-docker-<version>.zip with the files that are needed to run a node.
set -euo pipefail
cd "$(dirname "$0")/.."

name="simple-steem-docker-$(sed -n 's/^VERSION="\(.*\)"$/\1/p' run.sh)"
rm -rf dist
mkdir -p "dist/$name"
cp -R run.sh .env.example steem-*.txt examples ./*.md LICENSE "dist/$name/"
cd dist
zip -qrX "$name.zip" "$name"
rm -r "$name"
echo "Created dist/$name.zip"
