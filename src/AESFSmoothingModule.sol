// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {SafeCast} from "@uniswap/v4-core/src/libraries/SafeCast.sol";
import {PoolConfig, SmoothingSwapContext} from "./types/AESFTypes.sol";
import {AESFFeeMath} from "./libraries/AESFFeeMath.sol";
import {SmoothingReserve} from "./libraries/SmoothingReserve.sol";
import {SmoothingSettle} from "./libraries/SmoothingSettle.sol";
import {IAESFHook} from "./interfaces/IAESFHook.sol";

/// @notice Phase C smoothing reserve (escrow + drip). Invoked only by AESFHook.
contract AESFSmoothingModule {
    using PoolIdLibrary for PoolKey;
    using SafeCast for uint256;

    IPoolManager public immutable poolManager;
    address public deployer;
    address public hook;

    mapping(PoolId => uint256) public reserve0;
    mapping(PoolId => uint256) public reserve1;
    mapping(PoolId => uint40) public lastDripBlock;

    error OnlyHook();

    constructor(IPoolManager _poolManager) {
        poolManager = _poolManager;
        deployer = msg.sender;
    }

    function wireHook(address _hook) external {
        if (_hook == address(0)) revert OnlyHook();
        if (hook != address(0)) revert OnlyHook();
        if (msg.sender != deployer && msg.sender != _hook) revert OnlyHook();
        hook = _hook;
    }

    modifier onlyHook() {
        if (msg.sender != hook) revert OnlyHook();
        _;
    }

    function processAfterSwap(SmoothingSwapContext calldata ctx) external onlyHook returns (int128 hookDelta) {
        uint256 takeAmount = SmoothingReserve.escrowTake(
            ctx.lastSwapFeeE6,
            ctx.config,
            ctx.newTick,
            ctx.slowEmaTick,
            ctx.pressure,
            ctx.lastSwapZeroForOne,
            _unspecifiedAbs(ctx.params, ctx.delta)
        );
        if (takeAmount == 0) return 0;
        return _settleEscrow(ctx.key, ctx.params, takeAmount);
    }

    function dripToLps(
        PoolKey calldata key,
        int24 currentTick,
        int24 slowEmaTick,
        int24 pressure,
        PoolConfig calldata config
    ) external {
        if (msg.sender != hook) revert OnlyHook();
        PoolId poolId = key.toId();
        uint256 combined = AESFFeeMath.combinedSignalBps(currentTick - slowEmaTick, pressure, config);
        if (!SmoothingReserve.shouldDrip(config, combined, lastDripBlock[poolId], uint40(block.number))) return;

        uint256 d0 = SmoothingReserve.capDrip(reserve0[poolId], config.maxDripPerToken);
        uint256 d1 = SmoothingReserve.capDrip(reserve1[poolId], config.maxDripPerToken);
        if (d0 == 0 && d1 == 0) return;

        SmoothingSettle.donate(poolManager, key, d0, d1);
        reserve0[poolId] -= d0;
        reserve1[poolId] -= d1;
        lastDripBlock[poolId] = uint40(block.number);
        emit IAESFHook.SmoothingDripped(poolId, d0, d1);
    }

    function _settleEscrow(PoolKey calldata key, SwapParams calldata params, uint256 takeAmount)
        private
        returns (int128 hookDelta)
    {
        bool feeOnCurrency1 = params.amountSpecified < 0 == params.zeroForOne;
        Currency feeCurrency = feeOnCurrency1 ? key.currency1 : key.currency0;
        PoolId poolId = key.toId();
        poolManager.take(feeCurrency, address(this), takeAmount);
        if (feeOnCurrency1) reserve1[poolId] += takeAmount;
        else reserve0[poolId] += takeAmount;
        emit IAESFHook.SmoothingEscrowed(poolId, feeCurrency, takeAmount);
        return takeAmount.toInt128();
    }

    function _unspecifiedAbs(SwapParams calldata params, BalanceDelta delta) private pure returns (uint256) {
        bool specifiedIs0 = params.amountSpecified < 0 == params.zeroForOne;
        int128 leg = specifiedIs0 ? delta.amount1() : delta.amount0();
        if (leg < 0) leg = -leg;
        return uint256(uint128(leg));
    }
}
