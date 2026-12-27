# Security

## Reporting a vulnerability

Please do not open a public issue. Use
[private vulnerability reporting](https://github.com/doctorlai/simple-steem-docker/security/advisories/new)
instead, and describe the problem and how to reproduce it.

Only the latest version on the `main` branch gets security fixes. Please report problems of `steemd`
itself to the [Steem project](https://github.com/steemit/steem).

## Protecting your node

- **Private keys:** the `config.ini` of a witness contains its private signing key. The data directory
  can also contain your wallet. Make sure that only you can read them, and never post them. Git ignores
  both files if they are in this directory.
- **API:** by default, other computers can use the API on port 8091, even if a firewall such as ufw
  blocks it. If only your own computer needs the API, set `API_PORT="-p 127.0.0.1:8091:8091"`. If only
  other containers need it, set `API_PORT=""`.
- **Images:** a Docker image can contain anything. Only set `DOCKER_IMAGE` to an image that you trust.
- **Docker:** a user who may use Docker has the same power as root. Give this right only to people you
  trust.
- **`install_docker`:** this command downloads the official script from <https://get.docker.com> and runs
  it as root. If you do not want this, install Docker with your package manager.

`run.sh` never executes the `.env` file. It only reads the settings that it knows.
