// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolManager} from "@uniswap/v4-core/src/PoolManager.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {HookMiner} from "v4-hooks-public/src/utils/HookMiner.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {AESFSmoothingModule} from "../src/AESFSmoothingModule.sol";
import {HookFlags} from "../src/libraries/HookFlags.sol";
import {ChainConfig} from "./ChainConfig.sol";

/// @notice Local prototype: PoolManager + mined AESFHook (same mining path as testnet).
/// forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
contract DeployLocal is Script {
    function run() external returns (IPoolManager manager, AESFHook hook, AESFSmoothingModule smoothing) {
        uint256 deployerKey =
            vm.envOr("ANVIL_DEFAULT_KEY", uint256(0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80));
        address deployer = vm.addr(deployerKey);

        vm.startBroadcast(deployerKey);

        manager = new PoolManager(deployer);
        (hook, smoothing) = _deployHook(manager);

        vm.stopBroadcast();

        Hooks.validateHookPermissions(IHooks(address(hook)), hook.getHookPermissions());

        console2.log("PoolManager", address(manager));
        console2.log("AESFHook", address(hook));
        console2.log("AESFSmoothingModule", address(smoothing));
        console2.log("chainId", block.chainid);

        string memory json = string.concat(
            "{\n",
            '  "chainId": ',
            vm.toString(block.chainid),
            ",\n",
            '  "poolManager": "',
            vm.toString(address(manager)),
            '",\n',
            '  "aesfHook": "',
            vm.toString(address(hook)),
            '",\n',
            '  "aesfSmoothing": "',
            vm.toString(address(smoothing)),
            '",\n',
            '  "deployer": "',
            vm.toString(deployer),
            "\"\n",
            "}\n"
        );
        vm.writeFile(string.concat("deployments/", vm.toString(block.chainid), ".json"), json);
    }

    function _deployHook(IPoolManager manager) private returns (AESFHook hook, AESFSmoothingModule smoothing) {
        smoothing = new AESFSmoothingModule(manager);
        bytes memory args = abi.encode(address(manager), address(smoothing));
        (address expected, bytes32 salt) =
            HookMiner.find(ChainConfig.CREATE2_DEPLOYER, HookFlags.aesf(), type(AESFHook).creationCode, args);
        hook = new AESFHook{salt: salt}(manager, smoothing);
        require(address(hook) == expected, "hook address mismatch");
    }
}
