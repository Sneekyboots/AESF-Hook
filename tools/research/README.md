# Research tooling

Scripts here implement **scenario-based** evaluation aligned with [`docs/RESEARCH.md`](../../docs/RESEARCH.md). They report **distributions** and **LVR proxies**, not single deterministic “wins.”

## Dependencies

Python 3.10+; stdlib only.

## Quick start

```bash
# Multi-seed fee percentiles + rough LVR proxy on synthetic tick paths
python3 tools/research/scenario_study.py

# Original single-seed backtest (fee math mirror)
python3 tools/backtest/run_backtest.py
```

Output: `docs/research/scenario_results.json`

## Metrics

| Metric | Meaning |
|--------|---------|
| `avg_fee_toxic_p50` / `p90` | Fee on skew-worsening legs (across seeds) |
| `avg_fee_rebalance_p50` | Fee on skew-reducing legs |
| `instant_lvr_proxy_sum` | \(\sum \hat\sigma^2 \cdot \Delta\text{tick}^2\) style panel (not full Milionis integral) |
| `fee_minus_lvr_proxy` | Illustrative only — **not** a claim of LP profitability |

## Adding a regime

Edit `REGIMES` in `scenario_study.py`. Each regime should document **assumptions** (drift, mean reversion, jump probability) in a comment.

## Honest limits

- No historical mainnet replay in v1.
- No rational arbitrageur inside the pool model.
- Concentrated liquidity is not modeled; tick skew ≠ inventory.