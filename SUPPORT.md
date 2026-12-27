# Support

- For questions and ideas, use the
  [discussions](https://github.com/doctorlai/simple-steem-docker/discussions).
- If something does not work,
  [open an issue](https://github.com/doctorlai/simple-steem-docker/issues/new/choose).
- Report security problems [privately](SECURITY.md).

**Never post your private keys, your `config.ini` or your wallet file.**

## Common problems

### pull access denied for steem

The default image `steem:latest` exists only if you build it yourself. Set `DOCKER_IMAGE` to a
[prebuilt image](https://hub.docker.com/r/justyy/steem/tags), for example in `.env`:

```bash
DOCKER_IMAGE=justyy/steem:ubuntu24.04
```

### The local steem data directory does not exist

Create the directory, or set `LOCAL_STEEM_LOCATION` to the right one. `./run.sh print` shows the
directory in use. If you use `sudo`, write your settings to `.env`, because `sudo` drops exported
variables.

### permission denied while trying to connect to the docker API

Use `sudo ./run.sh`, or
[allow your user to use Docker](https://docs.docker.com/engine/install/linux-postinstall/).

### port is already allocated

Another program or container uses port 2001 or 8091. Stop it, or publish a different port of your
computer, for example with `API_PORT="-p 9091:8091"`.

### no space left on device

The disk is full, often because Docker keeps the whole log of the node. `./run.sh stop` deletes the log
together with the container. Then [limit its size](README.md#limit-the-size-of-the-log), and run
`./run.sh start`.

### The node does not answer, or the wallet shows "Underlying Transport Error"

The API may be off. [Turn it on](README.md#turn-on-the-api). If it is on, the node may still be
starting. `./run.sh logs` shows what it is doing.

### The node restarts again and again

`./run.sh status` shows how often Docker restarted the node, and `./run.sh logs` shows the reason. After
a crash, a power failure or `./run.sh kill`, it is often this message:

```text
Chainbase revision does not match head block num.
```

The chain database is damaged, but the blocks are still there. Let `steemd` build the database again:

1. Run `./run.sh stop`, and then `./run.sh test` to open a shell in a temporary container.
2. In this shell, run `steemd --data-dir=/steem --replay-blockchain`. For the whole blockchain, this
   takes many hours, so use `screen` or `tmux`.
3. When the log shows `Done reindexing`, press Ctrl+C. Wait until the shell is back, and type `exit`.
4. Run `./run.sh start`.

### The wallet is gone after a restart

By default, `cli_wallet` saves its file inside the container, and a restart creates a new container.
Usually, the old file is still on your computer. To find it, run:

```bash
sudo sh -c 'ls -l /var/lib/docker/volumes/*/_data/wallet.json'
```

Copy the file to the data directory, and open it with `./run.sh wallet -w /steem/wallet.json`. If you
always open your wallet like this, it stays in the data directory.

### health says that the node is behind

This is normal while a new node downloads the blockchain, or after the node was off for some time. Run
`./run.sh health` again later. If the number of the head block does not go up, look for errors with
`./run.sh logs`, and use other seed nodes. `./run.sh check_nodes` shows which ones answer.

### "docker-init": executable file not found

`run.sh` starts the node with `docker run --init`. This needs the program `docker-init`, which is part of
Docker. Some Linux distributions have it in a separate package, for example `tini`. If you cannot install
it, set `DOCKER_EXTRA_ARGS="--init=false"`. In this case, do not stop the node while it is starting.
