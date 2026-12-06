// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {BaseHook} from "v4-hooks-public/src/base/BaseHook.sol";
import {IAESFHook} from "./interfaces/IAESFHook.sol";
import {AESFSmoothingModule} from "./AESFSmoothingModule.sol";
import {PoolConfig, PoolState, SmoothingSwapContext} from "./types/AESFTypes.sol";
import {AESFFeeMath} from "./libraries/AESFFeeMath.sol";
import {AESFConfig} from "./libraries/AESFConfig.sol";
import {TickEMA} from "./libraries/TickEMA.sol";
import {ImpactPressure} from "./libraries/ImpactPressure.sol";

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";

/// @title AESFHook
/// @notice Adaptive EMA skew + short-term pressure dynamic LP fees; optional smoothing via AESFSmoothingModule.
contract AESFHook is BaseHook, IAESFHook {
    using PoolIdLibrary for PoolKey;
    using LPFeeLibrary for uint24;
    using StateLibrary for IPoolManager;

    address public immutable owner;
    AESFSmoothingModule public immutable smoothing;

    mapping(PoolId => PoolState) public poolStates;
    mapping(PoolId => PoolConfig) public poolConfigs;

    constructor(IPoolManager _manager, AESFSmoothingModule _smoothing) BaseHook(_manager) {
        owner = msg.sender;
        smoothing = _smoothing;
        _smoothing.wireHook(address(this));
    }

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: true,
            beforeAddLiquidity: false,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: false,
            beforeSwap: true,
            afterSwap: true,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: true,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    /// @inheritdoc IAESFHook
    function hookFlags() external pure returns (uint160) {
        return uint160(
            Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG | Hooks.AFTER_INITIALIZE_FLAG
                | Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG
        );
    }

    function defaultConfig() public pure returns (PoolConfig memory) {
        return PoolConfig({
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

    /// @inheritdoc IAESFHook
    function getPoolConfig(PoolId poolId) external view returns (PoolConfig memory config) {
        config = poolConfigs[poolId];
        if (config.baseFeeE6 == 0) config = defaultConfig();
    }

    /// @inheritdoc IAESFHook
    function setPoolConfig(PoolId poolId, PoolConfig calldata config) external {
        if (msg.sender != owner) revert Unauthorized();
        PoolConfig memory cfg = config;
        AESFConfig.validate(cfg);
        poolConfigs[poolId] = cfg;
        emit PoolConfigUpdated(poolId, cfg);
    }

    /// @inheritdoc IAESFHook
    function getFee(PoolKey calldata key) external view returns (uint24 feeE6ZeroForOne, uint24 feeE6OneForZero) {
        _requireInitialized(key.toId());
        return _quoteFees(key.toId());
    }

    /// @inheritdoc IAESFHook
    function getFee(PoolKey calldata key, bool zeroForOne) external view returns (uint24 feeE6) {
        (uint24 zfo, uint24 ofz) = this.getFee(key);
        return zeroForOne ? zfo : ofz;
    }

    /// @inheritdoc IAESFHook
    function getPoolSnapshot(PoolKey calldata key)
        external
        view
        returns (
            int24 currentTick,
            int24 slowEmaTick,
            int24 pressure,
            uint24 feeZeroForOne,
            uint24 feeOneForZero,
            uint256 reserve0,
            uint256 reserve1
        )
    {
        PoolId poolId = key.toId();
        _requireInitialized(poolId);
        PoolState storage state = poolStates[poolId];
        (currentTick,) = _currentTick(poolId);
        slowEmaTick = state.slowEmaTick;
        pressure = state.pressure;
        (feeZeroForOne, feeOneForZero) = _quoteFees(poolId);
        reserve0 = smoothing.reserve0(poolId);
        reserve1 = smoothing.reserve1(poolId);
    }

    /// @inheritdoc IAESFHook
    function dripToLps(PoolKey calldata key) external {
        PoolId poolId = key.toId();
        _requireInitialized(poolId);
        PoolState storage state = poolStates[poolId];
        (int24 tick,) = _currentTick(poolId);
        smoothing.dripToLps(key, tick, state.slowEmaTick, state.pressure, _config(poolId));
    }

    function _afterInitialize(address, PoolKey calldata key, uint160, int24 tick) internal override returns (bytes4) {
        PoolId poolId = key.toId();
        if (poolConfigs[poolId].baseFeeE6 == 0) {
            poolConfigs[poolId] = defaultConfig();
        }
        PoolState storage state = poolStates[poolId];
        state.slowEmaTick = tick;
        state.lastEmaUpdate = uint48(block.timestamp);
        state.pressure = 0;
        state.pressureBlock = uint40(block.number);
        state.blockNetTickDelta = 0;
        state.initialized = true;
        return IHooks.afterInitialize.selector;
    }

    function _beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        PoolId poolId = key.toId();
        _requireInitialized(poolId);
        (int24 currentTick,) = _currentTick(poolId);
        PoolState storage state = poolStates[poolId];
        state.preSwapTick = currentTick;
        _refreshFeeCache(poolId, currentTick);

        uint24 feeE6 = params.zeroForOne ? state.cachedFeeZeroForOne : state.cachedFeeOneForZero;
        state.lastSwapFeeE6 = feeE6;
        state.lastSwapZeroForOne = params.zeroForOne;

        return (IHooks.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, feeE6 | LPFeeLibrary.OVERRIDE_FEE_FLAG);
    }

    function _afterSwap(address, PoolKey calldata key, SwapParams calldata params, BalanceDelta delta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        int24 newTick = _updateDynamicsAfterSwap(key.toId());
        int128 hookDelta = _runSmoothing(key, params, delta, newTick);
        return (IHooks.afterSwap.selector, hookDelta);
    }

    function _updateDynamicsAfterSwap(PoolId poolId) private returns (int24 newTick) {
        PoolState storage state = poolStates[poolId];
        (newTick,) = _currentTick(poolId);
        int24 tickDelta = newTick - state.preSwapTick;
        PoolConfig memory config = _config(poolId);
        (state.slowEmaTick, state.lastEmaUpdate) = TickEMA.update(
            state.slowEmaTick, newTick, state.lastEmaUpdate, uint48(block.timestamp), config.emaHalfLifeSeconds
        );
        _accumulateBlockPressure(state, tickDelta);
    }

    function _runSmoothing(PoolKey calldata key, SwapParams calldata params, BalanceDelta delta, int24 newTick)
        private
        returns (int128 hookDelta)
    {
        PoolId poolId = key.toId();
        PoolState storage state = poolStates[poolId];
        return smoothing.processAfterSwap(
            SmoothingSwapContext({
                key: key,
                params: params,
                delta: delta,
                lastSwapFeeE6: state.lastSwapFeeE6,
                lastSwapZeroForOne: state.lastSwapZeroForOne,
                newTick: newTick,
                slowEmaTick: state.slowEmaTick,
                pressure: state.pressure,
                config: _config(poolId)
            })
        );
    }

    function _accumulateBlockPressure(PoolState storage state, int24 tickDelta) private {
        uint40 bn = uint40(block.number);
        if (state.pressureBlock == 0) state.pressureBlock = bn;
        if (bn > state.pressureBlock) {
            state.pressure = ImpactPressure.ingestBlockDelta(state.pressure, state.blockNetTickDelta);
            state.pressureBlock = bn;
            state.blockNetTickDelta = tickDelta;
        } else {
            state.blockNetTickDelta += tickDelta;
        }
    }

    function _quoteFees(PoolId poolId) private view returns (uint24 feeE6ZeroForOne, uint24 feeE6OneForZero) {
        PoolState storage state = poolStates[poolId];
        if (state.feeCacheBlock == uint40(block.number)) {
            return (state.cachedFeeZeroForOne, state.cachedFeeOneForZero);
        }
        PoolConfig memory config = _config(poolId);
        (int24 currentTick,) = _currentTick(poolId);
        feeE6ZeroForOne = AESFFeeMath.computeFeeE6(currentTick, state.slowEmaTick, state.pressure, true, config);
        feeE6OneForZero = AESFFeeMath.computeFeeE6(currentTick, state.slowEmaTick, state.pressure, false, config);
    }

    function _config(PoolId poolId) private view returns (PoolConfig memory config) {
        config = poolConfigs[poolId];
        if (config.baseFeeE6 == 0) config = defaultConfig();
    }

    function _currentTick(PoolId poolId) private view returns (int24 tick, uint160 sqrtPriceX96) {
        (sqrtPriceX96, tick,,) = poolManager.getSlot0(poolId);
    }

    function _requireInitialized(PoolId poolId) private view {
        if (!poolStates[poolId].initialized) revert PoolNotInitialized(poolId);
    }

    function _refreshFeeCache(PoolId poolId, int24 currentTick) private {
        PoolState storage state = poolStates[poolId];
        if (state.feeCacheBlock == uint40(block.number)) return;
        PoolConfig memory config = _config(poolId);
        state.cachedFeeZeroForOne =
            AESFFeeMath.computeFeeE6(currentTick, state.slowEmaTick, state.pressure, true, config);
        state.cachedFeeOneForZero =
            AESFFeeMath.computeFeeE6(currentTick, state.slowEmaTick, state.pressure, false, config);
        state.feeCacheBlock = uint40(block.number);
    }
}
