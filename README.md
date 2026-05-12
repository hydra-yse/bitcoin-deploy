# Bitcoin VPS Setup

> [Versione italiana](README-it.md)

A self-contained Bitcoin stack running entirely over Tor. All services communicate on an isolated Docker bridge network with fixed IPs; nothing is exposed to the host.

## Services

| Service | Image | Fixed IP | Role |
|---|---|---|---|
| `tor` | `dperson/torproxy` | `172.28.0.10` | Tor SOCKS proxy + hidden services |
| `bitcoind` | `lncm/bitcoind:v26.0` | `172.28.0.11` | Pruned Bitcoin full node |
| `btc-rpc-explorer` | built locally | `172.28.0.12` | Block explorer UI |

### tor

Runs a Tor SOCKS5 proxy (port 9050) and hosts two v3 onion hidden services:

- **Bitcoin P2P** — inbound connections on `.onion:8333` forwarded to `172.28.0.11:8333`
- **Explorer** — inbound connections on `.onion:80` forwarded to `172.28.0.12:8080`

Configuration is in `tor/torrc` (mounted read-only). Key material and `.onion` addresses persist in `tor/data/` on the host.

### bitcoind

A pruned node (≥550 MB retained). All outbound P2P traffic is routed through the Tor SOCKS proxy at `172.28.0.10:9050`. RPC is bound to all interfaces but restricted to the `172.28.0.0/24` subnet. Credentials are injected at startup from `.env` via command-line flags.

Mounts:
- `./bitcoind/data` → `/data/.bitcoin` (chain data)
- `./bitcoind/bitcoin.conf` → `/data/.bitcoin/bitcoin.conf`
- `./bitcoind/logs` → `/data/.bitcoin/logs`

### btc-rpc-explorer

Built locally from `explorer/btc-rpc-explorer/Dockerfile`. Connects to bitcoind over RPC at `172.28.0.11:8332`. Slow-device mode is enabled, which disables heavy queries (UTXO set summaries etc.) that would freeze the UI on a pruned or still-syncing node. Reachable only via the Tor hidden service.

## Network

All services share the `btc-net` bridge network (`172.28.0.0/24`) with static IP assignments. No ports are published to the host — the only external entry points are the two Tor hidden services.

## Directory layout

```
.
├── .env                          # RPC credentials (never commit)
├── docker-compose.yml
├── scripts/
│   ├── variables.sh              # Defines ROOT_DIR; sourced by other scripts
│   └── setup.sh                 # Creates required host directories
├── bitcoind/
│   ├── bitcoin.conf              # Static Bitcoin config
│   ├── data/                     # Chain data (created by setup.sh)
│   └── logs/                     # debug.log (created by setup.sh)
├── tor/
│   ├── torrc                     # Tor config with hidden service definitions
│   └── data/                     # Tor state + .onion key material (chmod 700)
│       ├── bitcoin/hostname      # Bitcoin P2P .onion address (after first start)
│       └── explorer/hostname     # Explorer .onion address (after first start)
└── explorer/
    └── btc-rpc-explorer/         # Explorer source, built by Docker
```

## Setup

**1. Configure credentials**

```sh
cp .env .env.local   # optional — edit .env directly
```

Edit `.env` and set a strong `BITCOIN_RPC_PASSWORD`.

**2. Create host directories**

```sh
bash scripts/setup.sh
```

This creates `bitcoind/data`, `bitcoind/logs`, and `tor/data` with `chmod 700` (required by Tor).

**3. Start the stack**

```sh
docker-compose up -d
```

Tor takes a minute or two to bootstrap. Bitcoin will begin syncing once Tor is ready.

**4. Read your .onion addresses**

```sh
cat tor/data/bitcoin/hostname    # Bitcoin P2P hidden service
cat tor/data/explorer/hostname   # Block explorer hidden service
```

These addresses are stable across restarts because the private keys persist in `tor/data/`.

## Credentials

`.env` is read by `bitcoind` and `btc-rpc-explorer` at startup:

```sh
BITCOIN_RPC_USER=
BITCOIN_RPC_PASSWORD=
BTCEXP_PASSWORD=
```

RPC credentials are passed to `bitcoind` as command-line arguments (not stored in `bitcoin.conf`) so they stay out of the config file on disk.

## Useful commands

```sh
# Follow Bitcoin logs
docker-compose logs -f bitcoind

# Check Tor bootstrap status
docker-compose logs tor

# Get Bitcoin sync progress
docker-compose exec bitcoind bitcoin-cli -rpcuser=$BITCOIN_RPC_USER \
  -rpcpassword=$BITCOIN_RPC_PASSWORD getblockchaininfo | grep verificationprogress

# Restart a single service
docker-compose restart bitcoind
```

## Notes

- The Tor data directory (`tor/data/`) must be owned and writable by the user the `dperson/torproxy` image runs as. If the container fails to start, try adding `TORUSER=root` to the `tor` service's environment in `docker-compose.yml`.
- The explorer connects to bitcoind directly over the internal network — it does not go through Tor.
- Because the node is pruned, the explorer cannot serve historical blocks before the pruning cutoff. Queries for old transactions will return not-found errors.
