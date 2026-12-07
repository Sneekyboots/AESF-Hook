// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test, console2} from "forge-std/Test.sol";
import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {PoolSwapTest} from "@uniswap/v4-core/src/test/PoolSwapTest.sol";
import {PoolModifyLiquidityTest} from "@uniswap/v4-core/src/test/PoolModifyLiquidityTest.sol";
import {PoolModifyLiquidityTestNoChecks} from "@uniswap/v4-core/src/test/PoolModifyLiquidityTestNoChecks.sol";
import {SwapRouterNoChecks} from "@uniswap/v4-core/src/test/SwapRouterNoChecks.sol";
import {PoolDonateTest} from "@uniswap/v4-core/src/test/PoolDonateTest.sol";
import {PoolTakeTest} from "@uniswap/v4-core/src/test/PoolTakeTest.sol";
import {PoolClaimsTest} from "@uniswap/v4-core/src/test/PoolClaimsTest.sol";
import {PoolNestedActionsTest} from "@uniswap/v4-core/src/test/PoolNestedActionsTest.sol";
import {ActionsRouter} from "@uniswap/v4-core/src/test/ActionsRouter.sol";
import {AESFHook} from "../src/AESFHook.sol";
import {SepoliaDeployment} from "../script/SepoliaDeployment.sol";

