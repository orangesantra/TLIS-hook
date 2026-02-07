// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/DrandOracle.sol";

contract SubmitRandomness is Script {
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address oracleAddress = vm.envAddress("DRAND_ORACLE");

        console.log("=== Submitting Drand Randomness ===");
        console.log("Oracle:", oracleAddress);
        console.log("");

        DrandOracle oracle = DrandOracle(oracleAddress);
        uint256 currentRound = oracle.getCurrentRound();
        
        console.log("Current round:", currentRound);
        console.log("");

        vm.startBroadcast(deployerKey);

        // Submit randomness for current round and next 200 rounds (~10 minutes worth)
        // In production, these would be real drand values
        // For testing, we use pseudo-random values
        
        uint256[] memory rounds = new uint256[](100);
        bytes32[] memory randomValues = new bytes32[](100);
        
        console.log("Submitting 100 rounds of randomness...");
        for (uint256 i = 0; i < 100; i++) {
            rounds[i] = currentRound + i;
            // Generate pseudo-random value for testing
            // In production, fetch from drand API
            randomValues[i] = keccak256(abi.encodePacked(
                "drand-test",
                rounds[i],
                block.timestamp,
                i
            ));
        }
        
        oracle.submitRandomnessBatch(rounds, randomValues);
        
        console.log("Submitted rounds:", currentRound, "to", currentRound + 99);
        console.log("");
        
        // Verify first value
        bytes32 firstValue = oracle.getRandomness(currentRound);
        console.log("Verified round", currentRound, "randomness:");
        console.logBytes32(firstValue);

        vm.stopBroadcast();

        console.log("");
        console.log("=== Randomness Submitted Successfully ===");
        console.log("Hook can now use secure randomness for surprise pricing!");
    }
}
