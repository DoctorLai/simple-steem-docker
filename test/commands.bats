#!/usr/bin/env bats

load helper

@test "start runs steemd with the default options" {
    run ./run.sh start
    [ "$status" -eq 0 ]
    assert_docker "run -d --name steem -it --init --restart unless-stopped --network steem-net" \
        "--network-alias steemd -p 2001:2001 -p 8091:8091 --ulimit nofile=999999:999999" \
        "-v $LOCAL_STEEM_LOCATION:/steem steem:latest steemd --data-dir=/steem"
}

@test "start uses the settings" {
    export DOCKER_NAME=node2 DOCKER_IMAGE=justyy/steem:debian13 RESTART_POLICY=on-failure:3 \
        DOCKER_NETWORK=net2 DOCKER_ALIAS=alias2 SEED_PORT="" API_PORT="-p 127.0.0.1:9091:8091" \
        ULIMIT_NUMBER=1024 DOCKER_EXTRA_ARGS="--memory 16g --log-opt max-size=100m"
    run ./run.sh start
    [ "$status" -eq 0 ]
    assert_docker "run -d --name node2 -it --init --restart on-failure:3 --network net2" \
        "--network-alias alias2 -p 127.0.0.1:9091:8091 --memory 16g --log-opt max-size=100m" \
        "--ulimit nofile=1024:1024 -v $LOCAL_STEEM_LOCATION:/steem justyy/steem:debian13" \
        "steemd --data-dir=/steem"
}

@test "start creates the network only if it is missing" {
    ./run.sh start
    assert_docker "network create steem-net"
    : >"$FAKE/calls"
    ./run.sh restart
    refute_docker "network create"
}

@test "start fails if the node is already running" {
    given_container steem running
    run ./run.sh start
    [ "$status" -eq 1 ]
    [ "$output" = "Container 'steem' is already running." ]
    refute_docker run
}

@test "start replaces a stopped container" {
    given_container steem exited
    run ./run.sh start
    [ "$status" -eq 0 ]
    assert_docker "rm steem"
    [ "$(container_state steem)" = "running" ]
}

@test "containers with a similar name are not mistaken for the node" {
    given_container steem-jussi-1 running
    given_container my.steem running
    run ./run.sh status
    [ "$status" -eq 1 ]
    [ "$output" = "Container 'steem' does not exist." ]
    ./run.sh start
    ./run.sh stop
    [ "$(container_state steem-jussi-1)" = "running" ]
    [ "$(container_state my.steem)" = "running" ]
}

@test "start downloads a missing image" {
    DOCKER_IMAGE=justyy/steem:debian13 run ./run.sh start
    [ "$status" -eq 0 ]
    assert_docker "pull justyy/steem:debian13"
}

@test "restart lets Docker check the settings, and then replaces the container" {
    given_container steem running
    run ./run.sh restart
    [ "$status" -eq 0 ]
    [ "$(grep -oE '^(create|rm -v trial|stop -t 600 steem|run|rm steem|rename)' "$FAKE/calls" | paste -sd, -)" = \
        "create,rm -v trial,stop -t 600 steem,run,rename,rename,rm steem" ]
    [ "$(ls "$FAKE/containers")" = "steem" ]
    [ "$(container_state steem)" = "running" ]
}

@test "restart brings the old container back if the new one does not run" {
    # A port that is in use, and an image whose steemd ends right after the start.
    echo crash:latest >>"$FAKE/images"
    for setting in API_PORT=9999 DOCKER_IMAGE=crash:latest; do
        given_container steem running
        : >"$FAKE/calls"
        run env "$setting" ./run.sh restart
        echo "$setting: $output"
        [ "$status" -eq 1 ]
        [[ "$output" == *"so the old container was started again." ]]
        assert_docker "start steem"
        refute_docker "rename"
        [ "$(ls "$FAKE/containers")" = "steem" ]
        [ "$(container_state steem)" = "running" ]
    done
}

@test "restart finishes even if the SSH connection is lost" {
    echo crash:latest >>"$FAKE/images"
    for image in steem:latest crash:latest; do
        given_container steem running
        # grep ends as soon as the node stops, so that nothing can be printed anymore.
        DOCKER_IMAGE="$image" HANG_UP=yes ./run.sh restart 2>&1 | grep -q Stopping
        echo "$image: $(grep -H . "$FAKE"/containers/*)"
        [ "$(ls "$FAKE/containers")" = "steem" ]
        [ "$(container_state steem)" = "running" ]
    done
}

