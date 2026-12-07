#!/usr/bin/env python3
"""
Multi-seed scenario study for AESF-H fee schedule vs flat base.

Grounded in research framing: report percentiles, separate toxic/rebalance legs,
and a crude rolling volatility x activity proxy (NOT full Milionis LVR integral).

See docs/RESEARCH.md.
"""

from __future__ import annotations

import json
import random
import statistics
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Callable

# Reuse fee math from Phase D backtest
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "backtest"))
from run_backtest import (  # noqa: E402
    BPS,
    PoolConfig,
    compute_fee_e6,
    ingest_pressure,
    swap_zero_for_one,
    update_ema,
)

def _load_config() -> dict[str, Any]:
    path = Path(__file__).resolve().parent / "config.json"
    return json.loads(path.read_text())


CFG = _load_config()


def _cfg_int(key: str, default: int) -> int:
    return int(CFG.get(key, default))
STEPS = _cfg_int("steps_per_path", 500)
SEEDS = _cfg_int("seeds", 32)
SEED_OFFSET = _cfg_int("seed_offset", 17)
STEP_SECONDS = _cfg_int("step_seconds", 12)
PRESSURE_EVERY = _cfg_int("pressure_update_every_steps", 5)


@dataclass
class Regime:
    name: str
    description: str
    step_fn: Callable[[int, random.Random, int, int], int]


def regime_toxic_persist(_i: int, rng: random.Random, tick: int, _ema: int) -> int:
    """Drift + mostly skew-worsening swap directions."""
    delta = rng.randint(1, 4)
    return delta


def regime_mean_revert(i: int, rng: random.Random, tick: int, ema: int) -> int:
    """Ornstein–Uhlenbeck-ish pull toward 0."""
    skew = tick - ema
    pull = -max(-3, min(3, skew // 10))
    noise = rng.randint(-2, 2)
    return pull + noise


def regime_impulse(i: int, rng: random.Random, tick: int, _ema: int) -> int:
    """Single large move mid-path (lag study)."""
    if i == STEPS // 2:
        return 80
    return rng.choice([-1, 0, 1, 1])


REGIMES = [
    Regime("toxic_persist", "Positive drift; swaps tagged toxic ~55%", regime_toxic_persist),
    Regime("mean_revert", "Skew mean-reverts; mixed leg types", regime_mean_revert),
    Regime("impulse", "One large tick jump at midpoint", regime_impulse),
]


def run_path(
    cfg: PoolConfig,
    rng: random.Random,
    step_fn: Callable[[int, random.Random, int, int], int],
    toxic_prob: float = 0.55,
) -> dict:
    tick = 0
    ema = 0
    pressure = 0
    last_ts = 1
    static_sum = 0
    aesf_sum = 0
    toxic_fees: list[int] = []
    rebalance_fees: list[int] = []
    tick_returns: list[int] = []

    for i in range(STEPS):
        toxic_flow = rng.random() < toxic_prob
        prev_tick = tick
        delta = step_fn(i, rng, tick, ema)
        tick += delta
        tick_returns.append(tick - prev_tick)

        if i and i % PRESSURE_EVERY == 0:
            pressure = ingest_pressure(pressure, delta * 5)

        last_ts += STEP_SECONDS
        ema = update_ema(ema, tick, last_ts - STEP_SECONDS, last_ts, cfg.ema_half_life_seconds)

        skew = tick - ema
        if toxic_flow:
            zfo = swap_zero_for_one(True, skew)
        else:
            zfo = swap_zero_for_one(False, skew)

        fee = compute_fee_e6(tick, ema, pressure, zfo, cfg)
        aesf_sum += fee
        static_sum += cfg.base_fee_e6
        if toxic_flow:
            toxic_fees.append(fee)
        else:
            rebalance_fees.append(fee)

    # Crude activity × variance proxy (research panel, not Milionis ℓ(σ,P))
    if len(tick_returns) > 2:
        var_tick = statistics.pvariance(tick_returns)
        lvr_proxy = sum(var_tick * abs(r) for r in tick_returns)
    else:
        lvr_proxy = 0

    return {
        "static_sum": static_sum,
        "aesf_sum": aesf_sum,
        "toxic_fees": toxic_fees,
        "rebalance_fees": rebalance_fees,
        "lvr_proxy": lvr_proxy,
    }


def pct(vals: list[int], q: float) -> int:
    if not vals:
        return 0
    s = sorted(vals)
    idx = int(q * (len(s) - 1))
    return s[idx]


def summarize_regime(regime: Regime, seeds: int = SEEDS) -> dict:
    cfg = PoolConfig()
    all_toxic: list[int] = []
    all_rebal: list[int] = []
    aesf_totals: list[int] = []
    static_totals: list[int] = []
    lvr_proxies: list[float] = []

    for seed in range(seeds):
        rng = random.Random(seed + SEED_OFFSET)
        toxic_p = float(CFG["toxic_probability_mean_revert"]) if regime.name == "mean_revert" else float(
            CFG["toxic_probability"]
        )
        out = run_path(cfg, rng, regime.step_fn, toxic_prob=toxic_p)
        all_toxic.extend(out["toxic_fees"])
        all_rebal.extend(out["rebalance_fees"])
        aesf_totals.append(out["aesf_sum"])
        static_totals.append(out["static_sum"])
        lvr_proxies.append(out["lvr_proxy"])

    toxic_mean = int(statistics.mean(all_toxic)) if all_toxic else 0
    rebal_mean = int(statistics.mean(all_rebal)) if all_rebal else 0
    return {
        "regime": regime.name,
        "description": regime.description,
        "seeds": seeds,
        "steps_per_seed": STEPS,
        "avg_fee_toxic_mean": toxic_mean,
        "avg_fee_toxic_p50": pct(all_toxic, 0.5),
        "avg_fee_toxic_p90": pct(all_toxic, 0.9),
        "avg_fee_rebalance_mean": rebal_mean,
        "avg_fee_rebalance_p50": pct(all_rebal, 0.5),
        "directional_spread_pips": toxic_mean - rebal_mean,
        "aesf_vs_static_bps_mean": int(
            statistics.mean(
                (a - s) * BPS // max(1, s) for a, s in zip(aesf_totals, static_totals, strict=True)
            )
        ),
        "lvr_proxy_mean": round(statistics.mean(lvr_proxies), 2),
        "interpretation": _interpret(toxic_mean, rebal_mean, cfg.base_fee_e6),
    }


def _interpret(toxic: int, rebal: int, base: int) -> str:
    if toxic > base and rebal < base:
        return "H1 supported on this scenario: toxic above base, rebalance below."
    if toxic > rebal:
        return "Directional spread positive; level vs base depends on signal strength."
    return "No clear directional edge in this scenario (check regime or lag)."


def main() -> None:
    results = {
        "paper_anchor": "Milionis et al. LVR; Bergault et al. inventory-linear fees; Ogurtsov lag critique",
        "disclaimer": "lvr_proxy is NOT Milionis LVR; fee sums are NOT LP net PnL",
        "regimes": [summarize_regime(r) for r in REGIMES],
    }
    out_path = ROOT / "docs" / "research" / "scenario_results.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(results, indent=2) + "\n")
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()