// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {PoolManager} from "@uniswap/v4-core/src/PoolManager.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {HookMiner} from "v4-hooks-public/src/utils/HookMiner.sol";
// import {HookMiner} from "@uniswap/v4-hooks-public/src/utils/HookMiner.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {AESFSmoothingModule} from "../src/AESFSmoothingModule.sol";

/// @notice Full local prototype: PoolManager + mined AESFHook. Use with Anvil.
/// forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
contract DeployLocal is Script {
    address internal constant HOOK_CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    function run() external returns (IPoolManager manager, AESFHook hook, AESFSmoothingModule smoothing) {
        uint256 deployerKey =
            vm.envOr("ANVIL_DEFAULT_KEY", uint256(0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80));
        address deployer = vm.addr(deployerKey);

        vm.startBroadcast(deployerKey);

        manager = new PoolManager(deployer);
        (hook, smoothing) = _deployHook(HOOK_CREATE2_DEPLOYER, manager);

        vm.stopBroadcast();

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

    function _deployHook(address create2Deployer, IPoolManager manager)
        private
        returns (AESFHook hook, AESFSmoothingModule smoothing)
    {
        uint160 flags = uint160(
            Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG | Hooks.AFTER_INITIALIZE_FLAG
                | Hooks.AFTER_SWAP_RETURNS_DELTA_FLAG
        );

        smoothing = new AESFSmoothingModule(manager);

        // Explicit addresses — avoids the "expected 0 types, got 1" encoder mismatch
        bytes memory args = abi.encode(address(manager), address(smoothing));

        (address expected, bytes32 salt) = HookMiner.find(create2Deployer, flags, type(AESFHook).creationCode, args);

        hook = new AESFHook{salt: salt}(IPoolManager(address(manager)), AESFSmoothingModule(address(smoothing)));
        require(address(hook) == expected, "hook address mismatch");
    }
}
