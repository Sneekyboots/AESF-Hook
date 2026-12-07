// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";

/// @notice Canonical v4 PoolManager addresses (https://docs.uniswap.org/contracts/v4/deployments).
library ChainConfig {
    address internal constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    uint256 internal constant MAINNET = 1;
    uint256 internal constant SEPOLIA = 11_155_111;

    error UnsupportedChain(uint256 chainId);

    function poolManager(uint256 chainId) internal pure returns (IPoolManager) {
        if (chainId == MAINNET) {
            return IPoolManager(0x000000000004444c5dc75cB358380D2e3dE08A90);
        }
        if (chainId == SEPOLIA) {
            return IPoolManager(0xE03A1074c86CFeDd5C142C4F04F1a1536e203543);
        }
        revert UnsupportedChain(chainId);
    }
}
