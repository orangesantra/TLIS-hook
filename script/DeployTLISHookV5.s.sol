// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {TLISHook} from "../src/TLISHook.sol";
import {IPoolManager} from "lib/v4-periphery/lib/v4-core/src/interfaces/IPoolManager.sol";
import {Hooks} from "lib/v4-periphery/lib/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "lib/v4-periphery/src/utils/HookMiner.sol";

contract DeployTLISHookV5 is Script {
    // Foundry's deterministic CREATE2 deployer proxy
    address constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address poolManager = vm.envAddress("POOL_MANAGER");
        address drandOracle = vm.envAddress("DRAND_ORACLE");

        console2.log("=== DEPLOYING TLIS HOOK V5 (WITH TARGET BATCH) ===\n");
        console2.log("Deployer:", vm.addr(deployerPrivateKey));
        console2.log("PoolManager:", poolManager);
        console2.log("DrandOracle:", drandOracle);

        // Define hook permissions - matching getHookPermissions() in TLISHook.sol
        uint160 flags = uint160(
            Hooks.BEFORE_SWAP_FLAG |
            Hooks.AFTER_SWAP_FLAG
        );
        console2.log("\nRequired permissions:", flags);

        // Prepare constructor args
        bytes memory constructorArgs = abi.encode(IPoolManager(poolManager), drandOracle);

        // Mine for valid hook address - use CREATE2_DEPLOYER for forge script
        console2.log("\nMining for valid hook address...");
        (address hookAddress, bytes32 salt) = HookMiner.find(
            CREATE2_DEPLOYER,
            flags,
            type(TLISHook).creationCode,
            constructorArgs
        );

        console2.log("Found valid address:", hookAddress);
        console2.log("Salt:", uint256(salt));

        // Deploy with CREATE2 - Foundry automatically uses CREATE2_DEPLOYER
        vm.startBroadcast(deployerPrivateKey);
        
        TLISHook hook = new TLISHook{salt: salt}(
            IPoolManager(poolManager),
            drandOracle
        );
        
        require(address(hook) == hookAddress, "Hook address mismatch!");
        
        vm.stopBroadcast();

        console2.log("\n=== DEPLOYMENT SUCCESSFUL ===");
        console2.log("Hook address:", address(hook));
        console2.log("\n=== UPDATE .env ===");
        console2.log("TLIS_HOOK=", address(hook));
    }
}
