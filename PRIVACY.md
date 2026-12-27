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

## The website

The [website](https://doctorlai.github.io/simple-steem-docker/) is hosted on GitHub Pages. GitHub logs
the IP addresses of visitors, as described in the
[GitHub Privacy Statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).

The website uses two Google services. They receive your IP address, information about your browser, and
the address of the page:

- **Google Analytics** uses cookies to count visits. To opt out, install the
  [Google Analytics opt-out add-on](https://tools.google.com/dlpage/gaoptout).
- **Google AdSense** shows ads. Third-party vendors, including Google, use cookies to show ads based on
  your earlier visits to this and other websites. Google's advertising cookies let Google and its
  partners show ads based on these visits. To opt out of personalized ads, visit
  [Google Ads Settings](https://adssettings.google.com/). To opt out of cookies from other vendors, visit
  [aboutads.info](https://www.aboutads.info/choices/).

Google explains
[how it uses information from sites that use its services](https://policies.google.com/technologies/partner-sites).
You can also block or delete cookies in your browser. The website works without them.
