# Deployment records

| File | Network | Description |
|------|---------|-------------|
| [`31337.json`](31337.json) | Anvil (local) | Latest prototype deploy via `script/DeployLocal.s.sol` |
| [`11155111.json`](11155111.json) | Sepolia | AESFHook + smoothing via `script/DeployAESF.s.sol` |
| [`11155111_smoke_pool.json`](11155111_smoke_pool.json) | Sepolia | Demo pool from `make sepolia-smoke-live` |

Sepolia narrative: [`../docs/LIVE_SEPOLIA.md`](../docs/LIVE_SEPOLIA.md).

Human-readable summary: [`../docs/RESULTS.md`](../docs/RESULTS.md).

v1.1 deploys **PoolManager**, **AESFSmoothingModule**, then CREATE2-mined **AESFHook** (includes `aesfSmoothing` in JSON).

Regenerate local deploy:

```bash
anvil --block-time 1 &
forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
```