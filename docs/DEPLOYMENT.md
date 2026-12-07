# Deploying AESF-H (Uniswap v4)

This follows the same flow as the **Uniswap Hook Incubator / Atrium** lessons on [testing](https://atrium.academy) and deploying hooks: unit tests locally with mined or `deployCodeTo` addresses, then **CREATE2 mining** with the canonical deployer for real networks.

## Prerequisites

- [Foundry](https://book.getfoundry.sh/)
- RPC URL for target chain (e.g. Sepolia)
- Deployer account with ETH for gas
- Submodules initialized (`lib/v4-hooks-public`)

## PoolManager addresses

From [Uniswap v4 deployments](https://docs.uniswap.org/contracts/v4/deployments) (also in [`script/ChainConfig.sol`](../script/ChainConfig.sol)):

| Chain | Chain ID | PoolManager |
|-------|----------|-------------|
| Ethereum | `1` | `0x000000000004444c5dc75cB358380D2e3dE08A90` |
| Sepolia | `11155111` | `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543` |

Hook permission bits must match `HookFlags.aesf()` — validated in the constructor via `Hooks.validateHookPermissions`.

## Local (Anvil)

```bash
anvil --block-time 1 &
forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
```

Writes `deployments/31337.json`.

## Sepolia / mainnet (existing PoolManager)

**Preflight** (RPC + key + faucet balance — does not deploy):

```bash
make sepolia-preflight
```

`.env` requirements:

- `SEPOLIA_RPC_URL` — must return chain id **11155111**
- `PRIVATE_KEY` — **64 hex digits** after `0x` (32-byte key). Placeholders like `0xab...` or mnemonics will fail `forge script`.

Create a **new** test wallet, fund from a [Sepolia faucet](https://sepoliafaucet.com/), then:

```bash
make dry-run-sepolia    # simulate mining + deploy, no gas spent
make deploy-sepolia       # broadcast (writes deployments/11155111.json)
```

Or manually:

```bash
source .env
forge script script/DeployAESF.s.sol \
  --rpc-url "$SEPOLIA_RPC_URL" \
  --chain-id 11155111 \
  --broadcast \
  --slow
```

`POOL_MANAGER` is optional — defaults to Sepolia `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543` via `ChainConfig`.

Record is written to `deployments/<chainId>.json` (`aesfHook`, `aesfSmoothing`, `hookSalt`).

Optional Etherscan verification (set explorer API key in `foundry.toml`):

```bash
forge script script/DeployAESF.s.sol --rpc-url "$SEPOLIA_RPC_URL" --broadcast --verify
```

## Offline results vs a live pool

| What you ran | What it exercises |
|--------------|-------------------|
| `make provable` / `make research` / `python3 tools/backtest/run_backtest.py` | **Off-chain** fee math and tick-path sims. Writes JSON under `docs/` — **not** swaps on a deployed pool. |
| `forge test` (e.g. `AESFHookTest`, `AESFHookFeeAlignmentTest`) | **On-chain** `PoolManager` in Foundry: init pool, add liquidity, real swaps, `getFee` vs swap fee in the same block. |
| `DeployLocal` + broadcast | Deploys contracts to **Anvil** only; does **not** create a pool or run swaps until you init one (see below). |

Terminal noise is normal: scripts **print JSON to stdout** and also write files (`scenario_study`, `run_backtest`). `impulse_lag.py` only updates `docs/research/impulse_lag.json` (redirected); the backtest-shaped JSON at the **end** of your command is from `run_backtest.py`, not from impulse lag.

**`docs/research/impulse_lag.json`** should contain `"hypothesis": "H2_lag"` and a `series` array — not the same shape as `backtest_results.json`.

There is **no** Python step that attaches to Sepolia or replays mainnet ticks yet (`docs/RESEARCH.md` lists fork replay as optional).

## After deploy (live / test live pool)

1. **Initialize a pool** with `key.hooks = AESFHook`, `key.fee = LPFeeLibrary.DYNAMIC_FEE_FLAG`, and your tick spacing.
2. **Add liquidity** (mint tokens / approve `PositionManager` or test routers — same as v4 incubator labs).
3. **Quote** swaps with `AESFHook.getFee(poolKey)` before routing.
4. **Execute swaps** via your v4 router; fees come from the hook on-chain (see `test/AESFHook.FeeAlignment.t.sol`).
5. **Monitor** `getPoolSnapshot` for skew, pressure, and smoothing reserves.
6. **Call** permissionless `dripToLps(poolKey)` during quiet periods (keepers or bots).

**Anvil “test live” workflow**

```bash
anvil --block-time 1 &
make deploy-local                    # deployments/31337.json
forge test --match-contract AESFHook # sanity: full pool lifecycle in tests
# Pool init + swaps on your Anvil addresses: use a forge script or cast +
# PositionManager.initialize — mirror test/AESFHook.t.sol setUp (Deployers).
```

**Sepolia test live pool**

```bash
source .env                          # SEPOLIA_RPC_URL + funded test PRIVATE_KEY
forge script script/DeployAESF.s.sol --rpc-url "$SEPOLIA_RPC_URL" --chain-id 11155111 --broadcast --slow
# Then init one dynamic-fee pool on the canonical Sepolia PoolManager (see table above).
```

**Smoke / “does it work?” (not profit)**

```bash
make sepolia-smoke-fork   # fork Sepolia + deployed hook; writes docs/sepolia_smoke_results.json
make sepolia-smoke-live   # broadcast test-token pool + swaps; docs/sepolia_live_smoke.json
```

Reports compare **fee pips** (toxic vs rebalance vs flat 800 base). That is **not** LP profit or proof you earn money—only that the hook charges directionally on-chain.

## Incubator-style script (same as lesson)

`script/DeployAESF.s.sol` uses `vm.envUint("PRIVATE_KEY")`, `vm.startBroadcast` / `stopBroadcast`, and **HookMiner** (not a raw `new Hook()`).

**Dry-run** (no gas):

```bash
source .env   # or rely on Forge auto-loading .env
forge script script/DeployAESF.s.sol \
  --rpc-url "$SEPOLIA_RPC_URL" \
  --chain-id 11155111
```

**Broadcast + verify**:

```bash
forge script script/DeployAESF.s.sol \
  --rpc-url "$SEPOLIA_RPC_URL" \
  --chain-id 11155111 \
  --broadcast \
  --verify \
  --slow
```

See [`.env.example`](../.env.example). **Never commit `.env`.**

### Which private key?

- Forge reads **`PRIVATE_KEY` from your `.env`** — we do not log or store it in the repo.
- Show the deployer **address only** (safe):  
  `cast wallet address --private-key $PRIVATE_KEY`
- **Local Anvil:** default first account in `.env.example` (public test key).
- **Sepolia:** create a **new** wallet, fund with Sepolia ETH, export key once into `.env`.
- **Mainnet:** only after audit; same pattern with `MAINNET_RPC_URL` and `--chain-id 1`.

## Testing before broadcast

```bash
make provable                             # tests + parity + scenarios → manifest
forge test --gas-report                   # hot-path gas (Incubator pattern)
```

Fast local hook deploy in tests uses `DeployAESF.deployHookFast` (`vm.deployCodeTo`); production uses `HookMiner` + CREATE2 deployer `0x4e59b44847b379578588920cA78FbF26c0B4956C`.

## Security notes (pre-audit)

- Hook **`owner`** can change `PoolConfig` per pool — use a multisig on public networks.
- Smoothing escrow uses `poolManager.take` + hook delta; review accounting before mainnet TVL.
- Not audited; treat as research / incubator-grade until reviewed.