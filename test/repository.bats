#!/usr/bin/env bats

load helper

@test "run.sh and package.json have the same version" {
    version="$(node -p "require('$REPO/package.json').version")"
    [[ "$(./run.sh version)" == "simple-steem-docker $version"* ]]
}

@test "the README describes every command and setting" {
    for command in $(./run.sh help | sed -nE 's/^  ([a-z_]+) .*/\1/p'); do
        echo "command: $command"
        grep -q "^| \`${command}[ \`]" "$REPO/README.md"
    done
    for setting in $(grep -oE '^#?[A-Z_]+=' "$REPO/.env.example" | tr -d '#='); do
        echo "setting: $setting"
        grep -q "^| \`$setting\` " "$REPO/README.md"
    done
}

@test "the node lists have no duplicates and no malformed lines" {
    cd "$REPO"
    [ "$(grep -vE '^(https://[a-z0-9./-]+|## .+|)$' steem-rpc-nodes.txt)" = "" ]
    [ "$(grep -vE '^(p2p-seed-node = [a-z0-9.-]+:[0-9]+( +# .*[^ ])?|## .+|)$' steem-seed-nodes.txt)" = "" ]
    [ "$(grep '^https' steem-rpc-nodes.txt | sort | uniq -d)" = "" ]
    [ "$(sed -nE 's/^p2p-seed-node = ([^ ]+).*/\1/p' steem-seed-nodes.txt | sort | uniq -d)" = "" ]
}
