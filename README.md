# AESF-H

**Adaptive EMA Skew Hybrid Hook** — an oracle-free Uniswap v4 hook that adjusts **swap fees** from pool inventory (slow tick EMA) plus a **short-term pressure** signal. The design targets **size-independent**, **block-stable** fees and a public `getFee` API so aggregators can quote reliably.

> Full research rationale: [`../projectplan.txt`](../projectplan.txt)  
> **Status:** **Prototype v1.1** — Phases A–D implemented, **14 Foundry tests**, smoothing module + backtest/demo. **Re-deploy required** after Phase C (`AFTER_SWAP_RETURNS_DELTA`).

| Milestone | State |
|-----------|--------|
| Core hook + libraries | Done |
| Block pressure + config validation | Done |
| `getFee` / `getPoolSnapshot` (+ reserves) | Done |
| Phase C smoothing (`AESFSmoothingModule`) | Done |
| Phase D backtest, demo, fee-alignment test | Done |
| Foundry tests | 14 passing (`forge test`) |
| Python backtest | [`tools/backtest/run_backtest.py`](tools/backtest/run_backtest.py) → [`docs/backtest_results.json`](docs/backtest_results.json) |
| Fee explorer UI | [`demo/index.html`](demo/index.html) |
| Detailed Phase C/D write-up | [`docs/PHASE_C_AND_D.md`](docs/PHASE_C_AND_D.md) |
| Local Anvil deploy | Re-run [`script/DeployLocal.s.sol`](script/DeployLocal.s.sol) (stale [`deployments/31337.json`](deployments/31337.json)) |

---

## Table of contents

