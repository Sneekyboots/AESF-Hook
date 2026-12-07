// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

/// @notice Canonical AESF-H Sepolia deployment (see deployments/11155111.json).
library SepoliaDeployment {
    uint256 internal constant CHAIN_ID = 11_155_111;
    address internal constant POOL_MANAGER = 0xE03A1074c86CFeDd5C142C4F04F1a1536e203543;
    address internal constant AESF_HOOK = 0x1Ee8E7c8F3C71b50d4fD9Fdbc2829E817cCD50C4;
    address internal constant AESF_SMOOTHING = 0x1Fb5ED2cEc9ebF7307797979eA6FA9cCAd2448ec;
}
