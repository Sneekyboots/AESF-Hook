# Environment template (copy into `.env` at repo root)

`.env` is gitignored. Forge loads it automatically.

```bash
# Local Anvil only (public dev key — never use on mainnet):
PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
SEPOLIA_RPC_URL=http://127.0.0.1:8545

# Sepolia testnet (your funded test wallet):
# PRIVATE_KEY with or without 0x prefix (make deploy-sepolia normalizes for Forge)
# PRIVATE_KEY=...
# SEPOLIA_RPC_URL=https://eth-sepolia.g.alchemy.com/v2/...
# ETHERSCAN_API_KEY=...

# Optional:
# MAINNET_RPC_URL=...
# POOL_MANAGER=0xE03A1074c86CFeDd5C142C4F04F1a1536e203543
```

Deployer address without revealing the key:

```bash
set -a && source .env && set +a
cast wallet address --private-key "$PRIVATE_KEY"
```