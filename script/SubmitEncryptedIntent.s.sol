// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {TLISHook} from "../src/TLISHook.sol";
import {DrandOracle} from "../src/DrandOracle.sol";
import {TestWETH} from "../src/TestWETH.sol";
import {PoolKey} from "lib/v4-periphery/lib/v4-core/src/types/PoolKey.sol";
import {Currency} from "lib/v4-periphery/lib/v4-core/src/types/Currency.sol";
import {IHooks} from "lib/v4-periphery/lib/v4-core/src/interfaces/IHooks.sol";
import {PoolId, PoolIdLibrary} from "lib/v4-periphery/lib/v4-core/src/types/PoolId.sol";
import {TickMath} from "lib/v4-periphery/lib/v4-core/src/libraries/TickMath.sol";

contract SubmitEncryptedIntent is Script {
    using PoolIdLibrary for PoolKey;

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address hookAddress = vm.envAddress("TLIS_HOOK");
        address usdcAddress = vm.envAddress("TEST_USDC");
        address payable wethAddress = payable(vm.envAddress("TEST_WETH"));

        TLISHook hook = TLISHook(hookAddress);
        TestWETH weth = TestWETH(wethAddress);

        vm.startBroadcast(deployerPrivateKey);

        console2.log("=== SUBMIT ENCRYPTED INTENT ===\n");

        // Create pool key
        PoolKey memory key = PoolKey({
            currency0: Currency.wrap(address(usdcAddress)),
            currency1: Currency.wrap(address(wethAddress)),
            fee: 3000,
            tickSpacing: 60,
            hooks: IHooks(hookAddress)
        });
        PoolId poolId = key.toId();

        // Step 1: Mint WETH if needed
        uint256 wethBalance = weth.balanceOf(msg.sender);
        console2.log("WETH balance:", wethBalance / 10**18);
        
        if (wethBalance < 2 * 10**18) {
            weth.mint(msg.sender, 10 * 10**18);
            console2.log("Minted 10 WETH\n");
        }

        // Step 2: Ensure WETH deposited
        uint256 wethInHook = hook.getUserBalance(msg.sender, Currency.wrap(address(weth)));
        console2.log("WETH in hook:", wethInHook / 10**18);
        
        if (wethInHook < 1 * 10**18) {
            weth.approve(address(hook), 2 * 10**18);
            hook.depositTokens(Currency.wrap(address(weth)), 2 * 10**18);
            console2.log("Deposited 2 WETH\n");
        }

        // Step 3: Calculate target batch (always next batch for safety)
        uint256 currentBatch = hook.getCurrentBatchId(poolId);
        uint256 targetBatch = currentBatch + 1; // Always target next batch
        uint256 unlockTime = ((targetBatch + 1) * 5 minutes) + 1 minutes;
        uint256 drandRound = (unlockTime - 1692803367) / 3;
        
        console2.log("Current batch:", currentBatch);
        console2.log("Target batch:", targetBatch);
        console2.log("Unlock time:", unlockTime);
        console2.log("Drand round:", drandRound);

        // Step 4: Generate test randomness (deterministic for testing)
        bytes32 randomness = keccak256(abi.encodePacked(drandRound, "test"));
        console2.log("\nTest Randomness:");
        console2.logBytes32(randomness);
        
        // Encode intent
        bytes memory plainIntent = abi.encode(
            false, // zeroForOne (sell WETH for USDC)
            int256(0.5 * 10**18), // 0.5 WETH
            TickMath.MIN_SQRT_PRICE + 1,
            TickMath.MAX_SQRT_PRICE - 1,
            uint256(0)
        );
        
        // XOR encrypt
        bytes memory encryptedIntent = xorEncrypt(plainIntent, randomness);
        console2.log("Encrypted", encryptedIntent.length, "bytes\n");

        // Submit intent with target batch
        uint256 batchFee = hook.c_batchFee();
        hook.submitIntent{value: batchFee}(key, encryptedIntent, targetBatch);
        console2.log("Intent submitted!\n");

        console2.log("=== SAVE THESE VALUES ===");
        console2.log("export BATCH_ID=", targetBatch);
        console2.log("export DRAND_ROUND=", drandRound);
        console2.log("export RANDOMNESS=");
        console2.logBytes32(randomness);

        vm.stopBroadcast();
    }

    function xorEncrypt(bytes memory data, bytes32 key) internal pure returns (bytes memory) {
        bytes memory result = new bytes(data.length);
        for (uint256 i = 0; i < data.length; i++) {
            result[i] = data[i] ^ bytes1(key << ((i % 32) * 8));
        }
        return result;
    }
}
