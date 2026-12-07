#!/usr/bin/env python3
"""Python fee math parity with Forge test AESFFeeMath.test_python_parity_vector_200_tick_premium."""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from constants import PARITY_VECTOR  # noqa: E402
from run_backtest import PoolConfig, compute_fee_e6  # noqa: E402


def main() -> None:
    (tick, ema, pressure, zfo), expected = PARITY_VECTOR
    fee = compute_fee_e6(tick, ema, pressure, zfo, PoolConfig())
    if fee != expected:
        raise SystemExit(f"parity failed: got {fee}, want {expected}")
    print("ok: python fee math matches Solidity vector", expected)


if __name__ == "__main__":
    main()