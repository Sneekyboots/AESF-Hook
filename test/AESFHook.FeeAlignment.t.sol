// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {DeployAESF} from "./DeployAESF.sol";

/// @notice Trust test: fee charged in beforeSwap matches getFee on the same block (same tick).
contract AESFHookFeeAlignmentTest is Test, Deployers {
    AESFHook internal hook;

    function setUp() public {
        deployFreshManagerAndRouters();
        hook = DeployAESF.deployHook(manager);
        deployMintAndApprove2Currencies();
        (key,) = initPoolAndAddLiquidity(
            currency0, currency1, IHooks(address(hook)), LPFeeLibrary.DYNAMIC_FEE_FLAG, SQRT_PRICE_1_1
        );
    }

    function test_getFee_matches_lastSwapFee_same_block() public {
        swap(key, false, -1e16, ZERO_BYTES);
        vm.roll(block.number + 1);

        uint24 quoted = hook.getFee(key, true);
        swap(key, true, -1e14, ZERO_BYTES);

        (,,,,,,,,, uint24 lastFee,,) = hook.poolStates(key.toId());
        assertEq(lastFee, quoted, "beforeSwap fee must match prior getFee on same block");
    }
}
