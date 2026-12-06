// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolConfig} from "../types/AESFTypes.sol";
import {ImpactPressure} from "./ImpactPressure.sol";

/// @notice Pure fee signal → LP fee in pips (E6).
library AESFFeeMath {
    uint256 internal constant BPS = 10_000;

    function skewMagnitudeBps(int24 skew, uint16 skewScaleTicks) internal pure returns (uint256) {
        if (skewScaleTicks == 0) return 0;
        uint256 absSkew = uint256(int256(skew >= 0 ? skew : -skew));
        uint256 norm = absSkew * BPS / uint256(skewScaleTicks);
        return norm > BPS ? BPS : norm;
    }

    function combinedSignalBps(int24 skew, int24 pressure, PoolConfig memory config)
        internal
        pure
        returns (uint256)
    {
        uint256 skewNorm = skewMagnitudeBps(skew, config.skewScaleTicks);
        uint256 pressureNorm = ImpactPressure.magnitudeBps(pressure, config.pressureScaleTicks);
        return (7000 * skewNorm + 3000 * pressureNorm) / BPS;
    }

    /// @dev Whether the swap direction moves tick toward the slow EMA (reduces |skew|).
    function reducesSkew(bool zeroForOne, int24 skew) internal pure returns (bool) {
        if (skew == 0) return false;
        if (skew > 0) return zeroForOne;
        return !zeroForOne;
    }

    function worsensSkew(bool zeroForOne, int24 skew) internal pure returns (bool) {
        if (skew == 0) return false;
        if (skew > 0) return !zeroForOne;
        return zeroForOne;
    }

    /// @notice Directional dynamic LP fee for one swap direction.
    function computeFeeE6(int24 currentTick, int24 slowEmaTick, int24 pressure, bool zeroForOne, PoolConfig memory config)
        internal
        pure
        returns (uint24 feeE6)
    {
        int24 skew = currentTick - slowEmaTick;
        uint256 combined = combinedSignalBps(skew, pressure, config);

        uint256 mulBps = BPS;
        if (reducesSkew(zeroForOne, skew)) {
            uint256 discount = BPS - uint256(config.discountMulBps);
            mulBps = BPS - (discount * combined) / BPS;
        } else if (worsensSkew(zeroForOne, skew)) {
            uint256 premium = uint256(config.premiumMulBps) - BPS;
            mulBps = BPS + (premium * combined) / BPS;
        }

        uint256 raw = uint256(config.baseFeeE6) * mulBps / BPS;

        if (raw < config.minFeeE6) raw = config.minFeeE6;
        if (raw > config.maxFeeE6) raw = config.maxFeeE6;
        feeE6 = uint24(raw);
    }
}