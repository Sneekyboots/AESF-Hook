// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {HookMiner} from "v4-hooks-public/src/utils/HookMiner.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {AESFSmoothingModule} from "../src/AESFSmoothingModule.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {ChainConfig} from "./ChainConfig.sol";

/// @notice Deploy AESFHook + smoothing module against an existing v4 PoolManager.
/// @dev Sepolia / mainnet PoolManagers: see `ChainConfig` or https://docs.uniswap.org/contracts/v4/deployments
///
/// CLI:
///   --private-key   — deployer (pays gas; becomes hook `owner`). Use `make deploy-sepolia` (normalizes 0x).
/// Env:
///   POOL_MANAGER    — optional override; defaults to known address for chainId
///
/// Example (Sepolia):
///   forge script script/DeployAESF.s.sol --rpc-url $SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
contract DeployAESF is Script {
    function run() external returns (AESFHook hook, AESFSmoothingModule smoothing) {
        address managerAddr = vm.envOr("POOL_MANAGER", address(ChainConfig.poolManager(block.chainid)));
        IPoolManager manager = IPoolManager(managerAddr);

        vm.startBroadcast();
        address deployer = msg.sender;

        smoothing = new AESFSmoothingModule(manager);
        bytes memory args = abi.encode(address(manager), address(smoothing));
        (address expected, bytes32 salt) =
            HookMiner.find(ChainConfig.CREATE2_DEPLOYER, HookFlags.aesf(), type(AESFHook).creationCode, args);
        hook = new AESFHook{salt: salt}(manager, smoothing);

        vm.stopBroadcast();

        require(address(hook) == expected, "hook address mismatch");
        Hooks.validateHookPermissions(IHooks(address(hook)), hook.getHookPermissions());

        console2.log("chainId", block.chainid);
        console2.log("deployer", deployer);
        console2.log("PoolManager", managerAddr);
        console2.log("AESFSmoothingModule", address(smoothing));
        console2.log("AESFHook", address(hook));
        console2.log("hookFlags", hook.hookFlags());
        console2.log("salt", vm.toString(salt));

        _writeDeploymentRecord(deployer, managerAddr, address(hook), address(smoothing), salt);
    }

    function _writeDeploymentRecord(
        address deployer,
        address poolManager,
        address aesfHook,
        address smoothing,
        bytes32 salt
    ) private {
        string memory json = string.concat(
            "{\n",
            '  "chainId": ',
            vm.toString(block.chainid),
            ",\n",
            '  "poolManager": "',
            vm.toString(poolManager),
            '",\n',
            '  "aesfHook": "',
            vm.toString(aesfHook),
            '",\n',
            '  "aesfSmoothing": "',
            vm.toString(smoothing),
            '",\n',
            '  "deployer": "',
            vm.toString(deployer),
            '",\n',
            '  "hookSalt": "',
            vm.toString(salt),
            "\"\n",
            "}\n"
        );
        vm.writeFile(string.concat("deployments/", vm.toString(block.chainid), ".json"), json);
    }
}
