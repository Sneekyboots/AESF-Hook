// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {AESFConfig} from "../src/libraries/AESFConfig.sol";
import {PoolConfig} from "../src/types/AESFTypes.sol";

/// @dev External wrapper so tests can `expectRevert` on library validation.
contract AESFConfigHarness {
    function validate(PoolConfig calldata config) external pure {
        PoolConfig memory c = config;
        AESFConfig.validate(c);
    }
}
