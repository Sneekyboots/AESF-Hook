// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Vm} from "forge-std/Vm.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {HookMiner} from "v4-hooks-public/src/utils/HookMiner.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {AESFSmoothingModule} from "../src/AESFSmoothingModule.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";

/// @notice Test helpers aligned with Uniswap Hook Incubator / Atrium patterns:
/// - `deployHookFast`: `vm.deployCodeTo` at a flag-encoded address (fast iteration).
/// - `deployHookMined`: CREATE2 `HookMiner` (matches mainnet deploy path).
library DeployAESF {
    Vm private constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    function deployHook(IPoolManager manager) internal returns (AESFHook hook) {
        hook = deployHookFast(manager);
    }

    /// @dev Atrium-style fast hook deploy for unit/integration tests.
    function deployHookFast(IPoolManager manager) internal returns (AESFHook hook) {
        AESFSmoothingModule smoothing = new AESFSmoothingModule(manager);
        uint160 flags = HookFlags.aesf();
        address hookAddr = address(uint160(flags));
        bytes memory args = abi.encode(manager, smoothing);
        _deployCodeTo("AESFHook.sol:AESFHook", args, hookAddr);
        hook = AESFHook(hookAddr);
        Hooks.validateHookPermissions(IHooks(address(hook)), hook.getHookPermissions());
    }

    function _deployCodeTo(string memory what, bytes memory args, address where) private {
        bytes memory creationCode = vm.getCode(what);
        vm.etch(where, abi.encodePacked(creationCode, args));
        (bool success, bytes memory runtimeBytecode) = where.call("");
        require(success, "deployCodeTo failed");
        vm.etch(where, runtimeBytecode);
    }

    function deployHookMined(IPoolManager manager, address create2Deployer)
        internal
        returns (AESFHook hook, AESFSmoothingModule smoothing)
    {
        smoothing = new AESFSmoothingModule(manager);
        bytes memory constructorArgs = abi.encode(manager, smoothing);
        (address expected, bytes32 salt) =
            HookMiner.find(create2Deployer, HookFlags.aesf(), type(AESFHook).creationCode, constructorArgs);
        hook = new AESFHook{salt: salt}(manager, smoothing);
        require(address(hook) == expected, "AESFHook: address mismatch");
        Hooks.validateHookPermissions(IHooks(address(hook)), hook.getHookPermissions());
    }

    /// @dev Mine with `address(this)` as CREATE2 deployer (test contract context).
    function deployHookMined(IPoolManager manager) internal returns (AESFHook hook, AESFSmoothingModule smoothing) {
        (hook, smoothing) = deployHookMined(manager, address(this));
    }
}
