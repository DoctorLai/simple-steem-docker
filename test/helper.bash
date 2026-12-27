# Loaded by the unit tests. Each test runs a copy of run.sh in an empty directory, so that the .env file
# and the exported settings of the developer have no effect.

bats_require_minimum_version 1.5.0

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    export FAKE="$BATS_TEST_TMPDIR/fake"
    mkdir -p "$FAKE/containers"
    echo steem:latest >"$FAKE/images"
    : >"$FAKE/calls"
    PATH="$REPO/test/fakes:$PATH"

    unset DOCKER_NAME DOCKER_IMAGE RESTART_POLICY STEEM_WS_PORT SEED_PORT API_PORT
    unset DOCKER_NETWORK DOCKER_ALIAS ULIMIT_NUMBER DOCKER_EXTRA_ARGS
    export LOCAL_STEEM_LOCATION="$BATS_TEST_TMPDIR/data"
    mkdir "$LOCAL_STEEM_LOCATION"

    cp "$REPO/run.sh" "$BATS_TEST_TMPDIR/"
    cd "$BATS_TEST_TMPDIR" || return
}

# Creates a container, for example: given_container steem running
given_container() {
    echo "$2" >"$FAKE/containers/$1"
}

container_state() {
    cat "$FAKE/containers/$1"
}

# Fails unless Docker was called with exactly these arguments.
assert_docker() {
    if ! grep -Fxq -- "$*" "$FAKE/calls"; then
        printf 'Expected: %s\nCalls:\n' "$*"
        cat "$FAKE/calls"
        return 1
    fi
}

# Fails if a call of Docker started with these arguments.
refute_docker() {
    if grep -q -- "^$*" "$FAKE/calls"; then
        printf 'Not expected: %s\nCalls:\n' "$*"
        cat "$FAKE/calls"
        return 1
    fi
}
