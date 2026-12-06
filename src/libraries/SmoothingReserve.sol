// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolConfig} from "../types/AESFTypes.sol";
import {AESFFeeMath} from "./AESFFeeMath.sol";

/// @notice EvenFlow-style smoothing: skim a slice of premium-swap output into reserve, drip to LPs when quiet.
library SmoothingReserve {
    uint256 internal constant BPS = 10_000;

    function smoothingEnabled(PoolConfig memory config) internal pure returns (bool) {
        return config.escrowFractionBps > 0;
    }

    /// @notice Escrow take (unspecified token wei) from a premium swap when signal is hot.
    function escrowTake(
        uint24 feeE6,
        PoolConfig memory config,
        int24 currentTick,
        int24 slowEmaTick,
        int24 pressure,
        bool zeroForOne,
        uint256 unspecifiedAbs
    ) internal pure returns (uint256) {
        if (!smoothingEnabled(config)) return 0;
        if (feeE6 <= config.baseFeeE6 || unspecifiedAbs == 0) return 0;

        int24 skew = currentTick - slowEmaTick;
        if (!AESFFeeMath.worsensSkew(zeroForOne, skew)) return 0;

        uint256 combined = AESFFeeMath.combinedSignalBps(skew, pressure, config);
        if (combined < config.escrowSignalBps) return 0;

        uint256 excess = feeE6 - config.baseFeeE6;
        return unspecifiedAbs * excess / 1e6 * config.escrowFractionBps / BPS;
    }

    function shouldDrip(PoolConfig memory config, uint256 combinedBps, uint40 lastDripBlock, uint40 blockNumber)
        internal
        pure
        returns (bool)
    {
        if (!smoothingEnabled(config)) return false;
        if (combinedBps > config.quietSignalBps) return false;
        if (blockNumber < lastDripBlock + config.dripIntervalBlocks) return false;
        return true;
    }

    function capDrip(uint256 amount, uint128 maxPerDrip) internal pure returns (uint256) {
        if (maxPerDrip == 0) return amount;
        return amount > maxPerDrip ? maxPerDrip : amount;
    }
}
