// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {HookMiner} from "@uniswap/v4-periphery/test/shared/HookMiner.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {AESFSmoothingModule} from "../src/AESFSmoothingModule.sol";

/// @notice Deploy AESFHook against an existing PoolManager (testnet/mainnet).
/// Env: PRIVATE_KEY, POOL_MANAGER
contract DeployAESF is Script {
    address internal constant HOOK_CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    function run() external returns (AESFHook hook, AESFSmoothingModule smoothing) {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        IPoolManager manager = IPoolManager(vm.envAddress("POOL_MANAGER"));

        uint160 flags = uint160(
            Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG | Hooks.AFTER_INITIALIZE_FLAG
                | Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG
        );

        vm.startBroadcast(deployerKey);
        smoothing = new AESFSmoothingModule(manager);
        bytes memory args = abi.encode(manager, smoothing);
        (address expected, bytes32 salt) =
            HookMiner.find(HOOK_CREATE2_DEPLOYER, flags, type(AESFHook).creationCode, args);
        hook = new AESFHook{salt: salt}(manager, smoothing);
        vm.stopBroadcast();
        require(address(hook) == expected, "hook address mismatch");

        console2.log("AESFHook", address(hook));
        console2.log("AESFSmoothingModule", address(smoothing));
        console2.log("PoolManager", address(manager));
    }
}
