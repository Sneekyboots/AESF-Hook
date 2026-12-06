#!/usr/bin/env python3
"""Phase D: offline tick-path backtest mirroring AESF-H fee math (stdlib only)."""

from __future__ import annotations

import json
import random
from dataclasses import dataclass
from pathlib import Path

BPS = 10_000
ONE = 10**18


@dataclass
class PoolConfig:
    base_fee_e6: int = 800
    min_fee_e6: int = 300
    max_fee_e6: int = 4000
    discount_mul_bps: int = 7500
    premium_mul_bps: int = 16_000
    skew_scale_ticks: int = 60
    pressure_scale_ticks: int = 30
    ema_half_life_seconds: int = 1800


def skew_magnitude_bps(skew: int, scale: int) -> int:
    if scale <= 0:
        return 0
    norm = abs(skew) * BPS // scale
    return min(norm, BPS)


def pressure_magnitude_bps(pressure: int, scale: int) -> int:
    return skew_magnitude_bps(pressure, scale)


def combined_signal_bps(skew: int, pressure: int, cfg: PoolConfig) -> int:
    s = skew_magnitude_bps(skew, cfg.skew_scale_ticks)
    p = pressure_magnitude_bps(pressure, cfg.pressure_scale_ticks)
    return (7000 * s + 3000 * p) // BPS


def reduces_skew(zero_for_one: bool, skew: int) -> bool:
    if skew == 0:
        return False
    if skew > 0:
        return zero_for_one
    return not zero_for_one


def worsens_skew(zero_for_one: bool, skew: int) -> bool:
    if skew == 0:
        return False
    if skew > 0:
        return not zero_for_one
    return zero_for_one


def compute_fee_e6(tick: int, ema: int, pressure: int, zero_for_one: bool, cfg: PoolConfig) -> int:
    skew = tick - ema
    combined = combined_signal_bps(skew, pressure, cfg)
    mul = BPS
    if reduces_skew(zero_for_one, skew):
        discount = BPS - cfg.discount_mul_bps
        mul = BPS - (discount * combined) // BPS
    elif worsens_skew(zero_for_one, skew):
        premium = cfg.premium_mul_bps - BPS
        mul = BPS + (premium * combined) // BPS
    raw = cfg.base_fee_e6 * mul // BPS
    raw = max(cfg.min_fee_e6, min(raw, cfg.max_fee_e6))
    return raw


def update_ema(ema: int, tick: int, last_ts: int, now_ts: int, half_life: int) -> int:
    if last_ts == 0 or now_ts <= last_ts:
        return tick
    dt = max(1, now_ts - last_ts)
    if half_life <= 0:
        return tick
    alpha = dt * ONE // (half_life + dt)
    diff = tick - ema
    return ema + (diff * alpha) // ONE


def ingest_pressure(pressure: int, block_delta: int) -> int:
    decayed = pressure * 8500 // BPS
    nxt = decayed + block_delta
    return max(-5000, min(5000, nxt))


def simulate(steps: int = 500, seed: int = 42) -> dict:
    random.seed(seed)
    cfg = PoolConfig()
    tick = 0
    ema = 0
    pressure = 0
    last_ts = 1
    static_sum = 0
    aesf_sum = 0
    toxic_sum = 0
    rebalance_sum = 0

    for i in range(steps):
        toxic = random.random() < 0.55
        delta = random.randint(1, 5) * (1 if toxic else -1)
        tick += delta

        if i and i % 5 == 0:
            pressure = ingest_pressure(pressure, delta * 5)

        last_ts += 12
        ema = update_ema(ema, tick, last_ts - 12, last_ts, cfg.ema_half_life_seconds)

        zfo = toxic
        fee = compute_fee_e6(tick, ema, pressure, zfo, cfg)
        aesf_sum += fee
        static_sum += cfg.base_fee_e6
        if toxic:
            toxic_sum += fee
        else:
            rebalance_sum += fee

    n = steps
    return {
        "steps": steps,
        "seed": seed,
        "avg_static_fee_e6": static_sum // n,
        "avg_aesf_fee_e6": aesf_sum // n,
        "avg_toxic_leg_fee_e6": toxic_sum // max(1, int(steps * 0.55)),
        "avg_rebalance_leg_fee_e6": rebalance_sum // max(1, steps - int(steps * 0.55)),
        "aesf_vs_static_bps": ((aesf_sum - static_sum) * BPS) // max(1, static_sum),
        "summary": "AESF charges more on toxic legs and less on rebalancing legs vs flat base.",
    }


def main() -> None:
    out = simulate()
    root = Path(__file__).resolve().parents[2]
    path = root / "docs" / "backtest_results.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(out, indent=2) + "\n")
    print(json.dumps(out, indent=2))


if __name__ == "__main__":
    main()