@test "start fails if steemd ends right after the start" {
    echo crash:latest >>"$FAKE/images"
    DOCKER_IMAGE=crash:latest run ./run.sh start
    [ "$status" -eq 1 ]
    [[ "$output" == *"The node does not run. To see why, run: ./run.sh logs" ]]
}

@test "restart starts the node if it is not running" {
    run ./run.sh restart
    [ "$status" -eq 0 ]
    [ "$(container_state steem)" = "running" ]
    given_container steem exited
    run ./run.sh restart
    [ "$status" -eq 0 ]
    [ "$(container_state steem)" = "running" ]
}

@test "wrong settings do not take down a running node" {
    given_container steem running
    for setting in RESTART_POLICY=allways RESTART_POLICY=on-failure:x DOCKER_EXTRA_ARGS=--invalid \
        LOCAL_STEEM_LOCATION=/does/not/exist LOCAL_STEEM_LOCATION=data DOCKER_IMAGE=unknown/image; do
        run env "$setting" ./run.sh restart
        echo "$setting: $output"
        [ "$status" -eq 1 ]
        [ "$(container_state steem)" = "running" ]
    done
    [[ "$output" == *"If there is no such image, change DOCKER_IMAGE"* ]]
}

@test "wrong settings do not remove a stopped container" {
    given_container steem exited
    LOCAL_STEEM_LOCATION=/does/not/exist run ./run.sh start
    [ "$status" -eq 1 ]
    [ "$(container_state steem)" = "exited" ]
}

@test "stop waits up to 10 minutes and keeps the volume with the wallet" {
    given_container steem running
    run ./run.sh stop
    [ "$status" -eq 0 ]
    assert_docker "stop -t 600 steem"
    assert_docker "rm steem"
}

@test "kill removes running and stopped containers" {
    for state in running exited; do
        given_container steem "$state"
        run ./run.sh kill
        [ "$status" -eq 0 ]
        [ ! -e "$FAKE/containers/steem" ]
    done
}

@test "commands fail if there is no container" {
    for command in stop kill status logs; do
        run ./run.sh "$command"
        [ "$status" -eq 1 ]
        [ "$output" = "Container 'steem' does not exist." ]
    done
}

@test "commands fail if the node is not running" {
    given_container steem exited
    for command in wallet debug health; do
        run ./run.sh "$command"
        [ "$status" -eq 1 ]
        [ "$output" = "Container 'steem' is not running. Please start it first." ]
    done
}

@test "status describes the container" {
    given_container steem exited
    run ./run.sh status
    [ "$status" -eq 0 ]
    [[ "$output" == *"Container Name : steem"* ]]
    [[ "$output" == *"Restart Count  :"* ]]
}

@test "logs shows the last lines and follows the log" {
    given_container steem running
    ./run.sh logs
    assert_docker "logs -n 100 -f steem"
    ./run.sh logs 500
    assert_docker "logs -n 500 -f steem"
    ./run.sh logs all true
    assert_docker "logs -n all steem"
}

@test "container_logs reads the log files of all containers" {
    mkdir bin
    printf '#!/bin/sh\necho "tail $*"\n' >bin/tail
    chmod +x bin/tail
    run env PATH="$PWD/bin:$PATH" ./run.sh container_logs
    [[ "$output" == "tail -n 100 -f /var/lib/docker/containers/"* ]]
    run env PATH="$PWD/bin:$PATH" ./run.sh container_logs all true
    [[ "$output" == "tail -n +1 /var/lib/docker/containers/"* ]]
}

@test "wallet connects to the node and passes options on" {
    given_container steem running
    ./run.sh wallet
    assert_docker "exec -it steem cli_wallet -s ws://127.0.0.1:8090"
    STEEM_WS_PORT=9090 ./run.sh wallet -w /steem/wallet.json
    assert_docker "exec -it steem cli_wallet -s ws://127.0.0.1:9090 -w /steem/wallet.json"
}

@test "debug opens a shell in the container" {
    given_container steem running
    ./run.sh debug
    assert_docker "exec -it steem /bin/bash"
}

@test "test publishes the ports unless the node uses them" {
    ./run.sh test
    assert_docker "run -it --rm --network steem-net --network-alias steemd-test -p 2001:2001" \
        "-p 8091:8091 --ulimit nofile=999999:999999 -v $LOCAL_STEEM_LOCATION:/steem steem:latest" \
        "/bin/bash"
    given_container steem running
    DOCKER_EXTRA_ARGS="-p 8090:8090" ./run.sh test
    assert_docker "run -it --rm --network steem-net --network-alias steemd-test" \
        "--ulimit nofile=999999:999999 -v $LOCAL_STEEM_LOCATION:/steem steem:latest /bin/bash"
}