1. [Executive summary](#executive-summary)
2. [Design goals](#design-goals)
3. [System context](#system-context)
4. [Module layout](#module-layout)
5. [Hook permissions](#hook-permissions)
6. [On-chain state](#on-chain-state)
7. [Fee signal pipeline](#fee-signal-pipeline)
8. [Swap lifecycle](#swap-lifecycle)
9. [Block fee cache](#block-fee-cache)
10. [Public API](#public-api)
11. [Implementation roadmap](#implementation-roadmap)
12. [Comparison with reference hooks](#comparison-with-reference-hooks)
13. [Risks and mitigations](#risks-and-mitigations)
14. [Development](#development)
15. [Deployment](#deployment)
16. [Integrator quickstart](#integrator-quickstart)

---

## Executive summary

AESF-H sits between heavy Hookathon designs (ex-post markout, CUSUM trend detectors, oracle reference fees) and a minimal static pool:

| Property | AESF-H intent |
|----------|----------------|
| Oracles | None — only `PoolManager` tick + hook storage |
| Complexity | Low — one main contract + pure math libraries |
| Toxicity / LVR | Directional fees: **cheaper** trades that rebalance inventory, **dearer** trades that worsen skew |
| Aggregators | `getFee(PoolKey)` returns **per-direction** fees that do not depend on swap size |
| Gas (target) | ~15–20k extra on hot path |

**Value proposition (from research):** the simplest production-oriented LVR-aware fee hook that routers can trust and LPs can reason about.

---

## Design goals

These constraints drive every architectural choice:

1. **Size-independent fees** — `beforeSwap` and `getFee` never read `amountSpecified` or swap notional.
2. **Block-stable quoting** — fees per direction are **pinned for the block** after first computation (see [Block fee cache](#block-fee-cache)).
3. **Separation of concerns** — `AESFHook.sol` loads state and writes storage; all math lives in **pure libraries** (unit-testable and backtest-friendly).
4. **No upgrade proxy in v1** — immutable `BaseHook` for forkability and a weekend-scale prototype (unlike production `VolatilePairHook` UUPS).
5. **Dynamic fee pools only** — `PoolKey.fee` must use v4 `DYNAMIC_FEE_FLAG`; the hook returns `feeE6 | OVERRIDE_FEE_FLAG`.

---

## System context

External actors talk only to the **PoolManager** for swaps and initialization. The hook is invoked on callbacks and exposes a **view** for off-chain quoting.

![System context: Router, LP, PoolManager, AESFHook, and pure libraries](docs/diagrams/system-context.svg)

| Actor | Interaction |
|-------|-------------|
| **LP / pool creator** | Initializes pool with this hook address and dynamic fee flag. |
| **Router / aggregator** | `staticcall getFee(key)` before routing; executes `swap` on `PoolManager`. |
| **AESFHook** | `beforeSwap` → override LP fee; `afterSwap` → EMA/pressure + delegate to smoothing; `afterInitialize` → seed EMA. |
| **AESFSmoothingModule** | Phase C escrow (`take` + reserve) and quiet-period `donate` drips; only callable by the hook. |
| **Libraries** | Pure functions: skew, pressure blend, multipliers, clamps. |

---

## Module layout

Repository structure:

![Module layout: src, libraries, interfaces, types, tests, deploy script](docs/diagrams/module-layout.svg)

```
src/
  AESFHook.sol              # BaseHook: fees, EMA/pressure, smoothing delegate
  AESFSmoothingModule.sol   # Phase C reserves + drip (separate contract for stack/gas)
  interfaces/IAESFHook.sol
  libraries/
    AESFFeeMath.sol         # skew + pressure → multiplier → clamp
    TickEMA.sol             # time-weighted slow EMA of tick
    ImpactPressure.sol      # short-window directional pressure
    SmoothingReserve.sol    # escrow/drip pure math
    SmoothingSettle.sol     # settle + donate helper
    AESFConfig.sol          # PoolConfig validation
  types/AESFTypes.sol       # PoolConfig, PoolState, SmoothingSwapContext

tools/backtest/run_backtest.py
demo/index.html
docs/PHASE_C_AND_D.md

test/
  AESFHook.t.sol            # mined hook + integration swaps
  AESFFeeMath.t.sol         # pure math edge cases

script/DeployAESF.s.sol     # CREATE2 deploy with correct permission bits
```

**Rule:** no fee math inside the hook body beyond orchestration calls.

---

## Hook permissions

v4 hook **address bits** are fixed at deploy (CREATE2 mining). Phase A enables only what AESF-H needs:

![Hook permissions: beforeSwap, afterSwap, afterInitialize on; deltas off](docs/diagrams/hook-permissions.svg)

| Callback | Enabled | Purpose |
|----------|---------|---------|
| `beforeSwap` | Yes | Return overridden LP fee (`OVERRIDE_FEE_FLAG`) |
| `afterSwap` | Yes | Update slow EMA and short-term pressure |
| `afterInitialize` | Yes | Set `slowEmaTick = initial tick` |
| `beforeInitialize` | No | Pools init through standard flow (v1) |
| Liquidity hooks | No | Never block add/remove |
| `afterSwapReturnDelta` | Yes (Phase C) | Smoothing module `take` on premium swaps |
| Other `*ReturnDelta` | No | No liquidity return deltas |

Integration pattern matches Uniswap’s reference dynamic-fee hooks (e.g. `VolatilePairHook`): return `(selector, ZERO_DELTA, fee | OVERRIDE_FEE_FLAG)` from `_beforeSwap`.

Dependencies: [`v4-hooks-public`](lib/v4-hooks-public) (`BaseHook`, `StateLibrary`, `LPFeeLibrary`).

---

## On-chain state

### Per-pool config (`PoolConfig`)

| Field | Role | Example default |
|-------|------|-----------------|
| `baseFeeE6` | Neutral LP fee (pips) | `800` (0.08%) |
| `minFeeE6` / `maxFeeE6` | Clamp band | `300` – `4000` (0.03% – 0.40%) |
| `discountMulBps` | Skew-**reducing** trade | `7500` (0.75×) |
| `premiumMulBps` | Skew-**increasing** trade | `16000` (1.6×) |
| EMA half-life, skew scale | Normalization | 15–45 min, configurable ticks |

### Per-pool state (`PoolState`)

| Field | Role |
|-------|------|
| `slowEmaTick` | Slow inventory anchor (time-weighted EMA) |
| `lastEmaUpdate` | Timestamp for EMA smoothing |
| `pressure` | Collapsed short-term signal (or ring buffer index + slots) |
| `feeCacheBlock` | Block number for cached fees |
| `cachedFeeZeroForOne` / `cachedFeeOneForZero` | Block-pinned directional fees |

Optional later: ring of last **K** blocks (plan: 3–8) of net tick move instead of a single collapsed `pressure`.

---

## Fee signal pipeline

Fees are a function of **inventory skew** and **short-term pressure**, then **swap direction** relative to EMA.

![Fee signal pipeline from tick and EMA through clamp to override flag](docs/diagrams/signal-pipeline.svg)

### Signals

1. **Skew** — `currentTick - slowEmaTick` (inventory imbalance).
2. **Normalize** — map skew to a bounded `skewNorm` (e.g. by configurable tick scale).
3. **Pressure** — short-window directional bias (updated in `afterSwap`, block- or swap-granularity per implementation choice).
4. **Combined** — `0.7 × skewNorm + 0.3 × pressureNorm` (weights configurable).

### Directional multiplier

For each direction `zeroForOne`:

- Predict whether the swap moves price **toward** the EMA (|skew| decreases) or **away**.
- **Toward** → apply `discountMulBps` on `baseFeeE6` (plan range ~0.65–0.85×).
- **Away** → apply `premiumMulBps` (plan range ~1.3–2.2×).

`combined` can scale how aggressively you apply discount/premium while staying size-independent.

### Output

Clamp to `[minFeeE6, maxFeeE6]`, return as v4 LP fee with `LPFeeLibrary.OVERRIDE_FEE_FLAG`.

---

## Swap lifecycle

![Sequence: beforeSwap fee, swap execution, afterSwap state update](docs/diagrams/swap-sequence.svg)

1. **`beforeSwap`** — Read `slot0` tick; ensure block fee cache; return cached fee for `params.zeroForOne` (or compute on cache miss).
2. **Pool swap** — Core v4 logic runs; tick and balances change.
3. **`afterSwap`** — Read post-trade tick; update time-weighted EMA; record impact / block pressure; optionally persist state for next block’s cache.

Hook return delta is **zero** in v1 (no fee skimming inside the hook).

---

## Block fee cache

Aggregators need **deterministic** fees that do not vary with trade size. AESF-H pins **both directions** once per block when state is first used for fee computation.

![Block fee cache flowchart](docs/diagrams/block-fee-cache.svg)

| Event | Behavior |
|-------|----------|
| First `getFee` or `beforeSwap` in block `B` | Compute `cachedFeeZeroForOne` and `cachedFeeOneForZero` from tick + stored EMA/pressure; set `feeCacheBlock = B`. |
| Subsequent calls in block `B` | Return cached values only. |
| `afterSwap` in block `B` | Updates EMA/pressure for **subsequent blocks**; cached fees in `B` stay fixed. |

**Tradeoff:** intra-block state drift is ignored for quoting — intentional for router stability.

---

## Public API

### `getFee(PoolKey calldata key)`

```solidity
function getFee(PoolKey calldata key)
    external
    view
    returns (uint24 feeE6ZeroForOne, uint24 feeE6OneForZero);
```

Semantics align with `IDynamicFeeHook` in `v4-hooks-public`:

- Must **not** depend on swap amount.
- If a hook ever made fees size-dependent, `getFee` should **revert** rather than lie.

### `getFee(PoolKey key, bool zeroForOne)` / `getPoolSnapshot`

```solidity
function getFee(PoolKey calldata key, bool zeroForOne) external view returns (uint24 feeE6);

function getPoolSnapshot(PoolKey calldata key) external view returns (
    int24 currentTick,
    int24 slowEmaTick,
    int24 pressure,
    uint24 feeZeroForOne,
    uint24 feeOneForZero,
    uint256 reserve0,
    uint256 reserve1
);
```

### Pool requirements

- `key.hooks == AESFHook`
- `key.fee` is dynamic fee flag
- Pool initialized (`afterInitialize` has seeded state)

---

## Implementation roadmap

![Phases A through D: core, polish, smoothing, demo](docs/diagrams/implementation-phases.svg)

| Phase | Deliverable | Status |
|-------|-------------|--------|
| **A — Core** | Hook, libraries, `getFee`, block cache, tests | **Done** |
| **B — Polish** | Config validation, block pressure, gas snapshot, deploy scripts, docs | **Done** |
| **C — Smoothing** | `AESFSmoothingModule`, escrow + `dripToLps`, `afterSwapReturnDelta` | **Done** |
| **D — Demo** | Foundry/Python backtests, `demo/index.html`, fee-alignment test | **Done** |

Phase **C** uses `poolManager.take` on the swap’s unspecified leg plus an `afterSwap` hook delta; reserves live on the smoothing module. See [`docs/PHASE_C_AND_D.md`](docs/PHASE_C_AND_D.md).

---

## Comparison with reference hooks

| | VolatilePairHook (Uniswap ref) | AESF-H |
|--|-------------------------------|--------|
| Signal | Permanent skew + in-block displacement | Slow tick EMA + short pressure |
| Quoting | `getFee` + block/open semantics | Block-pinned directional cache |
| Upgrade | UUPS + roles | Immutable v1 |
| Goal | Production volatile pairs | Minimal LVR-aware hook for adoption |

Reuse the **integration shell** (dynamic fee flag, `beforeSwap` override, `StateLibrary.getSlot0`), not Volatile’s displacement math.

---

## Risks and mitigations

| Risk | Mitigation |
|------|------------|
| EMA lags fast trends | Short-term pressure term (~30% of blend) |
| Manipulation / gaming | Large skew-worsening flow pays premium; EMA follows real trades |
| Low adoption | Simulations + clear `getFee` docs |
| Gas bloat | Pure libs, minimal SSTORE per swap, optional packing |

---

## Development

### Prerequisites

- [Foundry](https://book.getfoundry.sh/)
- Submodules / `lib/v4-hooks-public` (already in tree)

### Build & test

```bash
cd AESF-H
forge build
forge test
```

**14 tests** — fee math, pressure, smoothing reserve math, sustained-toxic backtest, hooked swaps, `getFee` alignment. Phase D: `python3 tools/backtest/run_backtest.py`.

**Main contract:** [`src/AESFHook.sol`](src/AESFHook.sol)  
**Libraries:** [`src/libraries/`](src/libraries/) · **Types:** [`src/types/AESFTypes.sol`](src/types/AESFTypes.sol)

---

## Deployment

### Local prototype (Anvil)

```bash
anvil --block-time 1 &
forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
```

Latest addresses are written to [`deployments/31337.json`](deployments/31337.json):

| Contract | Address (last local deploy) |
|----------|----------------------------|
| PoolManager | `0x5FbDB2315678afecb367f032d93F642f64180aa3` |
| AESFHook | *(re-mine after v1.1 — see script output)* |
| AESFSmoothingModule | *(deployed before hook; see `DeployLocal`)* |

Uses Foundry’s CREATE2 deployer (`0x4e59…`) for mined hook permissions. Override Anvil key with `ANVIL_DEFAULT_KEY` if needed.

### Testnet / mainnet (existing PoolManager)

```bash
export PRIVATE_KEY=0x...
export POOL_MANAGER=0x...
forge script script/DeployAESF.s.sol --rpc-url $RPC_URL --broadcast
```

Hook permission bits must match `getHookPermissions()`. After deploy, initialize pools with `LPFeeLibrary.DYNAMIC_FEE_FLAG` and `hooks = AESFHook`.

---

## Integrator quickstart

1. **Quote** — `AESFHook.getFee(poolKey)` returns `(feeZfo, feeOfz)` in v4 pips (1e6 = 100%). Fees are **size-independent** and **fixed per direction for the current block** after the first swap in that block.
2. **Skew context** — `getPoolSnapshot(key)` exposes `currentTick`, `slowEmaTick`, and `pressure` for UI or routing logs.
3. **Pool setup** — `key.fee` must be dynamic; hook must be `key.hooks`; first `initialize` triggers `afterInitialize` (seeds EMA).
4. **Directional intuition** — when `tick > EMA`, selling token0 (`zeroForOne`) tends to pay the **lower** fee; buying token0 pays the **higher** fee.

Example cast (local):

```bash
cast call $AESF_HOOK "getFee((address,address,uint24,int24,address))" "$POOL_KEY_ENCODED" --rpc-url http://127.0.0.1:8545
```

### Diagram assets

All architecture figures are SVG under [`docs/diagrams/`](docs/diagrams/). Mermaid sources for regeneration: [`docs/diagrams/sources/`](docs/diagrams/sources/).

### License

MIT (per project plan).

---

## Document map

| File | Description |
|------|-------------|
| [`README.md`](README.md) | This architecture document |
| [`../projectplan.txt`](../projectplan.txt) | Research report and hybrid spec |
| [`docs/diagrams/*.svg`](docs/diagrams/) | Architecture diagrams (images) |