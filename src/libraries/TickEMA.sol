// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

/// @notice Time-weighted exponential moving average of pool tick.
library TickEMA {
    uint256 internal constant ONE = 1e18;

    /// @param ema Previous EMA tick.
    /// @param tick New observation (post-swap tick).
    /// @param lastUpdate Unix timestamp of the previous EMA update.
    /// @param nowTs Current timestamp.
    /// @param halfLifeSeconds Half-life for the EMA.
    function update(int24 ema, int24 tick, uint48 lastUpdate, uint48 nowTs, uint32 halfLifeSeconds)
        internal
        pure
        returns (int24 newEma, uint48 newLastUpdate)
    {
        newLastUpdate = nowTs;
        if (lastUpdate == 0) {
            return (tick, newLastUpdate);
        }

        uint256 dt = nowTs > lastUpdate ? nowTs - lastUpdate : 1;
        if (halfLifeSeconds == 0) {
            return (tick, newLastUpdate);
        }

        // alpha = dt / (halfLife + dt), fixed-point 1e18.
        uint256 alpha = dt * ONE / (uint256(halfLifeSeconds) + dt);
        if (alpha > ONE) alpha = ONE;

        int256 diff = int256(tick) - int256(ema);
        int256 adjusted = int256(ema) + (diff * int256(alpha)) / int256(ONE);
        newEma = int24(adjusted);
    }
}
