// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {SmoothingReserve} from "../src/libraries/SmoothingReserve.sol";
import {PoolConfig} from "../src/types/AESFTypes.sol";

contract SmoothingReserveTest is Test {
    function test_escrowTake_positive_when_premium_and_hot_signal() public pure {
        PoolConfig memory cfg = _cfg();
        uint256 take = SmoothingReserve.escrowTake(cfg.baseFeeE6 + 400, cfg, 40, 0, 30, false, 1e15);
        assertGt(take, 0);
    }

    function test_shouldDrip_when_quiet_and_interval_elapsed() public pure {
        PoolConfig memory cfg = _cfg();
        assertTrue(SmoothingReserve.shouldDrip(cfg, cfg.quietSignalBps, 0, 100));
    }

    function _cfg() private pure returns (PoolConfig memory c) {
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
            escrowSignalBps: 1000,
            quietSignalBps: 2500,
            dripIntervalBlocks: 20,
            maxDripPerToken: 1e15
        });
    }
}
