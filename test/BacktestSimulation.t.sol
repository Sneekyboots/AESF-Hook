// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test, console2} from "forge-std/Test.sol";
import {AESFFeeMath} from "../src/libraries/AESFFeeMath.sol";
import {TickEMA} from "../src/libraries/TickEMA.sol";
import {ImpactPressure} from "../src/libraries/ImpactPressure.sol";
import {PoolConfig} from "../src/types/AESFTypes.sol";

/// @notice Phase D: tick-path simulation — AESF dynamic fees vs flat base fee (offline).
contract BacktestSimulationTest is Test {
    uint256 internal constant STEPS = 400;

    struct Sim {
        int24 tick;
        int24 ema;
        int24 pressure;
        uint48 lastTs;
        uint256 staticSum;
        uint256 aesfSum;
    }

    Sim internal sim;
    uint32 internal emaHalfLife;

    function setUp() public {
        emaHalfLife = _defaultConfig().emaHalfLifeSeconds;
        sim.lastTs = 1;
    }

    /// @dev Monotonic skew + same-direction swaps: sustained toxic flow (no discount legs).
    function test_backtest_aesf_beats_static_on_sustained_toxic_flow() public {
        PoolConfig memory cfg = _defaultConfig();
        for (uint256 i = 0; i < STEPS; i++) {
            _toxicStep(i, cfg);
        }

        console2.log("static_fee_sum", sim.staticSum);
        console2.log("aesf_fee_sum", sim.aesfSum);

        assertGt(sim.aesfSum, sim.staticSum, "sustained toxic flow should lift fee sum vs flat base");
    }

    function _toxicStep(uint256 i, PoolConfig memory cfg) private {
        int24 tickDelta = 3;
        sim.tick += tickDelta;

        if (i > 0 && i % 5 == 0) {
            sim.pressure = ImpactPressure.ingestBlockDelta(sim.pressure, tickDelta * 5);
        }

        uint48 prevTs = sim.lastTs;
        sim.lastTs += 12;
        (sim.ema,) = TickEMA.update(sim.ema, sim.tick, prevTs, sim.lastTs, emaHalfLife);

        sim.aesfSum += AESFFeeMath.computeFeeE6(sim.tick, sim.ema, sim.pressure, false, cfg);
        sim.staticSum += cfg.baseFeeE6;
    }

    function _defaultConfig() private pure returns (PoolConfig memory c) {
        c = PoolConfig({
            baseFeeE6: 800,
            minFeeE6: 300,
            maxFeeE6: 4000,
            discountMulBps: 7500,
            premiumMulBps: 16_000,
            skewScaleTicks: 60,
            pressureScaleTicks: 30,
            emaHalfLifeSeconds: 1800,
            escrowFractionBps: 3000,
            escrowSignalBps: 4000,
            quietSignalBps: 2500,
            dripIntervalBlocks: 20,
            maxDripPerToken: 1e15
        });
    }
}
