# Project results (snapshot)

Committed JSON artifacts record the latest local/research runs. Regenerate with:

```bash
make provable    # tests + parity + scenarios → provable_manifest.json
make research    # scenario_results.json + impulse_lag.json
python3 tools/backtest/run_backtest.py   # backtest_results.json
forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast   # deployments/31337.json
```

**Disclaimer:** Simulation numbers are **fee-schedule** outcomes under synthetic paths. They are **not** LP profit, **not** Milionis LVR, and **not** a mainnet performance guarantee. See [`research/PROVABLE.md`](research/PROVABLE.md).

---

## Verification (machine-checked)

| Artifact | Last status |
|----------|-------------|
| [`research/provable_manifest.json`](research/provable_manifest.json) | `all_pass: true` (22 Forge tests, Python↔Solidity parity, scenarios, fmt) |

---

## Local deploy (Anvil, chainId 31337)

Source: [`deployments/31337.json`](../deployments/31337.json)

| Contract | Address |
|----------|---------|
| PoolManager | `0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512` |
| AESFHook | `0x43F16F09D5B5FB831DaFD75B6537aa71118710C4` |
| AESFSmoothingModule | `0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0` |
| Deployer (Anvil #0) | `0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266` |

Broadcast trace: `broadcast/DeployLocal.s.sol/31337/run-latest.json`

### Sepolia deploy (live contracts)

Source: [`deployments/11155111.json`](../deployments/11155111.json)

| Contract | Address |
|----------|---------|
| PoolManager | `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543` |
| AESFHook | `0x1Ee8E7c8F3C71b50d4fD9Fdbc2829E817cCD50C4` |
| AESFSmoothingModule | `0x1Fb5ED2cEc9ebF7307797979eA6FA9cCAd2448ec` |

### Sepolia testing (full write-up: [`LIVE_SEPOLIA.md`](LIVE_SEPOLIA.md))

**Fork smoke** — `make sepolia-smoke-fork` → [`sepolia_smoke_results.json`](sepolia_smoke_results.json)

| Metric | Value (base 800 pips) |
|--------|------------------------|
| Avg toxic leg | 806 |
| Avg rebalance leg | 797 |
| Directional spread | 9 pips |

**Live broadcast demo pool** — `make sepolia-smoke-live` → [`sepolia_live_smoke.json`](sepolia_live_smoke.json) · [`deployments/11155111_smoke_pool.json`](../deployments/11155111_smoke_pool.json)

| What happened | Detail |
|---------------|--------|
| Pool on Sepolia | Mock ATSTA/ATSTB, dynamic fee, hook `0x1Ee8…` |
| Swaps executed | Yes (see LIVE_SEPOLIA tx table) |
| Fees observed | **800** flat — skew `tick=1`, too small for premium/discount |
| Use fork row above | For directional fee evidence on deployed hook |

---

## Python backtest (single seed)

Source: [`backtest_results.json`](backtest_results.json)

| Metric | Value (pips, base = 800) |
|--------|---------------------------|
| Avg static fee | 800 |
| Avg AESF fee | 942 |
| Avg toxic leg | 1178 |
| Avg rebalance leg | 646 |
| Weighted vs static | +17.81% (`aesf_vs_static_bps`) |

---

## Multi-seed scenarios (32 seeds × 500 steps)

Source: [`research/scenario_results.json`](research/scenario_results.json)

| Regime | Toxic avg | Rebalance avg | Spread | vs static (mean bps) |
|--------|-----------|---------------|--------|----------------------|
| toxic_persist | 1268 | 604 | 664 | 2122 |
| mean_revert | 870 | 770 | 100 | 188 |
| impulse | 1109 | 671 | 438 | 1394 |

---

## Impulse / lag (H2)

Source: [`research/impulse_lag.json`](research/impulse_lag.json)

Illustrates fee on the impulse block vs following blocks (oracle-free signal may lag sharp jumps). See [`RESEARCH.md`](RESEARCH.md).