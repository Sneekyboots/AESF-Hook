// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolConfig} from "../types/AESFTypes.sol";

library AESFConfig {
    error InvalidConfig();

    uint256 internal constant BPS = 10_000;

    function validate(PoolConfig memory config) internal pure {
        if (config.baseFeeE6 == 0 || config.minFeeE6 == 0 || config.maxFeeE6 == 0) revert InvalidConfig();
        if (config.minFeeE6 > config.maxFeeE6) revert InvalidConfig();
        if (config.baseFeeE6 < config.minFeeE6 || config.baseFeeE6 > config.maxFeeE6) revert InvalidConfig();
        if (config.discountMulBps == 0 || config.discountMulBps > 10_000) revert InvalidConfig();
        if (config.premiumMulBps < 10_000) revert InvalidConfig();
        if (config.skewScaleTicks == 0 || config.pressureScaleTicks == 0) revert InvalidConfig();
        if (config.emaHalfLifeSeconds == 0) revert InvalidConfig();
        if (config.escrowFractionBps > BPS) revert InvalidConfig();
        if (config.escrowSignalBps > BPS || config.quietSignalBps > BPS) revert InvalidConfig();
    }
}
