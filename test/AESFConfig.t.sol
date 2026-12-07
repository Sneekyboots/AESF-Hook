// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {AESFConfig} from "../src/libraries/AESFConfig.sol";
import {PoolConfig} from "../src/types/AESFTypes.sol";
import {AESFConfigHarness} from "./AESFConfigHarness.sol";

contract AESFConfigTest is Test {
    AESFConfigHarness internal harness;
    PoolConfig internal base;

    function setUp() public {
        harness = new AESFConfigHarness();
        base = PoolConfig({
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

    function test_validate_accepts_default_shape() public view {
        AESFConfig.validate(base);
    }

    function test_revert_min_above_max() public {
        PoolConfig memory cfg = base;
        cfg.minFeeE6 = 5000;
        cfg.maxFeeE6 = 1000;
        vm.expectRevert(AESFConfig.InvalidConfig.selector);
        harness.validate(cfg);
    }

    function test_revert_premium_below_one_x() public {
        PoolConfig memory cfg = base;
        cfg.premiumMulBps = 9999;
        vm.expectRevert(AESFConfig.InvalidConfig.selector);
        harness.validate(cfg);
    }
}
