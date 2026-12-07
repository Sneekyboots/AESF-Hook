# Provable outcomes (what we can actually prove)

These claims are **machine-checkable**. Run:

```bash
make provable
```

Output: [`provable_manifest.json`](provable_manifest.json)

## On-chain / Forge (cryptographic + bytecode truth)

| ID | Claim | Proof |
|----|--------|--------|
| P1 | Fee ∈ `[minFeeE6, maxFeeE6]` for all bounded inputs | `forge test --match-contract AESFFeeMathTest` fuzz |
| P2 | On skewed state, rebalance-direction fee ≤ toxic-direction fee | `testFuzz_rebalancing_not_above_toxic_when_skewed` |
| P3 | Python offline math = Solidity for reference vector | `test_python_parity_vector_200_tick_premium` + `tools/backtest/test_parity.py` |
| P4 | `getFee` (view) = fee charged in `beforeSwap` same block | `AESFHookFeeAlignmentTest` |
| P5 | Deployed hook address bits match `HookFlags.aesf()` | `AESFHookDeployTest` + constructor `validateHookPermissions` |
| P6 | Smoothing escrow math positive under premium + hot signal | `SmoothingReserveTest` |

## Research / Python (scenario truth — assumptions explicit)

| ID | Claim | Proof |
|----|--------|--------|
| R1 | Under synthetic toxic-drift scenarios, avg toxic-leg fee > base > avg rebalance-leg fee (H1) | `scenario_study.py` + [`scenario_results.json`](scenario_results.json) |
| R2 | Post-impulse fee series documents lag structure (H2) | `impulse_lag.py` + [`impulse_lag.json`](impulse_lag.json) |

**Not provable** with current tooling (require fork + arb agent or oracle hook): LP net **fees − LVR** beats static fee on mainnet paths.

## What we test next (recommended order)

1. **Local dry-run** — `forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545` (no `--broadcast`).
2. **Local broadcast** — Anvil + `--broadcast` → `deployments/31337.json`.
3. **Sepolia dry-run** — same `DeployAESF.s.sol`, `--chain-id 11155111`, no `--broadcast`.
4. **Sepolia broadcast** — funded test wallet, `--broadcast` (+ `--verify` if Etherscan key set).
5. **Pool init** — initialize one dynamic-fee pool pointing at mined hook; swap + `getPoolSnapshot` on Sepolia.