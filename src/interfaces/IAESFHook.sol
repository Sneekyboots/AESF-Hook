// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolConfig} from "../types/AESFTypes.sol";

interface IAESFHook {
    error PoolNotInitialized(PoolId poolId);
    error Unauthorized();

    event PoolConfigUpdated(PoolId indexed poolId, PoolConfig config);
    event SmoothingEscrowed(PoolId indexed poolId, Currency currency, uint256 amount);
    event SmoothingDripped(PoolId indexed poolId, uint256 amount0, uint256 amount1);

    function hookFlags() external pure returns (uint160);

    function getFee(PoolKey calldata key) external view returns (uint24 feeE6ZeroForOne, uint24 feeE6OneForZero);

    function getFee(PoolKey calldata key, bool zeroForOne) external view returns (uint24 feeE6);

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
        );

    function getPoolConfig(PoolId poolId) external view returns (PoolConfig memory);

    function setPoolConfig(PoolId poolId, PoolConfig calldata config) external;

    function dripToLps(PoolKey calldata key) external;
}
