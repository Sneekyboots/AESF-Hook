// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {AESFFeeMath} from "../src/libraries/AESFFeeMath.sol";
import {PoolConfig} from "../src/types/AESFTypes.sol";

contract AESFFeeMathTest is Test {
    PoolConfig internal config;

    function setUp() public {
        config = PoolConfig({
            baseFeeE6: 1000,
            minFeeE6: 300,
            maxFeeE6: 4000,
            discountMulBps: 7500,
            premiumMulBps: 16_000,
            skewScaleTicks: 60,
            pressureScaleTicks: 30,
            emaHalfLifeSeconds: 1800,
            escrowFractionBps: 0,
            escrowSignalBps: 0,
            quietSignalBps: 0,
            dripIntervalBlocks: 0,
            maxDripPerToken: 0
        });
    }

    function test_discount_when_zeroForOne_reduces_positive_skew() public view {
        int24 ema = 0;
        int24 tick = 30;
        uint24 fee = AESFFeeMath.computeFeeE6(tick, ema, 0, true, config);
        uint24 base = AESFFeeMath.computeFeeE6(tick, ema, 0, true, _neutralConfig());
        assertLt(fee, base);
    }

    function test_premium_when_oneForZero_worsens_positive_skew() public view {
        int24 ema = 0;
        int24 tick = 30;
        uint24 fee = AESFFeeMath.computeFeeE6(tick, ema, 0, false, config);
        assertGt(fee, config.baseFeeE6);
    }

    /// @dev Must match `tools/backtest/run_backtest.py` PoolConfig defaults + compute_fee_e6(200,0,0,false).
    function test_python_parity_vector_200_tick_premium() public view {
        PoolConfig memory c = PoolConfig({
            baseFeeE6: 800,
            minFeeE6: 300,
            maxFeeE6: 4000,
            discountMulBps: 7500,
            premiumMulBps: 16_000,
            skewScaleTicks: 60,
            pressureScaleTicks: 30,
            emaHalfLifeSeconds: 1800,
            escrowFractionBps: 0,
            escrowSignalBps: 0,
            quietSignalBps: 0,
            dripIntervalBlocks: 0,
            maxDripPerToken: 0
        });
        assertEq(AESFFeeMath.computeFeeE6(200, 0, 0, false, c), 1136);
    }

    function test_clamp_max() public view {
        PoolConfig memory hot = config;
        hot.premiumMulBps = 50_000;
        hot.maxFeeE6 = 4000;
        uint24 fee = AESFFeeMath.computeFeeE6(500, 0, 500, false, hot);
        assertEq(fee, 4000);
    }

    function testFuzz_fee_always_within_clamp(int24 tick, int24 ema, int24 pressure, bool zeroForOne) public view {
        tick = int24(bound(int256(tick), -800, 800));
        ema = int24(bound(int256(ema), -800, 800));
        pressure = int24(bound(int256(pressure), -5000, 5000));

        uint24 fee = AESFFeeMath.computeFeeE6(tick, ema, pressure, zeroForOne, config);
        assertGe(fee, config.minFeeE6);
        assertLe(fee, config.maxFeeE6);
    }

    function testFuzz_rebalancing_not_above_toxic_when_skewed(int24 skewMag, bool zeroForOne) public view {
        skewMag = int24(bound(int256(skewMag), 10, 400));
        int24 ema = 0;
        int24 tick = skewMag;
        int24 pressure = 0;

        uint24 rebalanceFee = AESFFeeMath.computeFeeE6(tick, ema, pressure, zeroForOne, config);
        uint24 toxicFee = AESFFeeMath.computeFeeE6(tick, ema, pressure, !zeroForOne, config);

        if (AESFFeeMath.reducesSkew(zeroForOne, tick - ema)) {
            assertLe(rebalanceFee, toxicFee);
        }
    }

    function _neutralConfig() private pure returns (PoolConfig memory cfg) {
        cfg = PoolConfig({
            baseFeeE6: 1000,
            minFeeE6: 300,
            maxFeeE6: 4000,
            discountMulBps: 10_000,
            premiumMulBps: 10_000,
            skewScaleTicks: 60,
            pressureScaleTicks: 30,
            emaHalfLifeSeconds: 1800,
            escrowFractionBps: 0,
            escrowSignalBps: 0,
            quietSignalBps: 0,
            dripIntervalBlocks: 0,
            maxDripPerToken: 0
        });
    }
}
