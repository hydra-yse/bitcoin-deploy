# Bitcoin VPS Setup

> Versione italiana — [English version](README.md)

Uno stack Bitcoin autonomo che opera interamente attraverso Tor. Tutti i servizi comunicano su una rete bridge Docker isolata con IP fissi; nessuna porta è esposta all'host.

## Servizi

| Servizio | Immagine | IP fisso | Ruolo |
|---|---|---|---|
| `tor` | `dperson/torproxy` | `172.28.0.10` | Proxy SOCKS Tor + hidden services |
| `bitcoind` | `lncm/bitcoind:v26.0` | `172.28.0.11` | Nodo Bitcoin completo (potato) |
| `btc-rpc-explorer` | compilato localmente | `172.28.0.12` | Interfaccia block explorer |

### tor

Esegue un proxy SOCKS5 Tor (porta 9050) e ospita due hidden service onion v3:

- **Bitcoin P2P** — connessioni in entrata su `.onion:8333` inoltrate a `172.28.0.11:8333`
- **Explorer** — connessioni in entrata su `.onion:80` inoltrate a `172.28.0.12:8080`

La configurazione si trova in `tor/torrc` (montato in sola lettura). Il materiale crittografico e gli indirizzi `.onion` vengono mantenuti in `tor/data/` sull'host.

### bitcoind

Utilizza un nodo prunato (≥550 MB conservati). Tutto il traffico P2P in uscita viene instradato attraverso il proxy SOCKS Tor a `172.28.0.10:9050`. L'RPC è vincolato a tutte le interfacce ma limitato alla sottorete `172.28.0.0/24`. Le credenziali vengono iniettate all'avvio da `.env` tramite flag da riga di comando.

Volumi montati:
- `./bitcoind/data` → `/data/.bitcoin` (dati della catena)
- `./bitcoind/bitcoin.conf` → `/data/.bitcoin/bitcoin.conf`
- `./bitcoind/logs` → `/data/.bitcoin/logs`

### btc-rpc-explorer

Compilato localmente da `explorer/btc-rpc-explorer/Dockerfile`. Si connette a bitcoind via RPC a `172.28.0.11:8332`. La modalità slow-device è attiva: disabilita le query pesanti (riassunti degli UTXO ecc.) che bloccherebbero l'interfaccia su un nodo prunato o ancora in sincronizzazione. Raggiungibile solo tramite il hidden service Tor.

## Rete

Tutti i servizi condividono la rete bridge `btc-net` (`172.28.0.0/24`) con IP statici. Nessuna porta è pubblicata sull'host — gli unici punti di accesso esterni sono i due hidden service Tor.

## Struttura delle directory

```
.
├── .env                          # Credenziali RPC (non committare mai)
├── docker-compose.yml
├── scripts/
│   ├── variables.sh              # Definisce ROOT_DIR; importato dagli altri script
│   └── setup.sh                 # Crea le directory necessarie sull'host
├── bitcoind/
│   ├── bitcoin.conf              # Configurazione statica di Bitcoin
│   ├── data/                     # Dati della catena (creata da setup.sh)
│   └── logs/                     # debug.log (creata da setup.sh)
├── tor/
│   ├── torrc                     # Configurazione Tor con le definizioni dei hidden service
│   └── data/                     # Stato Tor + materiale crittografico .onion (chmod 700)
│       ├── bitcoin/hostname      # Indirizzo .onion P2P Bitcoin (dopo il primo avvio)
│       └── explorer/hostname     # Indirizzo .onion dell'explorer (dopo il primo avvio)
└── explorer/
    └── btc-rpc-explorer/         # Sorgente dell'explorer, compilato da Docker
```

## Installazione

**1. Configurare le credenziali**

```sh
cp .env .env.local   # opzionale — modifica direttamente .env
```

Modifica `.env` e imposta un `BITCOIN_RPC_PASSWORD` sicuro.

**2. Creare le directory sull'host**

```sh
bash scripts/setup.sh
```

Crea `bitcoind/data`, `bitcoind/logs` e `tor/data` con `chmod 700` (richiesto da Tor).

**3. Avviare lo stack**

```sh
docker-compose up -d
```

Tor impiega uno o due minuti per il bootstrap. Bitcoin inizierà la sincronizzazione non appena Tor è pronto.

**4. Leggere gli indirizzi .onion**

```sh
cat tor/data/bitcoin/hostname    # Hidden service P2P Bitcoin
cat tor/data/explorer/hostname   # Hidden service block explorer
```

Questi indirizzi rimangono stabili tra i riavvii perché le chiavi private persistono in `tor/data/`.

## Credenziali

`.env` viene letto da `bitcoind` e `btc-rpc-explorer` all'avvio:

```sh
BITCOIN_RPC_USER=
BITCOIN_RPC_PASSWORD=
BTCEXP_PASSWORD=
```

Le credenziali RPC vengono passate a `bitcoind` come argomenti da riga di comando (non memorizzate in `bitcoin.conf`) in modo da non comparire nel file di configurazione su disco.

## Comandi utili

```sh
# Seguire i log di Bitcoin
docker-compose logs -f bitcoind

# Verificare lo stato del bootstrap di Tor
docker-compose logs tor

# Ottenere il progresso di sincronizzazione di Bitcoin
docker-compose exec bitcoind bitcoin-cli -rpcuser=$BITCOIN_RPC_USER \
  -rpcpassword=$BITCOIN_RPC_PASSWORD getblockchaininfo | grep verificationprogress

# Riavviare un singolo servizio
docker-compose restart bitcoind
```

## Note

- La directory dei dati di Tor (`tor/data/`) deve essere di proprietà e scrivibile dall'utente con cui viene eseguita l'immagine `dperson/torproxy`. Se il container non si avvia, prova ad aggiungere `TORUSER=root` all'environment del servizio `tor` in `docker-compose.yml`.
- L'explorer si connette a bitcoind direttamente sulla rete interna — non passa per Tor.
- Poiché il nodo è prunato, l'explorer non può servire blocchi antecedenti al limite. Le query su transazioni vecchie restituiranno errori di tipo not-found.
