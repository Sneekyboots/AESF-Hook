# AESF-H research map

This document ties **AESF-H** to the academic and industry literature on AMM adverse selection, dynamic fees, and inventory skew. It separates what math *does* guarantee from what must be *empirically* measured.

**Canonical LP objective (hedged):**  
\(\text{LP alpha} \approx \text{fee income} - \text{LVR}\)  
(Milionis–Moallemi–Robinson, 2022; see also fees extension below.)

---

## 1. Core papers (read in this order)

### 1.1 LVR — the measurement target

| Paper | Link | What it gives you |
|-------|------|-----------------|
| **Automated Market Making and Loss-Versus-Rebalancing** (Milionis, Moallemi, Robinson; CCS DeFi 2022) | [arXiv:2208.06046](https://arxiv.org/abs/2208.06046) · [PDF](https://moallemi.com/ciamac/papers/lvr-2022.pdf) | Defines \(\mathsf{LVR}_t = R_t - V_t\) (pool vs **rebalancing strategy** at CEX prices). Instantaneous: \(\ell(\sigma,P) = \frac{\sigma^2 P^2}{2}\lvert x^*(P)\rvert\). LP return decomposes into **beta** (hedgeable) + **fees − LVR** (alpha). |
| **Arbitrage Profits in the Presence of Fees** (Milionis et al.; 2023/2025) | [arXiv:2305.14604](https://arxiv.org/abs/2305.14604) | Fees create a **no-trade band**. Arb rate \(\overline{\mathsf{ARB}} \approx \overline{\mathsf{LVR}} \times P_{\text{trade}}\) for small \(\gamma\), fast blocks; \(P_{\text{trade}} = 1/(1 + \sqrt{2\lambda}\gamma/\sigma)\). **Dynamic fees** are a way to modulate effective \(\gamma\) per trade. |

**Implication for AESF-H:** Summing override fees on a synthetic tick path is **not** an LVR measurement. Honest evaluation needs fee income **and** a rebalancing benchmark (or arb-extracted value) on the same path.

### 1.2 Inventory skew & market making (AESF’s intellectual ancestor)

| Paper | Link | What it gives you |
|-------|------|-----------------|
| **High-frequency trading in a limit order book** (Avellaneda–Stoikov, 2008) | [PDF](https://math.nyu.edu/inmemoriam/avellaneda/HighFrequencyTrading.pdf) | Reservation price \(r = s - q\gamma\sigma^2(T-t)\): **shift quotes against inventory**. Optimal spread has **inventory** term + **intensity** term. AESF’s tick−EMA skew is a discrete, oracle-free proxy for \(q\). |
| **Optimal Dynamic Fees in AMMs** (Bergault, Guéant, Jusselin; 2025) | [arXiv:2506.02869](https://arxiv.org/html/2506.02869v2) | Stochastic control on pool inventory vs external price. Optimal fees are **asymmetric** (buy vs sell), often **linear in inventory** near target, high on the arb-vulnerable side, low on the side that attracts noise. |
| **Fees in AMMs: A quantitative study** (2024) | [arXiv:2406.12417](https://arxiv.org/abs/2406.12417) | Simulation with drift: **directional asymmetric fees** help when price has preferred direction (toxic arb). Supports AESF’s per-direction multipliers. |
| **A theoretical framework for dynamical fee choice in AMMs** (2024) | [arXiv:2404.03976](https://arxiv.org/html/2404.03976v3) | Theory companion to the quantitative study above. |

### 1.3 Volatility-linked & hook-era critiques (limits of backward-looking signals)

| Paper / artifact | Link | Lesson |
|------------------|------|--------|
| **Optimal Dynamic Fees for AMMs: Stochastic Control Approach to LVR** (2026) | [arXiv:2606.21769](https://arxiv.org/abs/2606.21769) | Hook-enabled **continuous fee control**; growth-optimal fee **increases with instantaneous variance** when vol is stochastic. Mentions **dead-band / gas** — relevant to `dripToLps` cadence. |
| **Optimal Fees for Liquidity Provision in AMMs** (2025) | [arXiv:2508.08152](https://arxiv.org/html/2508.08152v1) | **Threshold** dynamic fees: competitive with CEX in normal vol, very high in stress vol. |
| **LVR-minimizing dynamic fee hook** (Ogurtsov; empirical) | [GitHub](https://github.com/danogurtsov/LVR-minimizing-dynamic-fee-hook) | **Backward-looking** vol/toxicity proxies can **lag** jumps (fee low on the arb block, high after). May not beat a tuned **static** fee on LP net. Critical for AESF’s EMA + block pressure. |
| **FairFlow / OracleAnchoredLVRHook** | [GitHub](https://github.com/mmarfinetz/FairFlow) | **Forward-looking** toxic gap \(z = \log(P_{\text{ref}}/P_{\text{pool}})\); fee \(f^*(z)\). Stronger on stale-price arb, requires oracle + fail-closed quoting. |
| **VolatilePair** (Uniswap Labs) | [Docs](https://developers.uniswap.org/llms.mdx/docs/protocols/uniswap-labs-hooks/volatile-pair/overview) | Production skew + **in-block displacement**; raises fee on **backrun** direction after large moves. |

---

## 2. Math → AESF-H implementation

### 2.1 Instantaneous LVR (continuous-time benchmark)

For a CFMM with marginal risky holdings \(x^*(P)\):

\[
\ell(\sigma, P) = \frac{\sigma^2 P^2}{2} \lvert x^{*\prime}(P) \rvert
\]

AESF-H does **not** estimate \(\sigma\) or \(x^{*\prime}\) explicitly. It uses:

| Research object | AESF-H proxy | Limit |
|-----------------|--------------|-------|
| Inventory / mis-centering | \(\text{skew} = \text{tick} - \text{slowEMA}\) | Tick ≠ inventory unless liquidity is uniform; concentrated liquidity breaks simple \(q\) mapping. |
| Short-term informed pressure | `pressure` (decayed block net Δtick) | Lagged; gameable; not CUSUM / markout. |
| Directional fee | `discountMulBps` / `premiumMulBps` × signal | Approximates AS / Bergault **asymmetric** fees without oracle. |
| Fee band | `minFeeE6`–`maxFeeE6` | Analogous to no-trade band width (Milionis fees paper). |

### 2.2 Combined signal (design choice, not from one paper)

\[
\text{combined} = 0.7 \cdot \text{norm}(\text{skew}) + 0.3 \cdot \text{norm}(\text{pressure})
\]

Literature suggests **inventory-linear** fees (Bergault et al.) and **volatility pro-cyclical** fees (2026 control paper). AESF’s blend is a **heuristic** bridge: EMA ≈ slow inventory anchor; pressure ≈ crude short-horizon “activity” without \(\sigma^2\).

**Open research:** calibrate weights \((0.7, 0.3)\) by minimizing estimated \(\mathbb{E}[\mathsf{LVR}] - \text{fees}\) on historical tick+flow panels, not by single-seed Python walks.

### 2.3 What must stay deterministic (integration layer)

Uniswap v4 integrators require:

- Fees **independent of** `amountSpecified` (documented invariant).
- **Per-direction** fees stable within a block after first touch (`feeCacheBlock`).

This is **not** claiming economic determinism; it is **quote determinism** (routers). See [Uniswap dynamic fees](https://developers.uniswap.org/docs/protocols/v4/concepts/dynamic-fees).

### 2.4 What is inherently non-deterministic

| Quantity | Why |
|----------|-----|
| Next-block fees | Order flow and swaps update EMA/pressure. |
| Toxic vs benign label | Toxicity is **ex post** (markout, arb PnL). |
| LP outperformance vs static pool | Depends on vol regime, drift, competition, ranges. |
| Smoothing reserve impact | Path-dependent; drip timing; MEV on `dripToLps`. |

---

## 3. Research hypotheses (testable)

**H1 (directional).** For persistent skew paths, AESF increases average fee on skew-worsening legs and decreases on skew-reducing legs vs flat `baseFeeE6`.  
*Test:* `tools/research/scenario_study.py` (multi-seed percentiles).

**H2 (lag).** After a sharp tick jump, AESF **undercharges** on the first block (pressure/skew not yet at full strength), similar to Ogurtsov’s EWMA critique.  
*Test:* single-block impulse in Foundry + compare fee to oracle-gap hook (upper bound).

**H3 (LP net).** Fee lift on toxic legs does not imply \(\text{fees} > \mathsf{LVR}\) on realized paths.  
*Test:* Monte Carlo with explicit arb agent + Milionis band (future work; see `tools/research/README.md`).

**H4 (smoothing).** Escrow reallocates **premium-fee notional**; it does not change the directional fee schedule. LP benefit requires drip + in-range liquidity — must be simulated, not asserted.

---

## 4. Competitor design spectrum (where AESF sits)

```text
Oracle-free, lagged skew          AESF-H          Oracle-anchored gap
        |──────────────────|──────────────────|
   VolatilePair (skew+displacement)    FairFlow (f*(z), auction)
        |                                  |
   Backward vol EWMA (Ogurtsov)      FM-AMM / batch (mechanism change)
```

AESF-H targets the **left**: aggregator-trustable `getFee`, no oracle, meaningful directional asymmetry. It **does not** solve inter-block CEX–DEX arb by itself (Milionis: largest LVR slice needs external price or batching).

---

## 5. Recommended experiment program

```bash
make quality          # forge test + python parity + research scripts
python3 tools/backtest/test_parity.py   # Solidity ↔ Python fee vector
python3 tools/research/impulse_lag.py   # H2 lag JSON
```

1. **Scenario grid** — Run `python3 tools/research/scenario_study.py` across seeds and regimes (`toxic_persist`, `mean_revert`, `impulse`). Tunables: [`tools/research/config.json`](../tools/research/config.json).
2. **Report distributions** — p50/p90 toxic vs rebalance fee; not single JSON averages.
3. **Impulse response** — One large Δtick; plot fee for next \(N\) blocks (lag study).
4. **Fork replay (optional)** — Mainnet/Sepolia pool ticks via `vm.createFork`; no full arb sim required for v1.
5. **LP net (v2)** — Couple fee sum with constant-product \(\mathsf{LVR}\) proxy from rolling tick returns (see scenario tool).

---

## 6. References (BibTeX-friendly)

```bibtex
@inproceedings{milionis2022lvr,
  title={Automated Market Making and Loss-Versus-Rebalancing},
  author={Milionis, Jason and Moallemi, Ciamac Candis and Robinson, Tim},
  year={2022},
  note={arXiv:2208.06046}
}
@article{milionis2023fees,
  title={Automated Market Making and Arbitrage Profits in the Presence of Fees},
  author={Milionis, Jason and others},
  year={2023},
  note={arXiv:2305.14604}
}
@article{avellaneda2008hft,
  title={High-frequency trading in a limit order book},
  author={Avellaneda, Marco and Stoikov, Sasha},
  journal={Quantitative Finance},
  year={2008}
}
@article{bergault2025optimaldynamic,
  title={Optimal Dynamic Fees in Automated Market Makers},
  year={2025},
  note={arXiv:2506.02869}
}
```

---

## 7. Document map

| File | Role |
|------|------|
| [`RESEARCH.md`](RESEARCH.md) | This map |
| [`tools/research/README.md`](../tools/research/README.md) | How to run studies |
| [`tools/research/scenario_study.py`](../tools/research/scenario_study.py) | Multi-seed fee/LVR-proxy scenarios |
| [`projectplan.txt`](../projectplan.txt) | Product / hybrid hook rationale |
| [`PHASE_C_AND_D.md`](PHASE_C_AND_D.md) | What v1.1 does *not* claim |