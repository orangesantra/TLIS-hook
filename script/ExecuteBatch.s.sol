// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/TLISHook.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "v4-core/types/PoolId.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";

contract ExecuteBatch is Script {
    using PoolIdLibrary for PoolKey;

    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address hookAddress = vm.envAddress("TLIS_HOOK");
        address deployer = vm.addr(deployerKey);

        console.log("=== Execute Batch Script ===");
        console.log("Hook address:", hookAddress);
        console.log("Executor address:", deployer);
        console.log("");

        TLISHook hook = TLISHook(payable(hookAddress));

        // Check keeper status
        uint256 keeperBond = hook.s_keeperBonds(deployer);
        console.log("Your keeper bond:", keeperBond, "wei");
        
        if (keeperBond == 0) {
            console.log("ERROR: You are not registered as a keeper!");
            return;
        }
        console.log("");

        // Create the same pool key used in submitIntent
        PoolKey memory testPoolKey = PoolKey({
            currency0: Currency.wrap(address(0)),
            currency1: Currency.wrap(address(1)),
            fee: 3000,
            tickSpacing: 60,
            hooks: hook
        });

        PoolId poolId = testPoolKey.toId();
        uint256 currentBatchId = hook.getCurrentBatchId(poolId);
        
        console.log("Pool ID:", vm.toString(PoolId.unwrap(poolId)));
        console.log("Current Batch ID:", currentBatchId);
        
        // Execute batch 5901543 (submitted at 18:15:52 with drand)
        uint256 batchToExecute = 5901543;
        console.log("Attempting to execute Batch ID:", batchToExecute);
        console.log("");

        // Get batch info
        uint256 intentCount = hook.getBatchIntentCount(poolId, batchToExecute);
        console.log("Intents in batch:", intentCount);
        
        if (intentCount == 0) {
            console.log("No intents to execute!");
            return;
        }

        // Check if batch is ready
        console.log("Current block timestamp:", block.timestamp);
        
        console.log("");
        console.log("Preparing to execute batch...");

        vm.startBroadcast(deployerKey);

        try hook.executeBatch(poolId, batchToExecute) {
            console.log("");
            console.log("SUCCESS! Batch executed!");
            console.log("Check the transaction for settlement details");
        } catch Error(string memory reason) {
            console.log("");
            console.log("Execution failed:", reason);
        } catch (bytes memory lowLevelData) {
            console.log("");
            console.log("Execution failed with low-level error");
            console.logBytes(lowLevelData);
        }

        vm.stopBroadcast();
    }
}
