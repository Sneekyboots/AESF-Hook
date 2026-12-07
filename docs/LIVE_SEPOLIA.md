# Sepolia live testing

What was run on **Ethereum Sepolia** (chainId `11155111`), what it proved, and what it did **not** prove.

**Disclaimer:** Fee numbers are **swap fee pips** on test tokens. They are **not** LP profit, **not** LVR, and **not** a promise of mainnet performance.

---

## 1. Hook deploy (`make deploy-sepolia`)

Record: [`deployments/11155111.json`](../deployments/11155111.json)

| | |
|--|--|
| Deployer | `0x3054C6E5f3a374f79a10337d0cBC42C0f58146d1` |
| PoolManager (canonical v4) | `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543` |
| **AESFHook** | [`0x1Ee8E7c8F3C71b50d4fD9Fdbc2829E817cCD50C4`](https://sepolia.etherscan.io/address/0x1Ee8E7c8F3C71b50d4fD9Fdbc2829E817cCD50C4) |
| **AESFSmoothingModule** | [`0x1Fb5ED2cEc9ebF7307797979eA6FA9cCAd2448ec`](https://sepolia.etherscan.io/address/0x1Fb5ED2cEc9ebF7307797979eA6FA9cCAd2448ec) |

| Tx | Purpose |
|----|---------|
| `0x7c5a85dec2efbfbdd4c3ad4ad8ad13e7887869021ea152eb839b3e31de0693ca` | SmoothingSettle helper |
| `0x3d6a807e1d78a5ddb7c122316ada5ffdabea4ea86aee095d6332cb50aa77151f` | Smoothing module |
| `0xf8e29d58dd44c18d4de3b02e71f3cd117cbab1f2e70132ecfd84d7515c34e141` | AESFHook (CREATE2 mined) |

**Proved:** Hook bytecode and permission bits on real Sepolia `PoolManager`; deployer is hook `owner`.

---

## 2. Fork smoke (`make sepolia-smoke-fork`)

Record: [`sepolia_smoke_results.json`](sepolia_smoke_results.json)

Fork Sepolia RPC + **deployed** hook (no extra deploy gas).

| Metric | Value (base = 800 pips) |
|--------|-------------------------|
| Avg toxic leg | **806** |
| Avg rebalance leg | **797** |
| Directional spread | **9** pips |
| vs static (blended) | **+18 bps** |

**Proved:** Premium on skew-worsening swaps, discount on rebalance; `getFee` matches swap fee.

**Note:** Skew is modest in this path; Python sims show larger spreads under heavy toxic drift.

---

## 3. Live smoke pool (`make sepolia-smoke-live`)

Records: [`sepolia_live_smoke.json`](sepolia_live_smoke.json) · [`deployments/11155111_smoke_pool.json`](../deployments/11155111_smoke_pool.json) · `broadcast/SepoliaInitAndSmoke.s.sol/11155111/run-latest.json`

Demo pool with **mock ERC-20s** (not production assets):

| | |
|--|--|
| token0 (ATSTA) | `0x68886918A7c35CA1063aa2e1355727Ab560B3704` |
| token1 (ATSTB) | `0xADAF3B89C151805CC7A2768583976E7e6Df7A315` |
| poolId | `0x325e7cf2a71c5d4f79e0fc6523fe4512171fd122611ca6a9843da9b627b1de51` |
| PoolSwapTest (ephemeral) | `0x74bD12a40f519eDd6D88B120864559EC5bcb7D4F` |
| PoolModifyLiquidityTest | `0x4F26F4D3DC3B2cb3aA59995eC1c9777CeC6a251C` |

| Step | Tx hash (block) |
|------|-----------------|
| Pool `initialize` | `0xadde033ef081e80bc9d2e5ebaa861a09f5200e40dcd10929ac9c25736a030b36` (12286970) |
| Liquidity | `0x1b8f50b8d0d7df3780709a0a704cad1f1c1a8e225605dbaf830b4c99955e597b` · `0x022e0489ae281126c0ac9b6bed25a4a1b46bebb0ea84d7bb559c347f9c2e965a` |
| Swaps | `0x85acd4b2bc1bd3fa8fcdbc90d25fed13c099fd41c7b527f2fc551e32830cd0e9` · `0xcae1f50dd3f91a5b7840f382007903c7585d5fa3d7c407b75e8fb07a6a3eca07` · `0x25a9a603bd3c9711ed233b25dfc67d4be04674c28e8579d727f43a0c10482880` |

Observed (`tick=1`, `ema=0` — skew too small to move fees off base):

| | pips |
|--|------|
| fee_toxic / quoted | 800 |
| fee_rebalance / quoted | 800 |

**Proved:** Broadcast path — tokens, dynamic-fee pool on AESF hook, liquidity, swaps (~0.00001 ETH for smoke txs).

**Did not prove:** Large directional spread on this run. Use **section 2** for fee-direction evidence.

---

## Commands

```bash
# .env: SEPOLIA_RPC_URL, PRIVATE_KEY (see docs/ENV_TEMPLATE.md)
make sepolia-preflight
make deploy-sepolia
make sepolia-smoke-fork
make sepolia-smoke-live
```

`forge test` runs **22** tests and **skips** the Sepolia fork test unless `FORK_SEPOLIA=1` (set automatically by `make sepolia-smoke-fork`).