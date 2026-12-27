# Changelog

This tool is installed from its Git repository, so its versions are dates.

## 2026-12-26

### Upgrade notes

- All commands, defaults and exit codes stay the same, except for the errors that are fixed below.
- If you changed `run.sh`, for example the ports, `git pull` reports a conflict. Write down your changes,
  undo them with `git checkout run.sh`, and put them into the new `.env` file after the update.
- Exported values of `SEED_PORT`, `API_PORT` and `ULIMIT_NUMBER` now have an effect.
- Use an absolute path for `LOCAL_STEEM_LOCATION`. A name such as `data` is refused, because Docker used
  a volume of this name instead of the directory.
- The next `./run.sh restart` applies the changes to a running node.

### Fixed

- **`restart` notices wrong settings before it stops the node.** It used to stop and remove the node
  first. If the new container still does not run, for example because a port is in use, `restart` starts
  the old one again.
- `start` and `restart` watch the node for 10 seconds, and fail if `steemd` ends right after the start.
- `restart` finishes even if the SSH connection is lost while the node stops.
- **`stop` and `restart` work while `steemd` is still starting.** `steemd` missed the stop signal, so
  Docker waited for 10 minutes and then killed it, which can damage the chain database.
- `kill` also removes a container that is not running, instead of failing without a message.
- Other containers with a similar name, such as `steem-jussi-1`, are no longer mistaken for the node.
- `SEED_PORT`, `API_PORT` and `ULIMIT_NUMBER` can be set as environment variables, as the README said.
- `container_logs all` shows the whole files, not only the last 10 lines.
- `test` works while the node is running. It failed because the ports were in use.
- If the Docker daemon cannot be reached, the commands say so. They reported a missing container.
- `stop` and `kill` show the errors of Docker.
- The Jussi example uses the port on which Jussi listens, which is 9000.
- The node lists have no duplicates.

### Added

- A `.env` file for your settings, with [.env.example](.env.example) as a template.
- `health` shows the head block, and fails if the node is not in sync.
- `check_nodes` checks which of the listed RPC and seed nodes answer.
- `pull`, `version` and `help`.
- `wallet` passes options on to `cli_wallet`, for example to keep the wallet file.
- `DOCKER_EXTRA_ARGS` adds options to `docker run`, for example to limit the size of the log.
- `status` shows how often Docker restarted the node.
- A [Jussi example](examples/jussi) that is ready to run. It was a comment in `run.sh`.
- A [website](https://doctorlai.github.io/simple-steem-docker/) with the documentation.
- Tests, CI, and documentation for users and contributors.

### Changed

- Error messages go to the standard error output.

## 2026-05-01

- The node joins the Docker network `steem-net`, in which other containers reach it as `steemd`.

## 2026-01-19

- Added `RESTART_POLICY` and `container_logs`.
- `logs` can show the log without following it.

## 2025-12-23

- Added `wallet`.

## 2025-12-10

- Added `install_docker`.

## 2025-12-05

- Added `kill`, `test`, `debug`, `print` and `status`.
- `logs` accepts a number of lines, or `all`.

## 2025-01-19

- Added the list of RPC nodes.

## 2024-09-11

- First version, with `start`, `stop`, `restart` and `logs`. The list of seed nodes followed a day later.
