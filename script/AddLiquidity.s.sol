// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {IPoolManager} from "lib/v4-periphery/lib/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "lib/v4-periphery/lib/v4-core/src/types/PoolKey.sol";
import {Currency} from "lib/v4-periphery/lib/v4-core/src/types/Currency.sol";
import {IHooks} from "lib/v4-periphery/lib/v4-core/src/interfaces/IHooks.sol";
import {PoolModifyLiquidityTest} from "lib/v4-periphery/lib/v4-core/src/test/PoolModifyLiquidityTest.sol";
import {ModifyLiquidityParams} from "lib/v4-periphery/lib/v4-core/src/types/PoolOperation.sol";

import {TestUSDC} from "../src/TestUSDC.sol";
import {TestWETH} from "../src/TestWETH.sol";

contract AddLiquidity is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address poolManagerAddress = vm.envAddress("POOL_MANAGER");
        address hookAddress = vm.envAddress("TLIS_HOOK");
        address usdcAddress = vm.envAddress("TEST_USDC");
        address payable wethAddress = payable(vm.envAddress("TEST_WETH"));
        address routerAddress = vm.envAddress("MODIFY_LIQUIDITY_ROUTER");

        IPoolManager poolManager = IPoolManager(poolManagerAddress);
        TestUSDC usdc = TestUSDC(usdcAddress);
        TestWETH weth = TestWETH(wethAddress);
        PoolModifyLiquidityTest router = PoolModifyLiquidityTest(routerAddress);

        vm.startBroadcast(deployerPrivateKey);

        console2.log("=== Adding Liquidity to Pool ===\n");

        // Step 1: Mint tokens if needed
        console2.log("Step 1: Minting Tokens");
        uint256 usdcBalance = usdc.balanceOf(msg.sender);
        uint256 wethBalance = weth.balanceOf(msg.sender);
        console2.log("  Current USDC:", usdcBalance / 10**6);
        console2.log("  Current WETH:", wethBalance / 10**18);
        
        if (usdcBalance < 1000 * 10**6) {
            usdc.mint(msg.sender, 10000 * 10**6); // Mint 10,000 USDC
            console2.log("  Minted 10,000 USDC");
        }
        if (wethBalance < 10 * 10**18) {
            weth.mint(msg.sender, 100 * 10**18); // Mint 100 WETH
            console2.log("  Minted 100 WETH");
        }

        // Step 2: Approve tokens to PoolManager (v4 requires this)
        console2.log("\nStep 2: Approving Tokens");
        usdc.approve(address(poolManager), type(uint256).max);
        weth.approve(address(poolManager), type(uint256).max);
        console2.log("  Approved to PoolManager");

        // Step 3: Create pool key
        console2.log("\nStep 3: Creating Pool Key");
        
        // Sort currencies (must match pool initialization)
        Currency currency0;
        Currency currency1;
        if (address(weth) < address(usdc)) {
            currency0 = Currency.wrap(address(weth));
            currency1 = Currency.wrap(address(usdc));
            console2.log("  Currency0 (WETH):", address(weth));
            console2.log("  Currency1 (USDC):", address(usdc));
        } else {
            currency0 = Currency.wrap(address(usdc));
            currency1 = Currency.wrap(address(weth));
            console2.log("  Currency0 (USDC):", address(usdc));
            console2.log("  Currency1 (WETH):", address(weth));
        }
        
        PoolKey memory key = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: 3000,
            tickSpacing: 60,
            hooks: IHooks(hookAddress)
        });
        console2.log("  Pool key created");

        // Step 4: Add liquidity (full range for simplicity)
        console2.log("\nStep 4: Adding Liquidity");
        
        // Liquidity parameter - start with very small amount
        // This will require ~0.01 WETH and ~10 USDC
        ModifyLiquidityParams memory params = ModifyLiquidityParams({
            tickLower: -887220,
            tickUpper: 887220,
            liquidityDelta: 10000000000, // 1e10 liquidity units (very small for testing)
            salt: bytes32(0)
        });
        
        router.modifyLiquidity(key, params, "");
        
        console2.log("  Liquidity added successfully!");
        console2.log("\nPool is now ready for swaps");

        vm.stopBroadcast();
    }
}