/// @notice Fork Sepolia: pool on deployed AESFHook, toxic vs rebalance swaps, fee report JSON.
/// @dev Skipped unless `FORK_SEPOLIA=1` (set by `make sepolia-smoke-fork`). Default `forge test` needs no RPC.
contract AESFHookSepoliaSmokeTest is Test, Deployers {
    using LPFeeLibrary for uint24;
    using StateLibrary for IPoolManager;

    AESFHook internal hook;
    bool internal forked;
    uint24 internal baseFeeE6;

    modifier onlySepoliaFork() {
        if (!forked) vm.skip(true);
        _;
    }

    function setUp() public {
        // Set FORK_SEPOLIA=1 (see `make sepolia-smoke-fork`) so default `forge test` needs no RPC.
        if (vm.envOr("FORK_SEPOLIA", uint256(0)) == 0) return;
        string memory rpc = vm.envOr("SEPOLIA_RPC_URL", string(""));
        if (bytes(rpc).length == 0) return;

        vm.createSelectFork(rpc);
        if (block.chainid != SepoliaDeployment.CHAIN_ID) return;
        if (SepoliaDeployment.AESF_HOOK.code.length == 0) return;

        forked = true;
        hook = AESFHook(SepoliaDeployment.AESF_HOOK);
        baseFeeE6 = hook.defaultConfig().baseFeeE6;
    }

    /// @dev Attach routers to canonical Sepolia PoolManager (do not deploy a new manager).
    function _attachSepoliaManagerAndRouters() internal {
        manager = IPoolManager(SepoliaDeployment.POOL_MANAGER);
        swapRouter = new PoolSwapTest(manager);
        swapRouterNoChecks = new SwapRouterNoChecks(manager);
        modifyLiquidityRouter = new PoolModifyLiquidityTest(manager);
        modifyLiquidityNoChecks = new PoolModifyLiquidityTestNoChecks(manager);
        donateRouter = new PoolDonateTest(manager);
        takeRouter = new PoolTakeTest(manager);
        claimsRouter = new PoolClaimsTest(manager);
        nestedActionRouter = new PoolNestedActionsTest(manager);
        actionsRouter = new ActionsRouter(manager);
        feeController = makeAddr("feeController");
    }

    function test_sepolia_smoke_scenarios_and_write_report() public onlySepoliaFork {
        _attachSepoliaManagerAndRouters();
        deployMintAndApprove2Currencies();
        (key,) = initPoolAndAddLiquidity(
            currency0, currency1, IHooks(address(hook)), LPFeeLibrary.DYNAMIC_FEE_FLAG, SQRT_PRICE_1_1
        );
        seedMoreLiquidity(key, 50e18, 50e18);

        SmokeStats memory stats = _runSmokeSwaps(key.toId());
        _assertSmoke(stats);
        _writeReport(stats);
    }

    struct SmokeStats {
        uint24 avgToxic;
        uint24 avgRebal;
        uint24 feeToxic;
        uint24 feeRebal;
        uint24 feeZfo;
        uint24 feeOfz;
        uint256 aesfSum;
        uint256 staticSum;
        uint256 nSwaps;
        int24 tickAfterDrift;
        int24 ema;
    }

    function _runSmokeSwaps(PoolId poolId) internal returns (SmokeStats memory s) {
        int24 tickNow;
        for (uint256 g = 0; g < 12; g++) {
            swap(key, false, -8e17, ZERO_BYTES);
            (, tickNow,,) = manager.getSlot0(key.toId());
            if (tickNow > 0) break;
        }
        vm.roll(block.number + 1);
        vm.warp(block.timestamp + 900);

        (s.tickAfterDrift, s.ema, s.feeZfo, s.feeOfz) = _snapshotFees();
        assertGt(s.tickAfterDrift, s.ema, "positive skew after drift");
        assertLt(s.feeZfo, s.feeOfz, "discount on skew-reducing quote");

        uint256 toxicSum;
        uint256 rebalanceSum;
        uint256 nToxic;
        uint256 nRebalance;

        for (uint256 j = 0; j < 5; j++) {
            vm.roll(block.number + 1);
            uint24 quoted = hook.getFee(key, false);
            swap(key, false, -3e15, ZERO_BYTES);
            uint24 fee = _lastSwapFee(poolId);
            assertEq(fee, quoted, "toxic fee alignment");
            toxicSum += fee;
            nToxic++;
            if (j == 0) s.feeToxic = fee;
        }

        for (uint256 k = 0; k < 5; k++) {
            vm.roll(block.number + 1);
            uint24 quoted = hook.getFee(key, true);
            swap(key, true, -3e15, ZERO_BYTES);
            uint24 fee = _lastSwapFee(poolId);
            assertEq(fee, quoted, "rebalance fee alignment");
            rebalanceSum += fee;
            nRebalance++;
            if (k == 0) s.feeRebal = fee;
        }

        s.avgToxic = uint24(toxicSum / nToxic);
        s.avgRebal = uint24(rebalanceSum / nRebalance);
        s.nSwaps = nToxic + nRebalance;
        s.aesfSum = toxicSum + rebalanceSum;
        s.staticSum = s.nSwaps * baseFeeE6;
    }

    function _snapshotFees() internal view returns (int24 tick, int24 ema, uint24 feeZfo, uint24 feeOfz) {
        (tick, ema,, feeZfo, feeOfz,,) = hook.getPoolSnapshot(key);
    }

    function _assertSmoke(SmokeStats memory s) internal view {
        assertGt(s.avgToxic, s.avgRebal, "H1 toxic > rebalance");
        assertGt(s.avgToxic, baseFeeE6, "toxic above base");
        assertLt(s.avgRebal, baseFeeE6, "rebalance below base");
        assertLt(s.feeRebal, s.feeToxic, "paired legs");
        assertLt(s.feeZfo, s.feeOfz, "getFee discount on zfo when skew+");
    }

    function _lastSwapFee(PoolId poolId) internal view returns (uint24 fee) {
        (,,,,,,,,, fee,,) = hook.poolStates(poolId);
    }

    function _writeReport(SmokeStats memory s) private {
        int256 spread = int256(uint256(s.avgToxic)) - int256(uint256(s.avgRebal));
        uint256 vsStaticBps = ((s.aesfSum - s.staticSum) * 10_000) / s.staticSum;

        console2.log("base_fee_e6", baseFeeE6);
        console2.log("avg_toxic_fee_e6", s.avgToxic);
        console2.log("avg_rebalance_fee_e6", s.avgRebal);
        console2.log("directional_spread_pips", spread);
        string memory json = string.concat(
            "{\n",
            '  "network": "sepolia",\n',
            '  "mode": "fork_smoke",\n',
            '  "aesf_hook": "',
            vm.toString(SepoliaDeployment.AESF_HOOK),
            '",\n',
            '  "disclaimer": "Fee pips on test tokens - NOT LP profit, NOT LVR, NOT mainnet TVL.",\n',
            '  "base_fee_e6": ',
            vm.toString(baseFeeE6),
            ",\n",
            '  "swap_count": ',
            vm.toString(s.nSwaps),
            ",\n",
            '  "avg_toxic_leg_fee_e6": ',
            vm.toString(s.avgToxic),
            ",\n",
            '  "avg_rebalance_leg_fee_e6": ',
            vm.toString(s.avgRebal),
            ",\n",
            '  "directional_spread_pips": ',
            vm.toString(spread),
            ",\n",
            '  "aesf_vs_static_bps": ',
            vm.toString(vsStaticBps),
            ",\n",
            '  "post_drift_tick": ',
            vm.toString(s.tickAfterDrift),
            ",\n",
            '  "post_drift_ema": ',
            vm.toString(s.ema),
            ",\n",
            '  "interpretation": "On-chain premium on skew-worsening swaps and discount on rebalance; higher blended fee vs flat base is not LP profit."\n',
            "}\n"
        );
        vm.writeFile("docs/sepolia_smoke_results.json", json);
    }
}
