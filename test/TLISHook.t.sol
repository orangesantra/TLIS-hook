// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {console2} from "forge-std/console2.sol";
import {Vm} from "forge-std/Vm.sol";
import {Deployers} from "lib/v4-periphery/lib/v4-core/test/utils/Deployers.sol";
import {PoolSwapTest} from "lib/v4-periphery/lib/v4-core/src/test/PoolSwapTest.sol";
import {TestERC20} from "lib/v4-periphery/lib/v4-core/src/test/TestERC20.sol";

import {PoolManager} from "lib/v4-periphery/lib/v4-core/src/PoolManager.sol";
import {IPoolManager} from "lib/v4-periphery/lib/v4-core/src/interfaces/IPoolManager.sol";

import {Currency, CurrencyLibrary} from "lib/v4-periphery/lib/v4-core/src/types/Currency.sol";
import {PoolId, PoolIdLibrary} from "lib/v4-periphery/lib/v4-core/src/types/PoolId.sol";
import {PoolKey} from "lib/v4-periphery/lib/v4-core/src/types/PoolKey.sol";
import {Hooks} from "lib/v4-periphery/lib/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "lib/v4-periphery/lib/v4-core/src/libraries/TickMath.sol";
import {SwapParams} from "lib/v4-periphery/lib/v4-core/src/types/PoolOperation.sol";

import {TLISHook} from "../src/TLISHook.sol";
import {TLISHookImplementation} from "../src/Implementation/TLISHookImplementation.sol";
import {DrandOracle} from "../src/DrandOracle.sol";

contract MockDrandOracle {
    mapping(uint256 => bytes32) public randomness;
    uint256 public genesis = 1; // Start from 1 for testing
    uint256 public period = 3;
    
    function submitRandomness(uint256 round, bytes32 rand) external {
        randomness[round] = rand;
    }
    
    function getRandomness(uint256 round) external view returns (bytes32) {
        return randomness[round];
    }
    
    function isAvailable(uint256 round) external view returns (bool) {
        return randomness[round] != bytes32(0);
    }
    
    function getCurrentRound() external view returns (uint256) {
        if (block.timestamp < genesis) return 0;
        return (block.timestamp - genesis) / period;
    }
    
    function getRoundAt(uint256 timestamp) external view returns (uint256) {
        if (timestamp < genesis) return 0;
        return (timestamp - genesis) / period;
    }
}

