#!/bin/bash
#
# Manages a Steem node that runs in Docker. Run "./run.sh help" for the commands.
#
# Repository: https://github.com/doctorlai/simple-steem-docker
# Steem Witness: @justyy
# Acknowledgement: https://steemit.com/witness/@ety001/how-to-deploy-a-steem-witness-node-by-docker

# This script needs Bash, but "sh run.sh" works as well.
[ -n "${BASH_VERSION:-}" ] || exec bash "$0" "$@"
set +o posix
set -euo pipefail

VERSION="2026.12.26"
SCRIPT_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]:-$0}")")"
ENV_FILE="$SCRIPT_DIR/.env"

# The port on which steemd answers HTTP requests inside the container.
CONTAINER_API_PORT=8091
# Steem produces a block every 3 seconds. A node whose head block is older than this is not in sync.
MAX_BLOCK_AGE=60
# A new container must run for this number of seconds, before the script trusts it.
START_CHECK_SECONDS=10

# ==========================
# Settings
# ==========================

is_setting() {
    case "$1" in
        DOCKER_NAME | DOCKER_IMAGE | LOCAL_STEEM_LOCATION | RESTART_POLICY | STEEM_WS_PORT) ;;
        SEED_PORT | API_PORT | DOCKER_NETWORK | DOCKER_ALIAS | ULIMIT_NUMBER | DOCKER_EXTRA_ARGS) ;;
        *) return 1 ;;
    esac
}

