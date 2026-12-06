# Phase C & D — smoothing reserve, backtest, demo

## Phase C — smoothing reserve (EvenFlow-inspired)

### Goal

When flow is **toxic** (worsens inventory skew) and the **combined signal** is hot, skim a configurable fraction of the **excess fee notional** from the swap’s **unspecified token leg** into a **reserve**. When the pool is **quiet**, **drip** reserves to LPs via `PoolManager.donate`.

### Architecture (v1.1)

To stay under the Solidity stack limit without `via_ir` (which breaks v4 test linking in this tree), smoothing state and token flows live in a **sibling contract**:

| Contract | Responsibility |
|----------|----------------|
| [`AESFHook.sol`](../src/AESFHook.sol) | EMA, pressure, fee cache, `beforeSwap` fee override, calls smoothing after dynamics update |
| [`AESFSmoothingModule.sol`](../src/AESFSmoothingModule.sol) | `reserve0` / `reserve1`, `poolManager.take`, `SmoothingSettle.donate`, events |

Deploy order:

1. `AESFSmoothingModule(poolManager)` — deployer stored as `deployer`.
2. CREATE2-mine + deploy `AESFHook(poolManager, smoothing)` — constructor calls `smoothing.wireHook(address(this))`.
3. Initialize pools with **new** hook address (permission bits changed).

Tests/scripts: [`test/DeployAESF.sol`](../test/DeployAESF.sol), [`script/DeployLocal.s.sol`](../script/DeployLocal.s.sol).

### Mechanism

| Step | Where | What happens |
|------|--------|----------------|
| 1 | `beforeSwap` | Compute directional fee; store `lastSwapFeeE6` + direction. |
| 2 | `afterSwap` (`AESFHook`) | Update EMA / block pressure. |
| 3 | `afterSwap` (`SmoothingModule`) | If premium + signal ≥ `escrowSignalBps`, `take` escrow from unspecified output; credit reserves. |
| 4 | `dripToLps` (permissionless on hook) | If quiet + interval elapsed, settle module balance and `donate` capped amounts. |

Escrow only runs when **`lastSwapFeeE6 > baseFeeE6`** (premium leg in `beforeSwap`), skew **worsens** on that swap, and combined signal exceeds `escrowSignalBps`. First swap off a balanced pool often has fee = base → no skim until skew builds.

### Config fields (`PoolConfig`)

| Field | Default | Meaning |
|-------|---------|---------|
| `escrowFractionBps` | `3000` | Share of excess-fee notional skimmed (30%). `0` disables smoothing. |
| `escrowSignalBps` | `4000` | Min combined signal to skim. |
| `quietSignalBps` | `2500` | Max combined signal to allow drip. |
| `dripIntervalBlocks` | `20` | Min blocks between drips. |
| `maxDripPerToken` | `1e15` | Cap per drip per token. |

### Hook permission change

Phase C enables **`afterSwapReturnDelta`** (`poolManager.take` + positive hook delta), so the hook address must be **re-mined** with:

`BEFORE_SWAP | AFTER_SWAP | AFTER_INITIALIZE | AFTER_SWAP_RETURNS_DELTA`

Use `AESFHook.hookFlags()` or `HookFlags.aesf()` in tests/scripts.

### Events (emitted from smoothing module, declared on `IAESFHook`)

- `SmoothingEscrowed(poolId, currency, amount)`
- `SmoothingDripped(poolId, amount0, amount1)`

### Tests (Phase C)

| Test | What it proves |
|------|----------------|
| `SmoothingReserve.t.sol` | Pure `escrowTake` / `shouldDrip` math |
| `AESFHook.t.sol` | Module wired (`smoothing.hook == hook`), snapshot reserves, `dripToLps` no-op when empty |
| Manual Anvil | Premium swap sequence → `getPoolSnapshot` reserves > 0 (pool liquidity / price limits affect size) |

Full **swap-path escrow E2E** is intentionally not asserted in CI: small test pools hit sqrt price limits before a reliable second premium leg. Math + module wiring are covered above.

### Limitations (v1)

- Escrow is approximated from **output leg × excess fee ratio**, not an exact LP-fee split inside the pool.
- Drip uses `donate` to **all LPs**, not only in-range positions.
- Module must **settle ERC20** into `PoolManager` before `donate`.
- Not audited; production needs review of `take`/delta accounting and MEV on `dripToLps`.

---

## Phase D — proof & demo

### D1 — Foundry backtest (`test/BacktestSimulation.t.sol`)

**Sustained toxic** tick path (monotone skew + premium direction). Compares sum of **AESF** fees vs **flat base** fee.

```bash
forge test --match-contract BacktestSimulation -vv
```

### D2 — Python backtest (`tools/backtest/run_backtest.py`)

Mirrors fee + EMA + pressure in Python (stdlib only). Alternating toxic/rebalance legs; reports average fees per leg type. Writes `docs/backtest_results.json`.

```bash
python3 tools/backtest/run_backtest.py
```

Example output (seed 42, 500 steps): ~**+9.36%** weighted average fee vs static base, higher on toxic legs and lower on rebalancing legs.

### D3 — Fee explorer UI (`demo/index.html`)

Static page mirroring `AESFFeeMath` + escrow hints. Open in a browser (no server required).

### D4 — Trust test (`test/AESFHook.FeeAlignment.t.sol`)

On a new block: `getFee(zeroForOne)` before swap must equal `lastSwapFeeE6` stored in `beforeSwap` for the subsequent swap.

### What Phase D does **not** claim

- Not historical mainnet tick replay (no archive node integration in v1).
- Not formal LVR / markout measurement — fee sums are a **proxy** only.
- Not a guarantee of LP outperformance.

---

## Sales checklist (what to show)

1. Run `forge test` — 14 green tests (math, smoothing, alignment, backtest).
2. Open `demo/index.html` — skew vs fees live.
3. Run Python backtest — paste JSON avg fees into a slide.
4. Walk through `getPoolSnapshot` + reserves after premium swaps on Anvil (wide liquidity helps).
5. Be explicit: Phase C is a **functional prototype** (module + tests), not audited production smoothing.