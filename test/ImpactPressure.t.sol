// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {ImpactPressure} from "../src/libraries/ImpactPressure.sol";

contract ImpactPressureTest is Test {
    function test_ingestBlockDelta_decays_prior() public pure {
        int24 p = ImpactPressure.ingestBlockDelta(100, 10);
        assertLt(p, 110);
        assertGt(p, 90);
    }
}
