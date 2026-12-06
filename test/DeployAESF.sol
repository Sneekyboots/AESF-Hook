// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {HookMiner} from "@uniswap/v4-periphery/test/shared/HookMiner.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {AESFSmoothingModule} from "../src/AESFSmoothingModule.sol";
import {HookFlags} from "./HookFlags.sol";

library DeployAESF {
    function deployHook(IPoolManager manager) internal returns (AESFHook hook) {
        (hook,) = deployHookAndSmoothing(manager, address(this));
    }

    function deployHookAndSmoothing(IPoolManager manager, address create2Deployer)
        internal
        returns (AESFHook hook, AESFSmoothingModule smoothing)
    {
        smoothing = new AESFSmoothingModule(manager);
        bytes memory constructorArgs = abi.encode(manager, smoothing);
        (address expected, bytes32 salt) =
            HookMiner.find(create2Deployer, HookFlags.aesf(), type(AESFHook).creationCode, constructorArgs);
        hook = new AESFHook{salt: salt}(manager, smoothing);
        require(address(hook) == expected, "AESFHook: address mismatch");
    }
}
