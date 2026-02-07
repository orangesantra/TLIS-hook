// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {TLISHook} from "../src/TLISHook.sol";
import {IPoolManager} from "lib/v4-periphery/lib/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "lib/v4-periphery/lib/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "lib/v4-periphery/lib/v4-core/src/types/PoolId.sol";
import {Currency} from "lib/v4-periphery/lib/v4-core/src/types/Currency.sol";

contract PerformOnchainOps is Script {
    using PoolIdLibrary for PoolKey;

    function run() external {
        address hookAddress = vm.envAddress("TLIS_HOOK");
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        
        console.log("=== Performing Onchain Operations ===");
        console.log("Hook:", hookAddress);
        console.log("User:", deployer);
        console.log("User Balance:", deployer.balance, "wei");
        console.log("");

        TLISHook hook = TLISHook(payable(hookAddress));

        vm.startBroadcast(deployerKey);

        // Operation 1: Register as keeper
        console.log("Operation 1: Registering as keeper");
        uint256 keeperBond = hook.c_minKeeperBond();
        console.log("  Required bond:", keeperBond, "wei (0.001 ETH)");
        
        uint256 currentBond = hook.s_keeperBonds(deployer);
        console.log("  Your current bond:", currentBond);
        
        if (currentBond < keeperBond) {
            hook.registerKeeper{value: keeperBond}();
            console.log("  Successfully registered with bond:", keeperBond);
        } else {
            console.log("  Already registered!");
        }
        console.log("");

        // Operation 2: Submit an encrypted intent
        console.log("Operation 2: Submitting an intent to test batch");
        
        // Create a test pool key
        PoolKey memory testPoolKey = PoolKey({
            currency0: Currency.wrap(address(0)),
            currency1: Currency.wrap(address(1)),
            fee: 3000,
            tickSpacing: 60,
            hooks: hook
        });
        
        // Encode swap parameters (in real usage, this would be encrypted)
        bytes memory intentData = abi.encode(
            true,           // zeroForOne
            -1000000,       // amountSpecified (small amount)
            79228162514264337593543950335, // minSqrtPriceX96
            79228162514264337593543950336, // maxSqrtPriceX96
            1000            // minAmountOut
        );
        
        uint256 batchFee = hook.c_batchFee();
        console.log("  Batch fee required:", batchFee, "wei");
        console.log("  Your balance:", deployer.balance, "wei");
        
        bytes32 intentHash = hook.submitIntent{value: batchFee}(testPoolKey, intentData);
        console.log("  Intent submitted!");
        console.log("  Intent Hash:", vm.toString(intentHash));
        
        PoolId poolId = testPoolKey.toId();
        uint256 batchId = hook.getCurrentBatchId(poolId);
        console.log("  Batch ID:", batchId);
        console.log("  Pool ID:", vm.toString(PoolId.unwrap(poolId)));
        
        uint256 intentCount = hook.getBatchIntentCount(poolId, batchId);
        console.log("  Total intents in batch:", intentCount);

        vm.stopBroadcast();

        console.log("");
        console.log("=== Operations Complete ===");
        console.log("View on Sepolia Etherscan:");
        console.log("https://sepolia.etherscan.io/address/%s", hookAddress);
    }
}