# Reads the KEY=VALUE lines of a file without executing it. Exported variables win over the file.
load_env_file() {
    local file="$1" number=0 loaded=" " line key value
    while IFS= read -r line || [ -n "$line" ]; do
        number=$((number + 1))
        [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
        if ! [[ "$line" =~ ^[[:space:]]*(export[[:space:]]+)?([A-Z_]+)=(.*)$ ]] \
            || ! is_setting "${BASH_REMATCH[2]}"; then
            echo "Warning: line $number of $file is not a setting, ignoring it." >&2
            continue
        fi
        key="${BASH_REMATCH[2]}"
        value="${BASH_REMATCH[3]}"
        if [[ "$value" =~ ^[[:space:]]*\"([^\"]*)\"[[:space:]]*(#.*)?$ ]] \
            || [[ "$value" =~ ^[[:space:]]*\'([^\']*)\'[[:space:]]*(#.*)?$ ]]; then
            value="${BASH_REMATCH[1]}"
        else
            value="${value%%[[:space:]]#*}"            # a comment after the value
            value="${value#"${value%%[![:space:]]*}"}" # spaces before the value
            value="${value%"${value##*[![:space:]]}"}" # spaces and carriage returns after it
            if [[ "$value" =~ ^[\"\'#] ]]; then
                echo "Error: line $number of $file has a misplaced quote or comment." >&2
                exit 1
            fi
        fi
        if [ -z "${!key+set}" ] || [[ "$loaded" == *" $key "* ]]; then
            printf -v "$key" '%s' "$value"
            loaded+="$key "
        fi
    done <"$file"
}

if [ -f "$ENV_FILE" ]; then
    load_env_file "$ENV_FILE"
fi

: "${DOCKER_NAME:=steem}"
: "${DOCKER_IMAGE:=steem:latest}"
: "${LOCAL_STEEM_LOCATION:=/root/steem-docker/data/witness_node_data_dir}"
: "${RESTART_POLICY:=unless-stopped}" # no, always, unless-stopped or on-failure[:max-retries]
: "${STEEM_WS_PORT:=8090}"
: "${DOCKER_NETWORK:=steem-net}"
: "${DOCKER_ALIAS:=steemd}"
: "${ULIMIT_NUMBER:=999999}"
: "${DOCKER_EXTRA_ARGS:=}"
# An empty value means that the port is not published.
: "${SEED_PORT=-p 2001:2001}"
: "${API_PORT=-p 8091:8091}"

# Accepts "9091:8091" and "9091" as well as "-p 9091:8091". The second argument is the container port.
complete_port() {
    case "${!1}" in
        "" | -*) ;;
        *:*) printf -v "$1" -- '-p %s' "${!1}" ;;
        *) printf -v "$1" -- '-p %s:%s' "${!1}" "$2" ;;
    esac
}
complete_port SEED_PORT 2001
complete_port API_PORT "$CONTAINER_API_PORT"
DOCKER_ARGS="$SEED_PORT $API_PORT${DOCKER_EXTRA_ARGS:+ $DOCKER_EXTRA_ARGS}"

# ==========================
# Helpers
# ==========================

error() {
    echo "$*" >&2
}

require() {
    if ! command -v "$1" >/dev/null 2>&1; then
        error "'$1' is not installed."
        [ "$1" != "docker" ] || error "To install it, run: $0 install_docker"
        exit 1
    fi
}

# The names must be equal: "steem" must not match a container called "steem-jussi-1".
# Old versions of Bash need a temporary file for "<<<", which fails if the blockchain has filled the disk.
has_container() {
    local name="$1" names
    shift
    names="$(docker ps --format '{{.Names}}' "$@")" || exit 1
    [[ $'\n'"$names"$'\n' == *$'\n'"$name"$'\n'* ]]
}

container_exists() {
    has_container "$DOCKER_NAME" --all
}

container_running() {
    has_container "$DOCKER_NAME"
}

require_existing_container() {
    if ! container_exists; then
        error "Container '$DOCKER_NAME' does not exist."
        exit 1
    fi
}

require_running_container() {
    if ! container_running; then
        error "Container '$DOCKER_NAME' is not running. Please start it first."
        exit 1
    fi
}

ensure_network() {
    if ! docker network inspect "$DOCKER_NETWORK" >/dev/null 2>&1; then
        echo "Creating Docker network: $DOCKER_NETWORK"
        docker network create "$DOCKER_NETWORK"
    else
        echo "Docker network '$DOCKER_NETWORK' already exists."
    fi
}

# Creates or runs a container with the settings, for example: node_container run -d
node_container() {
    # Without --init, steemd ignores a stop signal until it has started up. Docker would then kill it
    # after the timeout, which can damage the chain database.
    # shellcheck disable=SC2086 # DOCKER_ARGS holds several arguments
    docker "$@" -it --init \
        --restart "$RESTART_POLICY" \
        --network "$DOCKER_NETWORK" \
        --network-alias "$DOCKER_ALIAS" \
        $DOCKER_ARGS \
        --ulimit "nofile=$ULIMIT_NUMBER:$ULIMIT_NUMBER" \
        -v "$LOCAL_STEEM_LOCATION":/steem \
        "$DOCKER_IMAGE" \
        steemd --data-dir=/steem
}

# Finds the problems that would prevent a start, before an old container is stopped or removed.
check_settings() {
    local trial
    docker ps >/dev/null || exit 1 # Docker says why it cannot be reached
    if ! [[ "$RESTART_POLICY" =~ ^(no|always|unless-stopped|on-failure(:[0-9]+)?)$ ]]; then
        error "Invalid RESTART_POLICY: $RESTART_POLICY"
        error "Valid values: no | always | unless-stopped | on-failure[:N]"
        exit 1
    fi
    if ! [[ "$LOCAL_STEEM_LOCATION" =~ ^[/.] ]]; then
        # Docker would use a volume with this name instead of the directory.
        error "LOCAL_STEEM_LOCATION must be an absolute path, but it is: $LOCAL_STEEM_LOCATION"
        exit 1
    fi
    if [ ! -d "$LOCAL_STEEM_LOCATION" ]; then
        error "The local steem data directory '$LOCAL_STEEM_LOCATION' does not exist."
        error "Please create it and ensure proper permissions, or change LOCAL_STEEM_LOCATION."
        exit 1
    fi
    if ! docker image inspect "$DOCKER_IMAGE" >/dev/null 2>&1; then
        echo "Pulling the image '$DOCKER_IMAGE', which is not on this computer."
        if ! docker pull "$DOCKER_IMAGE"; then
            error "If there is no such image, change DOCKER_IMAGE, for example to justyy/steem:ubuntu24.04"
            exit 1
        fi
    fi
    ensure_network
    # Docker checks all other settings when it creates a container.
    if ! trial="$(node_container create)"; then
        error "Docker cannot create a container with these settings, so nothing was started or stopped."
        exit 1
    fi
    docker rm -v "$trial" >/dev/null
}

inspect() {
    docker container inspect -f "$1" "$DOCKER_NAME"
}

# Prints the number of a node's head block and its age in seconds. Fails if the node does not answer.
head_block() {
    local request reply number time
    request='{"jsonrpc":"2.0","method":"condenser_api.get_dynamic_global_properties","params":[],"id":1}'
    reply="$(curl -fsS --max-time 10 -H 'Content-Type: application/json' --data "$request" "$1")" || return 1
    [[ "$reply" =~ \"head_block_number\":\ *([0-9]+) ]] || return 1
    number="${BASH_REMATCH[1]}"
    [[ "$reply" =~ \"time\":\ *\"([0-9T:-]+)\" ]] || return 1
    time="$(date -u -d "${BASH_REMATCH[1]}Z" +%s)" || return 1
    echo "$number $(($(date +%s) - time))"
}

check_rpc_node() {
    local number age result="FAIL"
    if read -r number age < <(head_block "$1" 2>/dev/null); then
        result="OK"
        [ "$age" -le "$MAX_BLOCK_AGE" ] || result="BEHIND"
    fi
    printf '  %-6s  %s\n' "$result" "$1"
}

check_seed_node() {
    local result="FAIL"
    # Bash opens a TCP connection for a redirection to /dev/tcp.
    # shellcheck disable=SC2016 # the inner shell expands $1 and $2
    if timeout 5 bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "${1%:*}" "${1##*:}" 2>/dev/null; then
        result="OK"
    fi
    printf '  %-6s  %s\n' "$result" "$1"
}

# Runs a function for each line of the input, all at the same time.
for_each_node() {
    local node
    while read -r node; do
        "$1" "$node" &
    done
    wait
}

# ==========================
# Commands
# ==========================

# Starts a container and watches it for a moment, because steemd ends right after the start if, for
# example, its config.ini is wrong.
run_node() {
    local second
    node_container run -d --name "$1" >/dev/null || return 1
    echo "Checking whether the node keeps running."
    for ((second = 0; second < START_CHECK_SECONDS; second++)); do
        sleep 1
        [ "$(docker container inspect -f '{{.State.Status}} {{.RestartCount}}' "$1")" = "running 0" ] || return 1
    done
}

start_node() {
    if container_exists; then
        echo "Removing existing/stopped container '$DOCKER_NAME'."
        docker rm "$DOCKER_NAME"
    fi
    if ! run_node "$DOCKER_NAME"; then
        error "The node does not run. To see why, run: $0 logs"
        exit 1
    fi
    echo "Started. To follow the log, run: $0 logs"
}

stop_node() {
    echo "Stopping container: $DOCKER_NAME (this can take up to 10 minutes)"
    docker stop -t 600 "$DOCKER_NAME" >/dev/null
}

cmd_start() {
    if container_running; then
        error "Container '$DOCKER_NAME' is already running."
        exit 1
    fi
    check_settings
    start_node
}

cmd_stop() {
    require_existing_container
    stop_node
    # Not "rm -v": the image keeps the wallet file of cli_wallet in an anonymous volume.
    docker rm "$DOCKER_NAME"
}

cmd_kill() {
    require_existing_container
    echo "Force killing container: $DOCKER_NAME"
    docker rm -f "$DOCKER_NAME"
}

cmd_restart() {
    local new="$DOCKER_NAME-new-$$" old="$DOCKER_NAME-old-$$"
    check_settings
    if ! container_running; then
        start_node
        return
    fi
    # Finish the restart, even if the SSH connection is lost while the node stops. Printing fails then,
    # and ends Docker commands, so their output is discarded and the messages come last.
    trap '' HUP PIPE
    stop_node
    # Some problems show up only now, for example a port that is in use. The old container is still there.
    if ! run_node "$new"; then
        docker logs -n 20 "$new" >&2 || true
        docker rm -f -v "$new" >/dev/null 2>&1 || true
        docker start "$DOCKER_NAME" >/dev/null
        error "The node does not run with these settings, so the old container was started again."
        exit 1
    fi
    docker rename "$DOCKER_NAME" "$old"
    docker rename "$new" "$DOCKER_NAME"
    docker rm "$old" >/dev/null
    echo "Restarted. To follow the log, run: $0 logs"
}

cmd_status() {
    require_existing_container
    echo "========================================="
    echo " Docker Container Status"
    echo "========================================="
    echo "Container Name : $DOCKER_NAME"
    echo "Container ID   : $(inspect '{{.Id}}' | cut -c 1-12)"
    echo "Image          : $(inspect '{{.Config.Image}}')"
    echo "Running        : $(inspect '{{.State.Running}}')"
    echo "Ports          : $(docker port "$DOCKER_NAME")"
    echo "Mounts         :"
    inspect '{{range .Mounts}}{{.Source}} -> {{.Destination}}{{"\n"}}{{end}}'
    echo "Ulimit nofile  : $(inspect '{{range .HostConfig.Ulimits}}{{if eq .Name "nofile"}}{{.Hard}}{{end}}{{end}}')"
    echo "Restart Policy : $(inspect '{{.HostConfig.RestartPolicy.Name}}')"
    echo "Restart Count  : $(inspect '{{.RestartCount}}')"
    echo "Memory/CPU     :"
    docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}" "$DOCKER_NAME"
    # shellcheck disable=SC2016 # these are variables of the template
    echo "Networks       : $(inspect '{{range $name, $network := .NetworkSettings.Networks}}{{$name}} {{end}}')"
    echo "========================================="
}

cmd_health() {
    local url="${1:-}" head age hint=""
    require curl
    if [ -z "$url" ]; then
        require docker
        require_running_container
        if [ "$(inspect '{{.State.Status}}')" = "restarting" ]; then
            error "Container '$DOCKER_NAME' stops and restarts again and again. See: $0 logs"
            exit 1
        fi
        # Prints one address per line, such as 0.0.0.0:8091 and [::]:8091.
        if ! url="$(docker port "$DOCKER_NAME" "$CONTAINER_API_PORT/tcp" 2>/dev/null)"; then
            error "Port $CONTAINER_API_PORT of '$DOCKER_NAME' is not published. See API_PORT, or run: $0 health <url>"
            exit 1
        fi
        url="http://${url%%$'\n'*}"
        hint=" It may still be starting, or its API is off. See: $0 logs"
    fi
    echo "Node       : $url"
    if ! head="$(head_block "$url")"; then
        error "The node does not answer.$hint"
        exit 1
    fi
    age="${head#* }"
    echo "Head block : ${head% *}"
    if [ "$age" -gt "$MAX_BLOCK_AGE" ]; then
        echo "Status     : behind by $((age / 86400))d $((age % 86400 / 3600))h $((age % 3600 / 60))m $((age % 60))s"
        exit 1
    fi
    echo "Status     : in sync"
}

cmd_logs() {
    local args=(-n "${1:-100}")
    require_existing_container
    [ "${2:-false}" = "true" ] || args+=(-f)
    docker logs "${args[@]}" "$DOCKER_NAME"
}

cmd_container_logs() {
    local lines="${1:-100}"
    [ "$lines" != "all" ] || lines="+1" # "tail -n +1" starts at the first line
    local args=(-n "$lines")
    [ "${2:-false}" = "true" ] || args+=(-f)
    tail "${args[@]}" /var/lib/docker/containers/*/*.log
}

cmd_wallet() {
    require_running_container
    docker exec -it "$DOCKER_NAME" cli_wallet -s "ws://127.0.0.1:$STEEM_WS_PORT" "$@"
}

cmd_debug() {
    require_running_container
    docker exec -it "$DOCKER_NAME" /bin/bash
}

cmd_test() {
    local options="$DOCKER_ARGS"
    if container_running; then
        echo "'$DOCKER_NAME' is running, so this container does not use its ports and extra arguments."
        options=""
    fi
    ensure_network
    # shellcheck disable=SC2086 # options holds several arguments
    docker run -it --rm \
        --network "$DOCKER_NETWORK" \
        --network-alias "$DOCKER_ALIAS-test" \
        $options \
        --ulimit "nofile=$ULIMIT_NUMBER:$ULIMIT_NUMBER" \
        -v "$LOCAL_STEEM_LOCATION":/steem \
        "$DOCKER_IMAGE" \
        /bin/bash
}

cmd_install_docker() {
    if command -v docker >/dev/null 2>&1; then
        echo "Docker is already installed."
        return
    fi
    require curl
    echo "Docker not found. Installing Docker..."
    curl -fsSL https://get.docker.com | sh
    echo "Docker installed successfully."
}

cmd_print() {
    echo "========================================="
    echo " Docker Configuration"
    echo "========================================="
    echo "DOCKER_NAME          = $DOCKER_NAME"
    echo "DOCKER_IMAGE         = $DOCKER_IMAGE"
    echo "LOCAL_STEEM_LOCATION = $LOCAL_STEEM_LOCATION"
    [ -d "$LOCAL_STEEM_LOCATION" ] || echo "Warning: $LOCAL_STEEM_LOCATION does not exist"
    echo "ULIMIT_NUMBER        = $ULIMIT_NUMBER"
    echo "SEED_PORT            = $SEED_PORT"
    echo "API_PORT             = $API_PORT"
    echo "DOCKER_EXTRA_ARGS    = $DOCKER_EXTRA_ARGS"
    echo "DOCKER_ARGS          = $DOCKER_ARGS"
    echo "STEEM_WS_PORT        = $STEEM_WS_PORT"
    echo "RESTART_POLICY       = $RESTART_POLICY"
    echo "DOCKER_NETWORK       = $DOCKER_NETWORK"
    echo "DOCKER_ALIAS         = $DOCKER_ALIAS"
    echo "========================================="
}

cmd_check_nodes() {
    require curl
    echo "RPC nodes:"
    grep -Eo '^https?://[^[:space:]]+' "$SCRIPT_DIR/steem-rpc-nodes.txt" \
        | sort -u | for_each_node check_rpc_node | sort -k 1,1r -k 2
    echo "Seed nodes:"
    sed -nE 's/^p2p-seed-node *= *([^[:space:]]+).*/\1/p' "$SCRIPT_DIR/steem-seed-nodes.txt" \
        | sort -u | for_each_node check_seed_node | sort -k 1,1r -k 2
}

cmd_version() {
    local commit
    commit="$(git -C "$SCRIPT_DIR" rev-parse --short HEAD 2>/dev/null)" || commit=""
    echo "simple-steem-docker $VERSION${commit:+ ($commit)}"
}

usage() {
    cat <<EOF
Usage: $0 <command>

Node:
  start                    Start the node
  stop                     Stop the node gracefully and remove its container
  restart                  Stop and start the node, for example to apply new settings
  kill                     Stop the node by force and remove its container
  status                   Show the state of the container
  health [url]             Show the head block. Fails if the node is not in sync
  logs [lines|all] [true]  Show the last 100 lines of the log and follow it, unless "true" is given
  wallet [options]         Open cli_wallet in the running container
  debug                    Open a shell in the running container
  test                     Open a shell in a new, temporary container

Docker:
  pull                     Download the newest version of the image. Use it with "restart"
  install_docker           Install Docker if it is missing
  container_logs [lines|all] [true]
                           Like "logs", but for the log files of all containers. Needs root

Other:
  print                    Show the current settings
  check_nodes              Check which of the listed public RPC and seed nodes answer
  version                  Show the version of this script
  help                     Show this help

Settings come from the environment or from $ENV_FILE. See README.md.
EOF
}

main() {
    local command="${1:-}"
    [ $# -eq 0 ] || shift
    case "$command" in
        start | stop | restart | kill | status | logs | wallet | debug | test | pull) require docker ;;
    esac
    case "$command" in
        start) cmd_start ;;
        stop) cmd_stop ;;
        restart) cmd_restart ;;
        kill) cmd_kill ;;
        status) cmd_status ;;
        health) cmd_health "$@" ;;
        logs) cmd_logs "$@" ;;
        wallet) cmd_wallet "$@" ;;
        debug) cmd_debug ;;
        test) cmd_test ;;
        pull) docker pull "$DOCKER_IMAGE" ;;
        install_docker) cmd_install_docker ;;
        container_logs) cmd_container_logs "$@" ;;
        print) cmd_print ;;
        check_nodes) cmd_check_nodes ;;
        version | --version) cmd_version ;;
        help | --help | -h) usage ;;
        *)
            [ -z "$command" ] || error "Unknown command: $command"
            usage
            exit 1
            ;;
    esac
}

main "$@"