@test "pull downloads the image" {
    DOCKER_IMAGE=justyy/steem:debian13 ./run.sh pull
    assert_docker "pull justyy/steem:debian13"
}

@test "health succeeds if the node is in sync" {
    given_container steem running
    printf '0.0.0.0:8091\n[::]:8091\n' >"$FAKE/port"
    run ./run.sh health
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "Node       : http://0.0.0.0:8091" ]
    [ "${lines[1]}" = "Head block : 12345" ]
    [ "${lines[2]}" = "Status     : in sync" ]
}

@test "health fails if the head block is older than a minute" {
    run ./run.sh health https://age-50.example
    [ "$status" -eq 0 ]
    run ./run.sh health https://age-70.example
    [ "$status" -eq 1 ]
    [[ "$output" == *"Status     : behind by 0d 0h 1m 1"* ]]
    run ./run.sh health https://age-93784.example
    [ "$status" -eq 1 ]
    [[ "$output" == *"Status     : behind by 1d 2h 3m "* ]]
}

@test "health fails if the node does not answer correctly" {
    for url in https://down.example https://broken.example; do
        run ./run.sh health "$url"
        [ "$status" -eq 1 ]
        [[ "$output" == *"The node does not answer."* ]]
    done
}

@test "health explains why the local node cannot be reached" {
    given_container steem running
    run ./run.sh health
    [ "$status" -eq 1 ]
    [[ "$output" == "Port 8091 of 'steem' is not published."* ]]
    echo down.example:8091 >"$FAKE/port"
    run ./run.sh health
    [ "$status" -eq 1 ]
    [[ "$output" == *"The node does not answer. It may still be starting"* ]]
    given_container steem restarting
    run ./run.sh health
    [ "$status" -eq 1 ]
    [[ "$output" == "Container 'steem' stops and restarts again and again."* ]]
}

@test "check_nodes checks every listed node once" {
    # Port 0 lets the system choose a free port.
    node -e 'require("net").createServer().listen(0, "127.0.0.1", function () {
        console.log(this.address().port);
    })' >port 3>&- &
    server=$!
    until [ -s port ]; do sleep 0.1; done
    printf 'https://%s.example\n' up age-70 down up >steem-rpc-nodes.txt
    printf 'p2p-seed-node = 127.0.0.1:%s # comment\n' "$(cat port)" 1 >steem-seed-nodes.txt
    run ./run.sh check_nodes
    kill "$server"
    [ "$status" -eq 0 ]
    [ "$output" = "RPC nodes:
  OK      https://up.example
  FAIL    https://down.example
  BEHIND  https://age-70.example
Seed nodes:
  OK      127.0.0.1:$(cat port)
  FAIL    127.0.0.1:1" ]
}

@test "install_docker does nothing if Docker is installed" {
    run ./run.sh install_docker
    [ "$status" -eq 0 ]
    [ "$output" = "Docker is already installed." ]
}

@test "without Docker, install_docker runs the installer and other commands suggest it" {
    mkdir bin
    for tool in bash sh cat date dirname readlink; do
        ln -s "$(command -v "$tool")" bin/
    done
    ln -s "$REPO/test/fakes/curl" bin/
    run env PATH="$PWD/bin" ./run.sh install_docker
    [ "$status" -eq 0 ]
    [[ "$output" == *"The installer runs."* ]]
    run env PATH="$PWD/bin" ./run.sh start
    [ "$status" -eq 1 ]
    [ "${lines[1]}" = "To install it, run: ./run.sh install_docker" ]
}

@test "problems with the Docker daemon are not reported as a missing container" {
    touch "$FAKE/daemon-down"
    for command in start stop restart status health; do
        run ./run.sh "$command"
        [ "$status" -eq 1 ]
        [ "$output" = "Error response from daemon: the daemon is not running" ]
    done
}

@test "sh can run the script" {
    [[ "$(sh ./run.sh version)" == "simple-steem-docker "* ]]
    [[ "$(POSIXLY_CORRECT=1 ./run.sh version)" == "simple-steem-docker "* ]]
}

@test "help succeeds, while a missing or unknown command fails" {
    run ./run.sh help
    [ "$status" -eq 0 ]
    [[ "$output" == "Usage: ./run.sh <command>"* ]]
    run ./run.sh
    [ "$status" -eq 1 ]
    [[ "$output" == "Usage: ./run.sh <command>"* ]]
    run ./run.sh strat
    [ "$status" -eq 1 ]
    [ "${lines[0]}" = "Unknown command: strat" ]
}
