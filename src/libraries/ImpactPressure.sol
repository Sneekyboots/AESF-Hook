// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

/// @notice Short-term pressure from per-block net tick moves (plan: 3–8 block window via decay).
library ImpactPressure {
    uint256 internal constant DECAY_BPS = 8500;
    int256 internal constant MAX_ABS = 5000;

    /// @notice Fold one block's net tick change into the pressure signal.
    function ingestBlockDelta(int24 pressure, int24 blockNetDelta) internal pure returns (int24 newPressure) {
        int256 decayed = (int256(pressure) * int256(DECAY_BPS)) / 10_000;
        int256 next = decayed + int256(blockNetDelta);
        if (next > MAX_ABS) next = MAX_ABS;
        else if (next < -MAX_ABS) next = -MAX_ABS;
        newPressure = int24(next);
    }

    /// @dev Map signed pressure to [0, 10000] magnitude for blending.
    function magnitudeBps(int24 pressure, uint16 scaleTicks) internal pure returns (uint256) {
        if (scaleTicks == 0) return 0;
        uint256 absP = uint256(int256(pressure >= 0 ? pressure : -pressure));
        uint256 norm = absP * 10_000 / uint256(scaleTicks);
        return norm > 10_000 ? 10_000 : norm;
    }
}
