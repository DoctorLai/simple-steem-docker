#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031 # each test runs in its own process

load helper

# Prints the value of a setting as run.sh sees it.
setting() {
    ./run.sh print | sed -n "s/^$1  *= //p"
}

@test "exported variables change the settings" {
    export DOCKER_NAME=node2 ULIMIT_NUMBER=1024 API_PORT="-p 9091:8091"
    [ "$(setting DOCKER_NAME)" = "node2" ]
    [ "$(setting ULIMIT_NUMBER)" = "1024" ]
    [ "$(setting DOCKER_ARGS)" = "-p 2001:2001 -p 9091:8091" ]
}

@test ".env supports comments, quotes, export and Windows line endings" {
    printf '%s\n' '# comment' '' '  export DOCKER_NAME="node2"  # comment' "DOCKER_ALIAS='alias2'" \
        $'DOCKER_NETWORK=net2\r' 'DOCKER_EXTRA_ARGS="--label a=b #1" # comment' \
        'SEED_PORT= -p 2002:2001 # comment' 'API_PORT= # none' "ULIMIT_NUMBER= '1024'" >.env
    printf 'DOCKER_IMAGE=a/b:c' >>.env # no newline at the end of the file
    run --separate-stderr ./run.sh print
    # shellcheck disable=SC2154 # set by run
    [ "$stderr" = "" ]
    [ "$(setting DOCKER_NAME)" = "node2" ]
    [ "$(setting DOCKER_ALIAS)" = "alias2" ]
    [ "$(setting DOCKER_NETWORK)" = "net2" ]
    [ "$(setting DOCKER_EXTRA_ARGS)" = "--label a=b #1" ]
    [ "$(setting SEED_PORT)" = "-p 2002:2001" ]
    [ "$(setting API_PORT)" = "" ]
    [ "$(setting ULIMIT_NUMBER)" = "1024" ]
    [ "$(setting DOCKER_IMAGE)" = "a/b:c" ]
}

@test "exported variables win over .env" {
    printf 'DOCKER_NAME=from-file\nAPI_PORT="-p 8091:8091"\n' >.env
    [ "$(DOCKER_NAME=exported setting DOCKER_NAME)" = "exported" ]
    [ "$(API_PORT="" setting API_PORT)" = "" ]
}

@test "the last value in .env counts" {
    printf 'DOCKER_NAME=first\nDOCKER_NAME=second\nDOCKER_NAME=third\n' >.env
    [ "$(setting DOCKER_NAME)" = "third" ]
    [ "$(DOCKER_NAME=exported setting DOCKER_NAME)" = "exported" ]
}

@test ".env is not executed" {
    # shellcheck disable=SC2016 # the text must stay as it is
    echo 'DOCKER_NAME=$(touch executed)' >.env
    # shellcheck disable=SC2016
    [ "$(setting DOCKER_NAME)" = '$(touch executed)' ]
    [ ! -e executed ]
}

@test "mistakes in .env are reported" {
    printf 'DOCKER_NAME=node2\nDOCKER_IMGE=typo\nDOCKER_ALIAS = spaces\n' >.env
    run --separate-stderr ./run.sh print
    [ "$status" -eq 0 ]
    [ "${#stderr_lines[@]}" -eq 2 ]
    [[ "${stderr_lines[0]}" == "Warning: line 2 of "* ]]
    [[ "${stderr_lines[1]}" == "Warning: line 3 of "* ]]
}

@test "unclear values in .env stop the script" {
    for value in '# none' '"unbalanced' '"a" b' "'a' b"; do
        printf 'DOCKER_NAME=%s\n' "$value" >.env
        run ./run.sh print
        echo "$value: $output"
        [ "$status" -eq 1 ]
        [ "$output" = "Error: line 1 of $PWD/.env has a misplaced quote or comment." ]
    done
}

@test ".env is found through a symbolic link" {
    echo 'DOCKER_NAME=node2' >.env
    mkdir bin
    ln -s "$PWD/run.sh" bin/steem
    cd bin
    [[ "$(./steem print)" == *"DOCKER_NAME          = node2"* ]]
}

@test "incomplete ports are completed" {
    export SEED_PORT="2002" API_PORT="127.0.0.1:9091:8091"
    [ "$(setting DOCKER_ARGS)" = "-p 2002:2001 -p 127.0.0.1:9091:8091" ]
    export SEED_PORT="2002:2001" API_PORT="9091"
    [ "$(setting DOCKER_ARGS)" = "-p 2002:2001 -p 9091:8091" ]
}

@test "the name of a directory is not mistaken for a volume" {
    LOCAL_STEEM_LOCATION=data run ./run.sh start
    [ "$status" -eq 1 ]
    [ "$output" = "LOCAL_STEEM_LOCATION must be an absolute path, but it is: data" ]
    LOCAL_STEEM_LOCATION=./data run ./run.sh start
    [ "$status" -eq 0 ]
}

@test ".env.example shows every setting with its default value" {
    unset LOCAL_STEEM_LOCATION
    ./run.sh print >defaults
    # Uncomment the settings, but leave out the image, which differs from the default on purpose.
    sed -nE 's/^#([A-Z_]+=)/\1/p' "$REPO/.env.example" >.env
    diff defaults <(./run.sh print)
    { cut -d= -f1 .env && echo DOCKER_IMAGE && echo DOCKER_ARGS; } | sort >documented
    diff documented <(sed -nE 's/^([A-Z_]+) .*/\1/p' defaults | sort)
}
