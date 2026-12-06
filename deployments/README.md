# Deployment records

| File | Network | Description |
|------|---------|-------------|
| [`31337.json`](31337.json) | Anvil (local) | Latest prototype deploy via `script/DeployLocal.s.sol` |

v1.1 deploys **PoolManager**, **AESFSmoothingModule**, then CREATE2-mined **AESFHook** (includes `aesfSmoothing` in JSON).

Regenerate local deploy:

```bash
anvil --block-time 1 &
forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
```