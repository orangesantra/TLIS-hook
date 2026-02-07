// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {IPoolManager} from "lib/v4-periphery/lib/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "lib/v4-periphery/lib/v4-core/src/types/PoolKey.sol";
import {Currency, CurrencyLibrary} from "lib/v4-periphery/lib/v4-core/src/types/Currency.sol";
import {IHooks} from "lib/v4-periphery/lib/v4-core/src/interfaces/IHooks.sol";
import {PoolId, PoolIdLibrary} from "lib/v4-periphery/lib/v4-core/src/types/PoolId.sol";
import {TickMath} from "lib/v4-periphery/lib/v4-core/src/libraries/TickMath.sol";
import {BalanceDelta} from "lib/v4-periphery/lib/v4-core/src/types/BalanceDelta.sol";
import {PoolModifyLiquidityTest} from "lib/v4-periphery/lib/v4-core/src/test/PoolModifyLiquidityTest.sol";

import {TestUSDC} from "../src/TestUSDC.sol";
import {TestWETH} from "../src/TestWETH.sol";
import {TLISHook} from "../src/TLISHook.sol";

contract DeployPoolAndTokens is Script {
    using PoolIdLibrary for PoolKey;
    using CurrencyLibrary for Currency;

    // Existing deployments from .env
    IPoolManager poolManager;
    TLISHook hook;
    
    // New deployments
    TestUSDC usdc;
    TestWETH weth;
    PoolModifyLiquidityTest modifyLiquidityRouter;

    // Pool parameters
    uint24 constant FEE = 3000; // 0.3%
    int24 constant TICK_SPACING = 60;
    uint160 constant SQRT_PRICE_1_1 = 79228162514264337593543950336; // sqrt(1) in Q64.96

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address poolManagerAddress = vm.envAddress("POOL_MANAGER");
        address hookAddress = vm.envAddress("TLIS_HOOK");

        poolManager = IPoolManager(poolManagerAddress);
        hook = TLISHook(hookAddress);

        vm.startBroadcast(deployerPrivateKey);

        // Step 1: Deploy test tokens
        console2.log("\n=== Step 1: Deploying Test Tokens ===");
        usdc = new TestUSDC();
        weth = new TestWETH();
        
        console2.log("TestUSDC deployed at:", address(usdc));
        console2.log("TestWETH deployed at:", address(weth));
        console2.log("USDC Initial Balance:", usdc.balanceOf(msg.sender) / 10**6, "USDC");
        console2.log("WETH Initial Balance:", weth.balanceOf(msg.sender) / 10**18, "WETH");

        // Step 2: Deploy liquidity router
        console2.log("\n=== Step 2: Deploying Liquidity Router ===");
        modifyLiquidityRouter = new PoolModifyLiquidityTest(poolManager);
        console2.log("ModifyLiquidityRouter deployed at:", address(modifyLiquidityRouter));

        // Step 3: Sort currencies (Uniswap requires currency0 < currency1)
        Currency currency0;
        Currency currency1;
        if (address(weth) < address(usdc)) {
            currency0 = Currency.wrap(address(weth));
            currency1 = Currency.wrap(address(usdc));
            console2.log("Currency0 (WETH):", address(weth));
            console2.log("Currency1 (USDC):", address(usdc));
        } else {
            currency0 = Currency.wrap(address(usdc));
            currency1 = Currency.wrap(address(weth));
            console2.log("Currency0 (USDC):", address(usdc));
            console2.log("Currency1 (WETH):", address(weth));
        }

        // Step 4: Create pool key
        console2.log("\n=== Step 3: Creating Pool Key ===");
        PoolKey memory key = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: FEE,
            tickSpacing: TICK_SPACING,
            hooks: IHooks(address(hook))
        });
        PoolId poolId = key.toId();
        console2.log("Pool ID created");

        // Step 5: Initialize pool
        console2.log("\n=== Step 4: Initializing Pool ===");
        poolManager.initialize(key, SQRT_PRICE_1_1);
        console2.log("Pool initialized at price 1:1");

        // Step 6: Approve tokens for liquidity router
        console2.log("\n=== Step 5: Approving Tokens ===");
        usdc.approve(address(modifyLiquidityRouter), type(uint256).max);
        weth.approve(address(modifyLiquidityRouter), type(uint256).max);
        console2.log("Tokens approved for liquidity router");

        // Step 7: Add liquidity
        console2.log("\n=== Step 6: Adding Liquidity ===");
        // Note: Adding liquidity requires calling modifyLiquidity through the router
        // For now, we'll skip this and add liquidity manually or through the UI
        // The pool is initialized and ready to use
        
        console2.log("Pool ready for liquidity provision");
        console2.log("You can add liquidity using modifyLiquidityRouter at:", address(modifyLiquidityRouter));

        // Step 8: Print summary
        console2.log("\n=== Deployment Summary ===");
        console2.log("TestUSDC:", address(usdc));
        console2.log("TestWETH:", address(weth));
        console2.log("ModifyLiquidityRouter:", address(modifyLiquidityRouter));
        console2.log("Pool initialized with hook");
        console2.log("\nAdd these to your .env:");
        console2.log("TEST_USDC=", address(usdc));
        console2.log("TEST_WETH=", address(weth));

        vm.stopBroadcast();
    }
}
