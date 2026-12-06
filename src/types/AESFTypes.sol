// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";

/// @notice Per-pool fee parameters (all fees in v4 pips: 1e6 = 100%).
struct PoolConfig {
    uint24 baseFeeE6;
    uint24 minFeeE6;
    uint24 maxFeeE6;
    uint16 discountMulBps;
    uint16 premiumMulBps;
    /// @dev |skew| at or above this (ticks) → skewNorm = 100%
    uint16 skewScaleTicks;
    /// @dev |pressure| at or above this (ticks) → pressureNorm = 100%
    uint16 pressureScaleTicks;
    /// @dev EMA half-life in seconds (time-weighted tick anchor).
    uint32 emaHalfLifeSeconds;
    /// @dev Phase C: fraction of excess-fee notional skimmed on premium swaps (0 = off).
    uint16 escrowFractionBps;
    /// @dev Min combined signal to skim (bps).
    uint16 escrowSignalBps;
    /// @dev Combined signal must be at or below this to drip reserves.
    uint16 quietSignalBps;
    /// @dev Min blocks between reserve drips.
    uint32 dripIntervalBlocks;
    /// @dev Max token0/1 amount per drip (0 = no cap).
    uint128 maxDripPerToken;
}

/// @notice Arguments for AESFSmoothingModule.processAfterSwap (keeps hook/module stack shallow).
struct SmoothingSwapContext {
    PoolKey key;
    SwapParams params;
    BalanceDelta delta;
    uint24 lastSwapFeeE6;
    bool lastSwapZeroForOne;
    int24 newTick;
    int24 slowEmaTick;
    int24 pressure;
    PoolConfig config;
}

/// @notice Per-pool runtime state.
struct PoolState {
    int24 slowEmaTick;
    uint48 lastEmaUpdate;
    int24 pressure;
    uint40 pressureBlock;
    int24 blockNetTickDelta;
    uint40 feeCacheBlock;
    uint24 cachedFeeZeroForOne;
    uint24 cachedFeeOneForZero;
    int24 preSwapTick;
    uint24 lastSwapFeeE6;
    bool lastSwapZeroForOne;
    bool initialized;
}
