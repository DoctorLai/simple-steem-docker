# Privacy

`run.sh` has no telemetry and does not collect anything. On your computer, it creates the Docker
container, network and image of your node, and Docker creates a volume for each container. The volume can
[contain your wallet file](SUPPORT.md#the-wallet-is-gone-after-a-restart), and is not deleted with the
container.

Some commands connect to other servers, which can see your IP address:

- `pull` downloads the image from its registry, for example Docker Hub. `start` and `restart` do the
  same if the image is missing.
- `install_docker` downloads Docker from docker.com.
- `check_nodes` connects to the nodes in [steem-rpc-nodes.txt](steem-rpc-nodes.txt) and
  [steem-seed-nodes.txt](steem-seed-nodes.txt), and `health <url>` connects to the node that you enter.

A running node connects to many other Steem nodes. They can see its IP address, and so can everyone who
looks for the nodes of the network.

The badges in the README are images from GitHub and [Shields.io](https://shields.io/). Both can see the
IP address of whoever loads the images.
