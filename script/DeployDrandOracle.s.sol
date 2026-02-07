// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/DrandOracle.sol";

contract DeployDrandOracle is Script {
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);

        console.log("=== Deploying DrandOracle ===");
        console.log("Deployer:", deployer);
        console.log("Deployer balance:", deployer.balance);
        console.log("");

        // drand Quicknet parameters
        // Genesis time: 1692803367 (August 23, 2023)
        // Round time: 3 seconds
        uint256 genesisTime = 1692803367;
        address relayer = deployer; // Deployer will be relayer initially

        console.log("Drand Network: Quicknet");
        console.log("Genesis Time:", genesisTime);
        console.log("Round Duration: 3 seconds");
        console.log("Relayer:", relayer);
        console.log("");

        vm.startBroadcast(deployerKey);

        DrandOracle oracle = new DrandOracle(relayer, genesisTime);

        vm.stopBroadcast();

        console.log("DrandOracle deployed at:", address(oracle));
        console.log("");
        
        // Calculate current and example rounds
        uint256 currentRound = oracle.getCurrentRound();
        console.log("Current drand round:", currentRound);
        console.log("Example: Round at timestamp", block.timestamp + 300, "=", oracle.getRoundAt(block.timestamp + 300));
        console.log("");
        
        console.log("=== Next Steps ===");
        console.log("1. Update .env with DRAND_ORACLE address");
        console.log("2. Redeploy TLISHook with this oracle address");
        console.log("3. Run relayer to submit randomness values");
        console.log("   Oracle address:", address(oracle));
    }
}
