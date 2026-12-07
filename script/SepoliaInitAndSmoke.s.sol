// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {ModifyLiquidityParams, SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {PoolSwapTest} from "@uniswap/v4-core/src/test/PoolSwapTest.sol";
import {PoolModifyLiquidityTest} from "@uniswap/v4-core/src/test/PoolModifyLiquidityTest.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {SepoliaDeployment} from "./SepoliaDeployment.sol";

/// @notice Live Sepolia: deploy test tokens + routers, init dynamic-fee pool on deployed AESFHook, swap smoke.
/// make sepolia-smoke-live
contract SepoliaInitAndSmoke is Script {
    using LPFeeLibrary for uint24;
    int24 internal constant TICK_LOWER = -120;
    int24 internal constant TICK_UPPER = 120;

    struct SmokeOutcome {
        PoolKey key;
        uint24 feeToxic;
        uint24 feeRebal;
        uint24 quotedToxic;
        uint24 quotedRebal;
        int24 tick;
        int24 ema;
    }

    function run() external {
        uint24 baseFee = AESFHook(SepoliaDeployment.AESF_HOOK).defaultConfig().baseFeeE6;
        SmokeOutcome memory out = _broadcastSmoke();
        _logAndWrite(out, baseFee);
    }

    function _broadcastSmoke() internal returns (SmokeOutcome memory out) {
        IPoolManager manager = IPoolManager(SepoliaDeployment.POOL_MANAGER);
        AESFHook hook = AESFHook(SepoliaDeployment.AESF_HOOK);

        vm.startBroadcast();

        MockERC20 tokenA = new MockERC20("AESF Test A", "ATSTA", 18);
        MockERC20 tokenB = new MockERC20("AESF Test B", "ATSTB", 18);
        tokenA.mint(msg.sender, 1e24);
        tokenB.mint(msg.sender, 1e24);

        PoolSwapTest swapRouter = new PoolSwapTest(manager);
        PoolModifyLiquidityTest liqRouter = new PoolModifyLiquidityTest(manager);

        tokenA.approve(address(liqRouter), type(uint256).max);
        tokenB.approve(address(liqRouter), type(uint256).max);
        tokenA.approve(address(swapRouter), type(uint256).max);
        tokenB.approve(address(swapRouter), type(uint256).max);

        (Currency currency0, Currency currency1) = _sortCurrencies(address(tokenA), address(tokenB));

        out.key = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: LPFeeLibrary.DYNAMIC_FEE_FLAG,
            tickSpacing: 60,
            hooks: IHooks(address(hook))
        });
        manager.initialize(out.key, Constants.SQRT_PRICE_1_1);

        liqRouter.modifyLiquidity(
            out.key,
            ModifyLiquidityParams({tickLower: TICK_LOWER, tickUpper: TICK_UPPER, liquidityDelta: 1e18, salt: 0}),
            Constants.ZERO_BYTES
        );
        uint128 extraLiq = LiquidityAmounts.getLiquidityForAmounts(
            Constants.SQRT_PRICE_1_1,
            TickMath.getSqrtPriceAtTick(TICK_LOWER),
            TickMath.getSqrtPriceAtTick(TICK_UPPER),
            50e18,
            50e18
        );
        liqRouter.modifyLiquidity(
            out.key,
            ModifyLiquidityParams({
                tickLower: TICK_LOWER, tickUpper: TICK_UPPER, liquidityDelta: int128(extraLiq), salt: 0
            }),
            Constants.ZERO_BYTES
        );

        PoolId poolId = out.key.toId();
        _buildPositiveSkew(swapRouter, hook, out.key);

        out.quotedToxic = hook.getFee(out.key, false);
        _swapOneForZero(swapRouter, out.key, -3e15);
        out.feeToxic = _lastSwapFee(hook, poolId);

        out.quotedRebal = hook.getFee(out.key, true);
        _swapZeroForOne(swapRouter, out.key, -3e15);
        out.feeRebal = _lastSwapFee(hook, poolId);

        (out.tick, out.ema,,,,,) = hook.getPoolSnapshot(out.key);

        vm.stopBroadcast();
    }

    /// @dev Same pattern as fork smoke: deep liquidity + modest oneForZero until tick > ema.
    function _buildPositiveSkew(PoolSwapTest router, AESFHook hook, PoolKey memory key) internal {
        for (uint256 g = 0; g < 6; g++) {
            _swapOneForZero(router, key, -8e17);
            (int24 tick, int24 ema,,,,,) = hook.getPoolSnapshot(key);
            if (tick > ema) return;
        }
        (int24 tick, int24 ema,,,,,) = hook.getPoolSnapshot(key);
        if (tick <= ema) revert("could not build positive skew");
    }

    function _swapOneForZero(PoolSwapTest router, PoolKey memory key, int256 amount) internal {
        router.swap(
            key,
            SwapParams({zeroForOne: false, amountSpecified: amount, sqrtPriceLimitX96: TickMath.MAX_SQRT_PRICE - 1}),
            PoolSwapTest.TestSettings({takeClaims: false, settleUsingBurn: false}),
            Constants.ZERO_BYTES
        );
    }

    function _swapZeroForOne(PoolSwapTest router, PoolKey memory key, int256 amount) internal {
        router.swap(
            key,
            SwapParams({zeroForOne: true, amountSpecified: amount, sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1}),
            PoolSwapTest.TestSettings({takeClaims: false, settleUsingBurn: false}),
            Constants.ZERO_BYTES
        );
    }

    function _logAndWrite(SmokeOutcome memory out, uint24 baseFee) internal {
        PoolId poolId = out.key.toId();
        console2.log("token0", Currency.unwrap(out.key.currency0));
        console2.log("token1", Currency.unwrap(out.key.currency1));
        console2.log("poolId", vm.toString(PoolId.unwrap(poolId)));
        console2.log("base_fee_e6", baseFee);
        console2.log("fee_toxic_e6", out.feeToxic);
        console2.log("fee_rebalance_e6", out.feeRebal);
        console2.log("quoted_toxic", out.quotedToxic);
        console2.log("quoted_rebalance", out.quotedRebal);
        console2.log("tick", out.tick);
        console2.log("ema", out.ema);
        _writeLiveRecord(out, baseFee, poolId);
    }

    function _sortCurrencies(address tokenA, address tokenB)
        internal
        pure
        returns (Currency currency0, Currency currency1)
    {
        if (tokenA < tokenB) {
            return (Currency.wrap(tokenA), Currency.wrap(tokenB));
        }
        return (Currency.wrap(tokenB), Currency.wrap(tokenA));
    }

    function _lastSwapFee(AESFHook hook, PoolId poolId) internal view returns (uint24 fee) {
        (,,,,,,,,, fee,,) = hook.poolStates(poolId);
    }

    function _writeLiveRecord(SmokeOutcome memory out, uint24 baseFee, PoolId poolId) private {
        string memory json = string.concat(
            "{\n",
            '  "network": "sepolia",\n',
            '  "mode": "live_broadcast",\n',
            '  "aesf_hook": "',
            vm.toString(SepoliaDeployment.AESF_HOOK),
            '",\n',
            '  "currency0": "',
            vm.toString(Currency.unwrap(out.key.currency0)),
            '",\n',
            '  "currency1": "',
            vm.toString(Currency.unwrap(out.key.currency1)),
            '",\n',
            '  "pool_id": "',
            vm.toString(PoolId.unwrap(poolId)),
            '",\n',
            '  "base_fee_e6": ',
            vm.toString(baseFee),
            ",\n",
            '  "fee_toxic_e6": ',
            vm.toString(out.feeToxic),
            ",\n",
            '  "fee_rebalance_e6": ',
            vm.toString(out.feeRebal),
            ",\n",
            '  "quoted_toxic_e6": ',
            vm.toString(out.quotedToxic),
            ",\n",
            '  "quoted_rebalance_e6": ',
            vm.toString(out.quotedRebal),
            ",\n",
            '  "post_smoke_tick": ',
            vm.toString(out.tick),
            ",\n",
            '  "post_smoke_ema": ',
            vm.toString(out.ema),
            ",\n",
            '  "disclaimer": "Test pool on Sepolia - fee pips only, not LP profit."\n',
            "}\n"
        );
        vm.writeFile("docs/sepolia_live_smoke.json", json);
    }
}
