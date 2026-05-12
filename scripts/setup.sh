#!/usr/bin/env bash

source "$(dirname "${BASH_SOURCE[0]}")/variables.sh"

# Bitcoind
mkdir -p $ROOT_DIR/bitcoind/

# Tor
mkdir -p $ROOT_DIR/tor/data
chmod 700 $ROOT_DIR/tor/data
