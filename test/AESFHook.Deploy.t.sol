// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {AESFSmoothingModule} from "../src/AESFSmoothingModule.sol";
import {DeployAESF} from "./DeployAESF.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";

/// @notice Deploy path tests (fast `deployCodeTo` vs CREATE2 mining).
contract AESFHookDeployTest is Test, Deployers {
    function test_fast_deploy_matches_hook_flags() public {
        deployFreshManagerAndRouters();
        AESFHook hook = DeployAESF.deployHookFast(manager);
        assertEq(hook.hookFlags(), HookFlags.aesf());
    }

    function test_mined_deploy_satisfies_flag_bits() public {
        deployFreshManagerAndRouters();
        (AESFHook hook, AESFSmoothingModule smoothing) = DeployAESF.deployHookMined(manager);
        assertEq(address(hook.smoothing()), address(smoothing));
        assertEq(uint160(address(hook)) & uint160(Hooks.ALL_HOOK_MASK), HookFlags.aesf());
    }
}
