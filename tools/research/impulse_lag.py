#!/usr/bin/env python3
"""
H2: fee response on the impulse block vs the following blocks (Ogurtsov lag study).

Reads no files; prints JSON to stdout. See docs/RESEARCH.md §3 H2.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backtest"))

from run_backtest import PoolConfig, compute_fee_e6, ingest_pressure, swap_zero_for_one, update_ema

IMPULSE_DELTA = 80
IMPULSE_STEP = 250
HORIZON = 8


def main() -> None:
    cfg = PoolConfig()
    tick = 0
    ema = 0
    pressure = 0
    last_ts = 1
    fees_after: list[dict] = []

    for i in range(IMPULSE_STEP + HORIZON + 1):
        delta = IMPULSE_DELTA if i == IMPULSE_STEP else 0
        tick += delta
        if i and i % 5 == 0 and delta != 0:
            pressure = ingest_pressure(pressure, delta * 5)
        last_ts += 12
        ema = update_ema(ema, tick, last_ts - 12, last_ts, cfg.ema_half_life_seconds)
        if i < IMPULSE_STEP:
            continue
        skew = tick - ema
        zfo_toxic = swap_zero_for_one(True, skew)
        fee_toxic = compute_fee_e6(tick, ema, pressure, zfo_toxic, cfg)
        if i >= IMPULSE_STEP:
            fees_after.append(
                {
                    "step": i - IMPULSE_STEP,
                    "tick": tick,
                    "ema": ema,
                    "skew": skew,
                    "pressure": pressure,
                    "fee_toxic_leg": fee_toxic,
                    "blocks_since_impulse": i - IMPULSE_STEP,
                }
            )

    block0 = fees_after[0]["fee_toxic_leg"]
    block1 = fees_after[1]["fee_toxic_leg"] if len(fees_after) > 1 else block0
    out = {
        "hypothesis": "H2_lag",
        "base_fee_e6": cfg.base_fee_e6,
        "impulse_delta_ticks": IMPULSE_DELTA,
        "fee_block0": block0,
        "fee_block1": block1,
        "fee_ratio_block1_to_block0": round(block1 / max(1, block0), 4),
        "interpretation": (
            "fee_block0 < fee_block1 often indicates lagged signal after jump; "
            "oracle-gap hooks charge on block0 using external price."
        ),
        "series": fees_after,
    }
    print(json.dumps(out, indent=2))


if __name__ == "__main__":
    main()