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

    function test_clamp_max() public view {
        PoolConfig memory hot = config;
        hot.premiumMulBps = 50_000;
        hot.maxFeeE6 = 4000;
        uint24 fee = AESFFeeMath.computeFeeE6(500, 0, 500, false, hot);
        assertEq(fee, 4000);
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
