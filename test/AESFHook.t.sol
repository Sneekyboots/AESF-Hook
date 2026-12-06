// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolConfig} from "../src/types/AESFTypes.sol";
import {AESFConfig} from "../src/libraries/AESFConfig.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {DeployAESF} from "./DeployAESF.sol";

contract AESFHookTest is Test, Deployers {
    using StateLibrary for IPoolManager;
    using LPFeeLibrary for uint24;

    AESFHook internal hook;

    function setUp() public {
        deployFreshManagerAndRouters();
        hook = DeployAESF.deployHook(manager);
        deployMintAndApprove2Currencies();
        (key,) = initPoolAndAddLiquidity(
            currency0, currency1, IHooks(address(hook)), LPFeeLibrary.DYNAMIC_FEE_FLAG, SQRT_PRICE_1_1
        );
    }

    function test_getFee_returns_both_directions() public view {
        (uint24 zfo, uint24 ofz) = hook.getFee(key);
        assertGt(zfo, 0);
        assertGt(ofz, 0);
        assertEq(hook.getFee(key, true), zfo);
        assertEq(hook.getFee(key, false), ofz);
    }

    function test_getPoolSnapshot() public view {
        (int24 tick, int24 ema, int24 pressure, uint24 f0, uint24 f1, uint256 r0, uint256 r1) =
            hook.getPoolSnapshot(key);
        (uint24 zfo, uint24 ofz) = hook.getFee(key);
        assertEq(f0, zfo);
        assertEq(f1, ofz);
        assertEq(tick, _currentTick(key.toId()));
        assertEq(r0, 0);
        assertEq(r1, 0);
        tick;
        ema;
        pressure;
    }

    function test_skew_reducing_fee_lower_than_worsening_side() public {
        swap(key, false, -1e16, ZERO_BYTES);
        vm.roll(block.number + 1);
        (uint24 feeZeroForOne, uint24 feeOneForZero) = hook.getFee(key);
        assertLt(feeZeroForOne, feeOneForZero);
    }

    function test_setPoolConfig_reverts_invalid() public {
        PoolConfig memory bad = hook.defaultConfig();
        bad.minFeeE6 = 5000;
        vm.expectRevert(AESFConfig.InvalidConfig.selector);
        hook.setPoolConfig(key.toId(), bad);
    }

    function test_smoothing_module_wired_and_readable() public view {
        assertEq(hook.smoothing().hook(), address(hook));
        (,,,,, uint256 r0, uint256 r1) = hook.getPoolSnapshot(key);
        assertEq(r0, 0);
        assertEq(r1, 0);
    }

    function test_dripToLps_noop_without_reserves() public {
        hook.dripToLps(key);
    }

    function _currentTick(PoolId poolId) internal view returns (int24 tick) {
        (, tick,,) = manager.getSlot0(poolId);
    }
}
