// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {TLISHook} from "../src/TLISHook.sol";
import {DrandOracle} from "../src/DrandOracle.sol";
import {PoolKey} from "lib/v4-periphery/lib/v4-core/src/types/PoolKey.sol";
import {Currency} from "lib/v4-periphery/lib/v4-core/src/types/Currency.sol";
import {IHooks} from "lib/v4-periphery/lib/v4-core/src/interfaces/IHooks.sol";
import {PoolId, PoolIdLibrary} from "lib/v4-periphery/lib/v4-core/src/types/PoolId.sol";

contract ExecuteEncryptedIntent is Script {
    using PoolIdLibrary for PoolKey;

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address hookAddress = vm.envAddress("TLIS_HOOK");
        address oracleAddress = vm.envAddress("DRAND_ORACLE");
        address usdcAddress = vm.envAddress("TEST_USDC");
        address wethAddress = vm.envAddress("TEST_WETH");
        
        // Read saved values
        uint256 batchId = vm.envUint("BATCH_ID");
        uint256 drandRound = vm.envUint("DRAND_ROUND");
        bytes32 randomness = vm.envBytes32("RANDOMNESS");

        TLISHook hook = TLISHook(hookAddress);
        DrandOracle oracle = DrandOracle(oracleAddress);

        vm.startBroadcast(deployerPrivateKey);

        console2.log("=== EXECUTE ENCRYPTED INTENT ===\n");

        // Create pool key
        PoolKey memory key = PoolKey({
            currency0: Currency.wrap(address(usdcAddress)),
            currency1: Currency.wrap(address(wethAddress)),
            fee: 3000,
            tickSpacing: 60,
            hooks: IHooks(hookAddress)
        });
        PoolId poolId = key.toId();

        // Check batch
        (
            uint256 startTime,
            uint256 endTime,
            ,
            uint256 totalIntents,
            bool executed,
            
        ) = hook.getBatchInfo(poolId, batchId);
        
        console2.log("Batch ID:", batchId);
        console2.log("Total Intents:", totalIntents);
        console2.log("Already Executed:", executed);
        console2.log("Unlock Time:", endTime + 60);
        console2.log("Current Time:", block.timestamp);
        
        if (executed) {
            console2.log("\nERROR: Batch already executed!");
            vm.stopBroadcast();
            return;
        }
        
        if (totalIntents == 0) {
            console2.log("\nERROR: No intents in batch!");
            vm.stopBroadcast();
            return;
        }

        // Submit randomness
        console2.log("\nSubmitting randomness...");
        console2.log("Drand Round:", drandRound);
        console2.log("Randomness:");
        console2.logBytes32(randomness);
        
        oracle.submitRandomness(drandRound, randomness);
        console2.log("Randomness submitted!");

        // Verify
        bytes32 stored = oracle.getRandomness(drandRound);
        require(stored == randomness, "Randomness mismatch!");
        console2.log("Verified stored randomness matches\n");

        // Execute batch
        console2.log("Executing batch...");
        hook.executeBatch(poolId, batchId);
        console2.log("Batch executed!\n");

        // Check balances
        uint256 usdcBalance = hook.getUserBalance(msg.sender, Currency.wrap(usdcAddress));
        uint256 wethBalance = hook.getUserBalance(msg.sender, Currency.wrap(wethAddress));
        
        console2.log("=== FINAL BALANCES ===");
        console2.log("USDC:", usdcBalance / 10**6);
        console2.log("WETH:", wethBalance / 10**18);
        
        console2.log("\nSUCCESS! Check if USDC balance increased from swap");

        vm.stopBroadcast();
    }
}
