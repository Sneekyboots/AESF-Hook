// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency, CurrencyLibrary} from "@uniswap/v4-core/src/types/Currency.sol";

/// @dev External library to avoid stack-too-deep in AESFHook.
library SmoothingSettle {
    using CurrencyLibrary for Currency;

    function donate(IPoolManager manager, PoolKey calldata key, uint256 amount0, uint256 amount1) external {
        if (amount0 > 0) _settle(manager, key.currency0, amount0);
        if (amount1 > 0) _settle(manager, key.currency1, amount1);
        manager.donate(key, amount0, amount1, "");
    }

    function _settle(IPoolManager manager, Currency currency, uint256 amount) private {
        currency.transfer(address(manager), amount);
        manager.sync(currency);
        manager.settle();
    }
}
