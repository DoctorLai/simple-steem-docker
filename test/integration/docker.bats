#!/usr/bin/env bats
#
# Runs run.sh with the real Docker and steemd. The node has its own name, network, port and data
# directory, and an empty chain without peers, so it does not disturb a node on this computer.
# The tests depend on each other: the first one starts the node.

bats_require_minimum_version 1.5.0

setup_file() {
    export DOCKER_NAME="run-sh-test-$$"
    export DOCKER_NETWORK="$DOCKER_NAME"
    export DOCKER_IMAGE="${TEST_IMAGE:-justyy/steem:ubuntu24.04}"
    export LOCAL_STEEM_LOCATION="$BATS_FILE_TMPDIR/data"
    export SEED_PORT="" API_PORT="-p 127.0.0.1::8091" # Docker chooses a free port
    unset RESTART_POLICY STEEM_WS_PORT DOCKER_ALIAS ULIMIT_NUMBER
    # Without this mount, each container would leave an anonymous volume behind.
    export VAR_STEEM="$BATS_FILE_TMPDIR/data/var:/var/steem"
    export DOCKER_EXTRA_ARGS="-v $VAR_STEEM"

    mkdir -p "$LOCAL_STEEM_LOCATION/var"
    cat >"$LOCAL_STEEM_LOCATION/config.ini" <<EOF
plugin = condenser_api database_api network_broadcast_api account_by_key account_by_key_api
webserver-http-endpoint = 0.0.0.0:8091
webserver-ws-endpoint = 0.0.0.0:8090
p2p-seed-node = 127.0.0.1:1
shared-file-size = 1G
EOF
    # A copy, because run.sh would read the .env file of the developer.
    cp "$BATS_TEST_DIRNAME/../../run.sh" "$BATS_FILE_TMPDIR/"
}

setup() {
    cd "$BATS_FILE_TMPDIR" || return
}

teardown_file() {
    docker rm -f "$DOCKER_NAME" >/dev/null 2>&1 || true
    docker network rm "$DOCKER_NETWORK" >/dev/null
    # steemd runs as root, so only root can delete its files.
    docker run --rm -v "$LOCAL_STEEM_LOCATION:/steem" "$DOCKER_IMAGE" find /steem -mindepth 1 -delete
}

# Runs a command in a terminal, and types text after a few seconds.
type_into() {
    local command="$1" text="$2"
    { sleep 5 && echo "$text" && sleep 2 && printf '\004' && sleep 2; } \
        | timeout 60 script -qec "$command" /dev/null
}

@test "start runs the node, and health and status describe it" {
    ./run.sh start
    for _ in {1..60}; do
        run ./run.sh health
        [[ "$output" != *"Head block"* ]] || break
        sleep 1
    done
    [ "$status" -eq 1 ]
    [[ "$output" == *"Head block : 0"* ]]
    [[ "$output" == *"Status     : behind by "* ]]

    run ./run.sh status
    [ "$status" -eq 0 ]
    [[ "$output" == *"Image          : $DOCKER_IMAGE"* ]]
    [[ "$output" == *"Running        : true"* ]]
    [[ "$output" == *"Ports          : 8091/tcp -> 127.0.0.1:"* ]]
    [[ "$output" == *"$LOCAL_STEEM_LOCATION -> /steem"* ]]
    [[ "$output" == *"Ulimit nofile  : 999999"* ]]
    [[ "$output" == *"Restart Policy : unless-stopped"* ]]
    [[ "$output" == *"Restart Count  : 0"* ]]
    [[ "$output" == *"Networks       : $DOCKER_NETWORK "* ]]
}

@test "logs shows the log of steemd" {
    run ./run.sh logs all true
    [[ "$output" == *"STARTING STEEM NETWORK"* ]]
    run ./run.sh logs 3 true
    [ "${#lines[@]}" -le 3 ]
}

@test "other containers in the network reach the node as steemd" {
    docker run --rm --network "$DOCKER_NETWORK" "$DOCKER_IMAGE" \
        bash -c 'exec 3<>/dev/tcp/steemd/8091'
}

@test "wallet connects to the node and can keep its file in the data directory" {
    run type_into "./run.sh wallet -w /steem/wallet.json" 'set_password "test"'
    [[ "$output" == *"locked >>>"* ]]
    [ -e "$LOCAL_STEEM_LOCATION/wallet.json" ]
}

@test "test opens a shell while the node is running" {
    run type_into "./run.sh test" "echo \"found \$(grep -c webserver /steem/config.ini)\""
    [[ "$output" == *"'$DOCKER_NAME' is running"* ]]
    [[ "$output" == *"found 2"* ]]
}

@test "restart replaces the container, even if steemd is still starting" {
    before="$(docker container inspect -f '{{.Id}}' "$DOCKER_NAME")"
    timeout 120 ./run.sh restart
    timeout 120 ./run.sh restart
    [ "$(docker container inspect -f '{{.State.Running}}' "$DOCKER_NAME")" = "true" ]
    [ "$(docker container inspect -f '{{.Id}}' "$DOCKER_NAME")" != "$before" ]
}

@test "wrong settings do not take the node down" {
    before="$(docker container inspect -f '{{.Id}}' "$DOCKER_NAME")"
    for setting in RESTART_POLICY=allways API_PORT=8091:809l ULIMIT_NUMBER=99k \
        "DOCKER_EXTRA_ARGS=--memroy 16g" "DOCKER_EXTRA_ARGS=-v /a:/b:invalid"; do
        run env "$setting" ./run.sh restart
        echo "$setting: $output"
        [ "$status" -eq 1 ]
    done
    [ "$(docker container inspect -f '{{.Id}} {{.State.Running}}' "$DOCKER_NAME")" = "$before true" ]

    # Docker accepts the first setting, but the kernel does not. With the second one, the container
    # starts, but it ends right away.
    for setting in ULIMIT_NUMBER=2147483647 "DOCKER_EXTRA_ARGS=-v $VAR_STEEM --entrypoint /bin/false"; do
        run env "$setting" ./run.sh restart
        echo "$setting: $output"
        [ "$status" -eq 1 ]
        [[ "$output" == *"so the old container was started again."* ]]
        [ "$(docker container inspect -f '{{.Id}} {{.State.Running}}' "$DOCKER_NAME")" = "$before true" ]
        [ "$(docker ps -a --filter "name=$DOCKER_NAME" --format '{{.Names}}')" = "$DOCKER_NAME" ]
    done
}

@test "stop removes the container and keeps the data" {
    ./run.sh stop
    run ./run.sh status
    [ "$status" -eq 1 ]
    [ -d "$LOCAL_STEEM_LOCATION/blockchain" ]
}

@test "kill removes a container that is not running" {
    docker create --name "$DOCKER_NAME" -v "$VAR_STEEM" "$DOCKER_IMAGE"
    ./run.sh kill
    run ./run.sh status
    [ "$status" -eq 1 ]
}
