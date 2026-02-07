// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {Hooks} from "lib/v4-periphery/lib/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "lib/v4-periphery/lib/v4-core/src/interfaces/IPoolManager.sol";
import {Currency} from "lib/v4-periphery/lib/v4-core/src/types/Currency.sol";
import {TLISHook} from "../src/TLISHook.sol";
import {HookMiner} from "lib/v4-periphery/src/utils/HookMiner.sol";

contract DeployTLISHookV2 is Script {
    // Foundry's deterministic CREATE2 deployer proxy
    address constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    function run() external returns (address) {
        address poolManager = vm.envAddress("POOL_MANAGER");
        address drandOracle = vm.envOr("DRAND_ORACLE", address(0));
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        
        console.log("=== Deploying TLISHook V2 (With Deposit System) ===");
        console.log("Deployer:", deployer);
        console.log("Pool Manager:", poolManager);
        console.log("Drand Oracle:", drandOracle);
        console.log("");

        // Get the hook flags we need: beforeSwap and afterSwap
        uint160 flags = uint160(
            Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG
        );
        console.log("Required hook flags:", flags);

        // Mine for a salt that gives us a valid hook address
        // In forge script, use CREATE2_DEPLOYER as the deployer for address mining
        bytes memory constructorArgs = abi.encode(poolManager, drandOracle);
        
        console.log("Mining for valid hook address with CREATE2...");
        (address hookAddress, bytes32 salt) = HookMiner.find(
            CREATE2_DEPLOYER,
            flags,
            type(TLISHook).creationCode,
            constructorArgs
        );

        console.log("Target hook address:", hookAddress);
        console.log("Salt:", uint256(salt));
        console.log("");

        // Deploy the hook
        vm.startBroadcast(deployerKey);
        
        TLISHook hook = new TLISHook{salt: salt}(
            IPoolManager(poolManager),
            drandOracle
        );
        
        require(address(hook) == hookAddress, "Hook address mismatch");

        console.log("Successfully deployed at:", address(hook));
        console.log("");

        // Verify deployment
        console.log("=== Verifying Deployment ===");
        console.log("Pool Manager:", address(hook.poolManager()));
        console.log("Batch Duration:", hook.c_batchDuration(), "seconds");
        console.log("Execution Delay:", hook.c_executionDelay(), "seconds");
        console.log("Batch Fee:", hook.c_batchFee(), "wei");
        console.log("Min Keeper Bond:", hook.c_minKeeperBond(), "wei");
        console.log("Drand Oracle:", address(hook.s_drandOracle()));
        console.log("Drand Encryption:", hook.s_useDrandEncryption());
        
        // Verify new deposit functions exist
        console.log("");
        console.log("Checking new deposit system...");
        uint256 balance = hook.getUserBalance(address(0), Currency.wrap(address(0)));
        console.log("getUserBalance() works: YES");
        console.log("Deposit system: PRESENT");

        vm.stopBroadcast();

        console.log("");
        console.log("=== Deployment Complete ===");
        console.log("Update your .env file with:");
        console.log("TLIS_HOOK=%s", address(hook));
        
        return address(hook);
    }
}