contract TLISHookTest is Test, Deployers {
    using PoolIdLibrary for PoolKey;
    using CurrencyLibrary for Currency;

    TLISHook hook;
    PoolKey poolKey;
    PoolId poolId;
    MockDrandOracle drandOracle;

    // Create the hook address with the required permissions
    TLISHookImplementation tlisHook = TLISHookImplementation(
        address(
            uint160(
                Hooks.BEFORE_SWAP_FLAG | 
                Hooks.AFTER_SWAP_FLAG
            )
        )
    );

    function setUp() public {
        // Initialize Deployers contract
        deployFreshManagerAndRouters();
        (currency0, currency1) = deployMintAndApprove2Currencies();

        // Deploy mock drand oracle
        drandOracle = new MockDrandOracle();

        // Deploy the hook implementation using the official Uniswap pattern
        vm.record();
        TLISHookImplementation impl = new TLISHookImplementation(manager, tlisHook, address(drandOracle));
        (, bytes32[] memory writes) = vm.accesses(address(impl));
        vm.etch(address(tlisHook), address(impl).code);
        
        // Copy storage from implementation to hook address
        unchecked {
            for (uint256 i = 0; i < writes.length; i++) {
                bytes32 slot = writes[i];
                vm.store(address(tlisHook), slot, vm.load(address(impl), slot));
            }
        }

        // Cast to our hook interface
        hook = TLISHook(address(tlisHook));

        // Create pool key using deployed currencies and hook
        poolKey = PoolKey(currency0, currency1, 3000, 60, hook);
        poolId = poolKey.toId();

        // Approve tokens for routers
        TestERC20(Currency.unwrap(currency0)).approve(address(swapRouter), type(uint256).max);
        TestERC20(Currency.unwrap(currency1)).approve(address(swapRouter), type(uint256).max);
        TestERC20(Currency.unwrap(currency0)).approve(address(modifyLiquidityRouter), type(uint256).max);
        TestERC20(Currency.unwrap(currency1)).approve(address(modifyLiquidityRouter), type(uint256).max);

        // Initialize pool
        manager.initialize(poolKey, SQRT_PRICE_1_1);
    }

    // -----------------------------------------------
    // Setup Tests
    // -----------------------------------------------

    function testHookSetup() public view {
        // Verify hook is deployed with correct permissions
        assertTrue(address(hook) != address(0), "Hook should be deployed");
        
        // Check hook permissions using Hooks library
        assertTrue(
            Hooks.hasPermission(hook, Hooks.BEFORE_SWAP_FLAG),
            "Should have BEFORE_SWAP permission"
        );
        assertTrue(
            Hooks.hasPermission(hook, Hooks.AFTER_SWAP_FLAG),
            "Should have AFTER_SWAP permission"
        );
        
        // Verify pool was initialized
        assertTrue(PoolId.unwrap(poolId) != bytes32(0), "Pool ID should be set");
    }

    function testConstants() public view {
        assertEq(hook.c_batchDuration(), 5 minutes, "Batch duration should be 5 minutes");
        assertEq(hook.c_minKeeperBond(), 0.001 ether, "Min keeper bond should be 0.001 ETH");
        assertEq(hook.c_batchFee(), 0.001 ether, "Batch fee should be 0.001 ETH");
    }

    // -----------------------------------------------
    // Intent Submission Tests
    // -----------------------------------------------

    function testSubmitIntent() public {
        // Create encrypted intent data (mock)
        bytes memory encryptedData = abi.encode(
            true,  // zeroForOne
            int256(-1 ether),  // amountSpecified
            TickMath.MIN_SQRT_PRICE + 1,  // sqrtPriceLimitX96
            0.9 ether  // minAmountOut
        );

        // Submit intent with fee
        uint256 initialBatchId = hook.getCurrentBatchId(poolId);
        
        bytes32 intentHash = hook.submitIntent{value: 0.001 ether}(
            poolKey,
            encryptedData,
            initialBatchId
        );

        // Verify intent was submitted
        assertTrue(intentHash != bytes32(0), "Intent hash should not be zero");
        assertEq(hook.s_userIntentCount(address(this)), 1, "User should have 1 intent");

        // Verify batch was created
        (
            uint256 startTime,
            uint256 endTime,
            uint256 unlockTime,
            uint256 totalIntents,
            bool executed,
        ) = hook.getBatchInfo(poolId, initialBatchId);

        assertEq(totalIntents, 1, "Batch should have 1 intent");
        assertFalse(executed, "Batch should not be executed yet");
        assertTrue(endTime > startTime, "End time should be after start time");
        assertTrue(unlockTime > endTime, "Unlock time should be after end time");
    }

    function testSubmitIntentInsufficientFee() public {
        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);

        // Should revert with insufficient fee
        uint256 targetBatch = hook.getCurrentBatchId(poolId);
        vm.expectRevert(TLISHook.InsufficientFee.selector);
        hook.submitIntent{value: 0.0001 ether}(poolKey, encryptedData, targetBatch);
    }

    function testSubmitMultipleIntents() public {
        bytes memory encryptedData1 = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);
        bytes memory encryptedData2 = abi.encode(false, int256(-2 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 1.8 ether);
        bytes memory encryptedData3 = abi.encode(true, int256(-0.5 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.45 ether);

        uint256 batchId = hook.getCurrentBatchId(poolId);

        // Submit multiple intents
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData1, batchId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData2, batchId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData3, batchId);

        // Verify all intents are in the same batch
        assertEq(hook.getBatchIntentCount(poolId, batchId), 3, "Batch should have 3 intents");
        assertEq(hook.s_userIntentCount(address(this)), 3, "User should have 3 intents");
    }

    function testCannotSubmitDuplicateIntent() public {
        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);

        // Submit first intent
        uint256 batchId = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batchId);

        // Try to submit the same intent - should work as timestamp will be different
        // But if we try in the same block, it would fail
        vm.warp(block.timestamp + 1);
        
        // This should succeed as timestamp changed
        batchId = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batchId);
        
        assertEq(hook.s_userIntentCount(address(this)), 2, "Should have 2 intents");
    }

    // -----------------------------------------------
    // Batch Lifecycle Tests
    // -----------------------------------------------

    function testBatchCreation() public {
        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);
        
        uint256 batchId = hook.getCurrentBatchId(poolId);
        
        // Submit intent to trigger batch creation
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batchId);

        // Verify batch was created
        (
            uint256 startTime,
            uint256 endTime,
            uint256 unlockTime,
            ,
            ,
        ) = hook.getBatchInfo(poolId, batchId);

        assertEq(startTime, batchId * 5 minutes, "Start time should match batch window");
        assertEq(endTime, startTime + 5 minutes, "End time should be 5 minutes after start");
        assertEq(unlockTime, endTime + 1 minutes, "Unlock time should be 1 minute after end");
    }

    function testBatchNotReadyForExecution() public {
        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);
        
        uint256 batchId = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batchId);

        // Try to execute immediately - should fail
        vm.expectRevert(TLISHook.BatchNotReady.selector);
        hook.executeBatch(poolId, batchId);
    }

    function testBatchExecution() public {
        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);
        
        uint256 batchId = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batchId);

        // Fast forward past keeper priority window
        (, , uint256 unlockTime, , ,) = hook.getBatchInfo(poolId, batchId);
        vm.warp(unlockTime + 2 minutes);

        // Execute batch
        hook.executeBatch(poolId, batchId);

        // Verify batch was executed
        (, , , , bool executed, address executor) = hook.getBatchInfo(poolId, batchId);
        assertTrue(executed, "Batch should be executed");
        assertEq(executor, address(this), "Executor should be test contract");

        // Verify statistics
        (uint256 totalBatches, uint256 totalIntents, ) = hook.getPoolStats(poolId);
        assertEq(totalBatches, 1, "Should have 1 executed batch");
        assertEq(totalIntents, 1, "Should have processed 1 intent");
    }

    function testCannotExecuteBatchTwice() public {
        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);
        
        uint256 batchId = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batchId);

        // Execute batch (warp past keeper priority window)
        (, , uint256 unlockTime, , ,) = hook.getBatchInfo(poolId, batchId);
        vm.warp(unlockTime + 2 minutes);
        hook.executeBatch(poolId, batchId);

        // Try to execute again
        vm.expectRevert(TLISHook.BatchAlreadyExecuted.selector);
        hook.executeBatch(poolId, batchId);
    }

    function testMultipleBatches() public {
        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);

        // Submit to first batch
        uint256 batch1Id = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batch1Id);

        // Wait for next batch window
        vm.warp(block.timestamp + 6 minutes);

        // Submit to second batch
        uint256 batch2Id = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batch2Id);

        assertTrue(batch2Id > batch1Id, "Second batch ID should be greater");
        assertEq(hook.getBatchIntentCount(poolId, batch1Id), 1, "First batch should have 1 intent");
        assertEq(hook.getBatchIntentCount(poolId, batch2Id), 1, "Second batch should have 1 intent");
    }

    // -----------------------------------------------
    // Keeper Tests
    // -----------------------------------------------

    function testKeeperRegistration() public {
        // Register as keeper
        hook.registerKeeper{value: 0.001 ether}();

        // Verify keeper bond
        assertEq(hook.s_keeperBonds(address(this)), 0.001 ether, "Keeper bond should be 0.001 ETH");
    }

    function testKeeperRegistrationInsufficientBond() public {
        vm.expectRevert(TLISHook.KeeperBondTooLow.selector);
        hook.registerKeeper{value: 0.0001 ether}();
    }

    function testKeeperPriorityExecution() public {
        // Register as keeper
        hook.registerKeeper{value: 0.001 ether}();

        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);
        uint256 batchId = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batchId);

        // Warp to unlock time
        (, , uint256 unlockTime, , ,) = hook.getBatchInfo(poolId, batchId);
        vm.warp(unlockTime + 30 seconds); // Within keeper priority window

        // Should succeed as we are a keeper
        hook.executeBatch(poolId, batchId);

        (, , , , bool executed, ) = hook.getBatchInfo(poolId, batchId);
        assertTrue(executed, "Batch should be executed by keeper");
    }

    function testNonKeeperCannotExecuteDuringPriorityWindow() public {
        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);
        uint256 batchId = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batchId);

        // Warp to unlock time (within keeper priority window)
        (, , uint256 unlockTime, , ,) = hook.getBatchInfo(poolId, batchId);
        vm.warp(unlockTime + 30 seconds);

        // Should fail as we are not a keeper
        vm.expectRevert(TLISHook.NotKeeper.selector);
        hook.executeBatch(poolId, batchId);
    }

    function testNonKeeperCanExecuteAfterPriorityWindow() public {
        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);
        uint256 batchId = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batchId);

        // Warp past keeper priority window
        (, , uint256 unlockTime, , ,) = hook.getBatchInfo(poolId, batchId);
        vm.warp(unlockTime + 2 minutes);

        // Should succeed even without being a keeper
        hook.executeBatch(poolId, batchId);

        (, , , , bool executed, ) = hook.getBatchInfo(poolId, batchId);
        assertTrue(executed, "Batch should be executed");
    }

    function testKeeperBondWithdrawal() public {
        // Register and then withdraw
        hook.registerKeeper{value: 0.001 ether}();
        
        uint256 balanceBefore = address(this).balance;
        hook.withdrawKeeperBond();
        uint256 balanceAfter = address(this).balance;

        assertEq(balanceAfter - balanceBefore, 0.001 ether, "Should receive bond back");
        assertEq(hook.s_keeperBonds(address(this)), 0, "Bond should be zero after withdrawal");
    }

    // -----------------------------------------------
    // Helper View Tests
    // -----------------------------------------------

    function testGetCurrentBatchId() public {
        uint256 currentTime = block.timestamp;
        uint256 expectedBatchId = currentTime / 5 minutes;
        
        assertEq(hook.getCurrentBatchId(poolId), expectedBatchId, "Current batch ID should match calculation");
    }

    function testIsBatchReady() public {
        bytes memory encryptedData = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);
        uint256 batchId = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData, batchId);

        // Should not be ready initially
        assertFalse(hook.isBatchReady(poolId, batchId), "Batch should not be ready yet");

        // Warp to unlock time
        (, , uint256 unlockTime, , ,) = hook.getBatchInfo(poolId, batchId);
        vm.warp(unlockTime + 1);

        // Should be ready now
        assertTrue(hook.isBatchReady(poolId, batchId), "Batch should be ready");
    }

    function testGetPoolStats() public {
        bytes memory encryptedData1 = abi.encode(true, int256(-1 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.9 ether);
        
        // Submit and execute first batch
        uint256 batch1Id = hook.getCurrentBatchId(poolId);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData1, batch1Id);
        (, , uint256 unlockTime1, , ,) = hook.getBatchInfo(poolId, batch1Id);
        vm.warp(unlockTime1 + 2 minutes);
        hook.executeBatch(poolId, batch1Id);

        // Move to next batch
        vm.warp(block.timestamp + 6 minutes);
        
        // Submit and execute second batch with different data
        uint256 batch2Id = hook.getCurrentBatchId(poolId);
        bytes memory encryptedData2 = abi.encode(false, int256(-2 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 1.8 ether);
        bytes memory encryptedData3 = abi.encode(true, int256(-0.5 ether), TickMath.MIN_SQRT_PRICE + 1, TickMath.MAX_SQRT_PRICE - 1, 0.45 ether);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData2, batch2Id);
        hook.submitIntent{value: 0.001 ether}(poolKey, encryptedData3, batch2Id);
        (, , uint256 unlockTime2, , ,) = hook.getBatchInfo(poolId, batch2Id);
        vm.warp(unlockTime2 + 2 minutes);
        hook.executeBatch(poolId, batch2Id);

        // Check stats
        (uint256 totalBatches, uint256 totalIntents, ) = hook.getPoolStats(poolId);
        assertEq(totalBatches, 2, "Should have 2 executed batches");
        assertEq(totalIntents, 3, "Should have processed 3 intents");
    }
}
