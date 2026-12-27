# Simple Steem Docker

[![CI](https://github.com/doctorlai/simple-steem-docker/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/doctorlai/simple-steem-docker/actions/workflows/ci.yml)
[![Website](https://img.shields.io/website?url=https%3A%2F%2Fdoctorlai.github.io%2Fsimple-steem-docker%2F&label=website)](https://doctorlai.github.io/simple-steem-docker/)
[![Docker pulls](https://img.shields.io/docker/pulls/justyy/steem?label=justyy%2Fsteem%20pulls&logo=docker&logoColor=white)](https://hub.docker.com/r/justyy/steem)
[![License](https://img.shields.io/github/license/doctorlai/simple-steem-docker)](LICENSE)
[![Privacy: no telemetry](https://img.shields.io/badge/privacy-no_telemetry-blue)](PRIVACY.md)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen)](CONTRIBUTING.md)
[![Lint: ShellCheck](https://img.shields.io/badge/lint-ShellCheck-4EAA25?logo=gnubash&logoColor=white)](https://www.shellcheck.net/)
[![Code style: Prettier](https://img.shields.io/badge/code_style-Prettier-ff69b4?logo=prettier&logoColor=white)](https://prettier.io/)
[![Node.js for development](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fdoctorlai%2Fsimple-steem-docker%2Fmain%2Fpackage.json&query=%24.engines.node&label=Node.js%20%28development%29&logo=nodedotjs&logoColor=white&color=339933)](CONTRIBUTING.md)
[Ask DeepWiki](https://deepwiki.com/doctorlai/simple-steem-docker)

[Read the documentation on GitHub Pages](https://doctorlai.github.io/simple-steem-docker/).

<details>
<summary>Repository activity and languages</summary>

[![Last commit](https://img.shields.io/github/last-commit/doctorlai/simple-steem-docker)](https://github.com/doctorlai/simple-steem-docker/commits/main)
[![Commit activity](https://img.shields.io/github/commit-activity/m/doctorlai/simple-steem-docker)](https://github.com/doctorlai/simple-steem-docker/graphs/commit-activity)
[![Open issues](https://img.shields.io/github/issues/doctorlai/simple-steem-docker)](https://github.com/doctorlai/simple-steem-docker/issues)
[![Open pull requests](https://img.shields.io/github/issues-pr/doctorlai/simple-steem-docker)](https://github.com/doctorlai/simple-steem-docker/pulls)
[![Stars](https://img.shields.io/github/stars/doctorlai/simple-steem-docker?style=flat)](https://github.com/doctorlai/simple-steem-docker)
[![Forks](https://img.shields.io/github/forks/doctorlai/simple-steem-docker?style=flat)](https://github.com/doctorlai/simple-steem-docker/forks)
[![Watchers](https://img.shields.io/github/watchers/doctorlai/simple-steem-docker?style=flat)](https://github.com/doctorlai/simple-steem-docker)
[![Repository size](https://img.shields.io/github/repo-size/doctorlai/simple-steem-docker)](https://github.com/doctorlai/simple-steem-docker)
[![Top language](https://img.shields.io/github/languages/top/doctorlai/simple-steem-docker)](https://github.com/doctorlai/simple-steem-docker)
[![Shell](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fdoctorlai%2Fsimple-steem-docker%2Fbadges%2Fshell.json)](.github/workflows/badges.yml)

</details>

Runs a [Steem](https://steem.com) witness or RPC node in Docker with one Bash script.

- Checks your settings before it stops a running node, and goes back to the old container if the new one
  does not run.
- Stops `steemd` gracefully, which protects the chain database.
- Tells you whether the node is in sync, for you or for your monitoring.
- Keeps your settings in a file.
- Lets other containers, such as [Jussi](#jussi), use the node.
- Checks which public RPC and seed nodes answer.

You need Linux with Bash and Docker.

## Quick start

```bash
git clone https://github.com/doctorlai/simple-steem-docker.git
cd simple-steem-docker
./run.sh install_docker # only if you do not have Docker yet
cp .env.example .env    # then set the image and the data directory in .env
./run.sh start
./run.sh logs # Ctrl+C closes the log. The node keeps running
```

The data directory must exist. If it is empty, `steemd` creates a `config.ini` in it and downloads the
whole blockchain, which takes a long time and a lot of disk space. To produce blocks as a witness, set
`witness` and `private-key` in `config.ini`, and run `./run.sh restart`.

If only root may use Docker on your computer, put `sudo` in front of the commands.

## Commands

| Command                              | Description                                                                                                                                               |
| ------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `start`                              | Start the node, and check for 10 seconds that it keeps running. This replaces a stopped container of the same name.                                       |
| `stop`                               | Stop the node gracefully, which can take up to 10 minutes, and remove its container. The data stays.                                                      |
| `restart`                            | Stop and start the node, for example to apply new settings. If the new container does not run, the old one is started again.                              |
| `kill`                               | Stop the node by force and remove its container. This can [damage the chain database](SUPPORT.md#the-node-restarts-again-and-again), so try `stop` first. |
| `status`                             | Show the state of the container: ports, directories, restarts, memory, CPU and more.                                                                      |
| `health [url]`                       | Show the head block, and [whether the node is in sync](#monitor-the-node). Add a URL to check another node.                                               |
| `logs [lines\|all] [true]`           | Show the last 100 lines of the log, or as many as you want, and follow it. With `true`, do not follow it.                                                 |
| `wallet [options]`                   | Open `cli_wallet` in the running container. Read how to [keep your wallet](#keep-your-wallet).                                                            |
| `debug`                              | Open a shell in the running container.                                                                                                                    |
| `test`                               | Open a shell in a new, temporary container with the same image and data. It does not start `steemd`.                                                      |
| `pull`                               | Download the newest version of the image.                                                                                                                 |
| `install_docker`                     | Install Docker with its [official script](https://get.docker.com), if it is missing.                                                                      |
| `container_logs [lines\|all] [true]` | Like `logs`, but for the log files of all containers on this computer. Needs root.                                                                        |
| `print`                              | Show the current settings.                                                                                                                                |
| `check_nodes`                        | Check which of the [listed nodes](#node-lists) answer.                                                                                                    |
| `version`                            | Show the version of this script.                                                                                                                          |
| `help`                               | Show a short description of the commands.                                                                                                                 |

## Settings

Write your settings to a file called `.env` next to `run.sh`. [.env.example](.env.example) is a
template. You can also export them as environment variables, which win over the file, but `sudo` drops
them. After a change, run `./run.sh restart`.

| Setting                | Default                                         | Description                                                                                                                                                                            |
| ---------------------- | ----------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `DOCKER_IMAGE`         | `steem:latest`                                  | Image of the node, for example `justyy/steem:ubuntu24.04`. See [all prebuilt images](https://hub.docker.com/r/justyy/steem/tags). The default is for an image that you build yourself. |
| `LOCAL_STEEM_LOCATION` | `/root/steem-docker/data/witness_node_data_dir` | Absolute path of the data directory on your computer. In the container, it is `/steem`.                                                                                                |
| `DOCKER_NAME`          | `steem`                                         | Name of the container.                                                                                                                                                                 |
| `RESTART_POLICY`       | `unless-stopped`                                | When Docker starts the node again: `no`, `always`, `unless-stopped` or `on-failure[:max-retries]`.                                                                                     |
| `SEED_PORT`            | `-p 2001:2001`                                  | Published port for other Steem nodes. Leave it empty to publish none.                                                                                                                  |
| `API_PORT`             | `-p 8091:8091`                                  | Published port for the [API](#turn-on-the-api). Leave it empty to publish none.                                                                                                        |
| `STEEM_WS_PORT`        | `8090`                                          | WebSocket port in the container, which `wallet` uses.                                                                                                                                  |
| `DOCKER_NETWORK`       | `steem-net`                                     | Docker network of the node. It is created if it is missing.                                                                                                                            |
| `DOCKER_ALIAS`         | `steemd`                                        | Name under which other containers in this network can reach the node.                                                                                                                  |
| `ULIMIT_NUMBER`        | `999999`                                        | Maximum number of open files. Usually, you do not need to change it.                                                                                                                   |
| `DOCKER_EXTRA_ARGS`    |                                                 | More [options for `docker run`](https://docs.docker.com/reference/cli/docker/container/run/), separated by spaces.                                                                     |

## Tips

### Turn on the API

`wallet`, `health` and Jussi need the API of `steemd`. It is off in a new `config.ini`. To turn it on,
set these options in `config.ini`, and restart the node:

```ini
webserver-http-endpoint = 0.0.0.0:8091
webserver-ws-endpoint = 0.0.0.0:8090
```

By default, other computers can use the API, too. Docker opens its ports
[even if a firewall such as ufw blocks them](https://docs.docker.com/engine/network/packet-filtering-firewalls/#docker-and-ufw).
If only your own computer needs the API, set `API_PORT="-p 127.0.0.1:8091:8091"`.

### Monitor the node

`health` succeeds only if the node answers and its head block is at most 60 seconds old. Otherwise,
its exit code is 1. For example, with these lines in your crontab, cron sends you an email with the
reason if there is a problem:

```cron
MAILTO=you@example.com
*/5 * * * * out=$(/root/simple-steem-docker/run.sh health 2>&1) || echo "$out"
```

### Keep your wallet

By default, `cli_wallet` saves its file inside the container, so it is gone after a `stop` or `restart`.
To keep it, save it in the data directory:

```bash
./run.sh wallet -w /steem/wallet.json
```

Close the wallet with Ctrl+D.

### Update the node

```bash
./run.sh pull
./run.sh restart
docker image prune # deletes the old versions of all images that are not in use
```

### Limit the size of the log

By default, Docker keeps the whole log of the node. To keep at most 300 MB, add this to `.env`:

```bash
DOCKER_EXTRA_ARGS="--log-opt max-size=100m --log-opt max-file=3"
```

## Jussi

[examples/jussi](examples/jussi) runs [Jussi](https://github.com/steemit/jussi), a caching proxy for the
API, together with Redis. [Turn on the API](#turn-on-the-api) and start the node first. Then run:

```bash
cd examples/jussi
docker compose up -d
```

Jussi now answers on port 8080. To test it:

```bash
curl -s http://localhost:8080 \
  --data '{"jsonrpc":"2.0","method":"condenser_api.get_dynamic_global_properties","params":[],"id":1}'
```

Jussi finds the node as `http://steemd:8091`, because both are in the Docker network `steem-net`. To let
another running container use the node, add it to this network:

```bash
docker network connect steem-net <container>
```

## Node lists

- [steem-rpc-nodes.txt](steem-rpc-nodes.txt) has public RPC nodes.
- [steem-seed-nodes.txt](steem-seed-nodes.txt) has seed nodes, written as lines for `config.ini`.

Public nodes come and go. `./run.sh check_nodes` shows which ones answer right now.

## More

- [Common problems](SUPPORT.md), and where to ask questions
- [Changelog](CHANGELOG.md)
- [How to contribute](CONTRIBUTING.md)
- [Security](SECURITY.md) and [privacy](PRIVACY.md)

Related projects: [SteemWitnessAutoSwitch](https://github.com/DoctorLai/SteemWitnessAutoSwitch) switches
to a backup node if your witness misses blocks, [steem-load-balancer](https://github.com/DoctorLai/steem-load-balancer)
combines several RPC nodes, and [awesome-steem](https://github.com/DoctorLai/awesome-steem) lists more tools.

By the Steem witness [@justyy](https://steemit.com/@justyy). Thanks to @ety001 for the
[original guide](https://steemit.com/witness/@ety001/how-to-deploy-a-steem-witness-node-by-docker).
Licensed under the [MIT License](LICENSE).
