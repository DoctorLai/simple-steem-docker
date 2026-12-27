# Contributing

Bug reports, ideas and pull requests are welcome. Please follow the
[Code of Conduct](CODE_OF_CONDUCT.md), and report security problems [privately](SECURITY.md).

## Setup

To run a node, you need only Bash and Docker. To work on the script, you also need:

- Node.js 22 or later. [.nvmrc](.nvmrc) has the recommended version for `nvm use`.
- `zip`, to build the release archive.
- [ShellCheck](https://www.shellcheck.net/). Without it, `npm run lint` uses its Docker image.

```bash
git clone https://github.com/doctorlai/simple-steem-docker.git
cd simple-steem-docker
npm ci
npm run check
```

## Commands

| Command                    | Purpose                                                                        |
| -------------------------- | ------------------------------------------------------------------------------ |
| `npm run check`            | Run everything below, except the integration tests. `npm run ci` is the same.  |
| `npm run format`           | Format all files with Prettier. `npm run format:check` only checks them.       |
| `npm run lint`             | Find problems in the shell scripts with ShellCheck.                            |
| `npm test`                 | Run the unit tests. They need no network and no Docker.                        |
| `npm run coverage`         | Run the unit tests, and fail if they cover less than 80% of `run.sh`.          |
| `npm run build`            | Create `dist/simple-steem-docker-<version>.zip` with all files for users.      |
| `npm run build:site`       | Build the website in `dist/site`.                                              |
| `npm run test:integration` | Test `run.sh` with the real Docker and `steemd`. This takes about two minutes. |

## Files

| Path                                          | Content                                                             |
| --------------------------------------------- | ------------------------------------------------------------------- |
| `run.sh`                                      | The whole tool.                                                     |
| `.env.example`                                | Template for the settings.                                          |
| `steem-rpc-nodes.txt`, `steem-seed-nodes.txt` | Public nodes.                                                       |
| `examples/`                                   | Other services that use the node.                                   |
| `test/*.bats`                                 | Unit tests, written with [Bats](https://bats-core.readthedocs.io/). |
| `test/fakes/`                                 | Programs that replace `docker` and `curl` in the unit tests.        |
| `test/integration/`                           | Integration tests.                                                  |
| `scripts/`                                    | Linting, coverage, the release archive and the website.             |
| `site/`                                       | Layout, page titles and ad settings of the website.                 |

Except for `check_nodes`, `run.sh` must work without any other file, because some people download only
the script.

The integration tests start their own node without peers. They do not touch a node that is running on
your computer.

## Website

The [website](https://doctorlai.github.io/simple-steem-docker/) shows `README.md`, `SUPPORT.md` and
`PRIVACY.md`. After a merge to `main`, it is published automatically. To see your changes, open
<http://localhost:8000> after these commands:

```bash
npm run build:site
python3 -m http.server --directory dist/site 8000
```

`site/config.json` has the title and description of each page. It also turns Google
AdSense on or off, and sets the client ID.

## Updating the node lists

1. Run `./run.sh check_nodes`. For seed nodes, you can also use this
   [online check](https://steemworld.org/seed-nodes-check).
2. Move nodes that do not answer for a longer time to the end of the list, and nodes that work again to
   the top. Update the dates in the comments.
3. Run `npm test`, which finds duplicates and typing errors.

## Pull requests

1. Create a branch from `main`.
2. Add a test for new or changed behavior.
3. Update the documentation. Add changes that users notice to [CHANGELOG.md](CHANGELOG.md). Set the
   version to the date: change `VERSION` in `run.sh`, and run, for example,
   `npm version --no-git-tag-version 2026.12.26`.
4. Run `npm run check` and open the pull request.

CI comments on the pull request with the test coverage. For pull requests from forks, the coverage is in
the summary of the CI run instead.
