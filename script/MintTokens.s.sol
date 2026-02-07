// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";

import {TestUSDC} from "../src/TestUSDC.sol";
import {TestWETH} from "../src/TestWETH.sol";

contract MintTokens is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address usdcAddress = vm.envAddress("TEST_USDC");
        address payable wethAddress = payable(vm.envAddress("TEST_WETH"));

        TestUSDC usdc = TestUSDC(usdcAddress);
        TestWETH weth = TestWETH(wethAddress);

        vm.startBroadcast(deployerPrivateKey);

        console2.log("=== Minting Test Tokens ===");
        console2.log("Minting to:", msg.sender);
        
        // Mint tokens
        uint256 usdcAmount = 100_000 * 10**6; // 100k USDC
        uint256 wethAmount = 50 * 10**18; // 50 WETH
        
        usdc.mint(msg.sender, usdcAmount);
        weth.mint(msg.sender, wethAmount);
        
        console2.log("\nMinted:");
        console2.log("  USDC:", usdcAmount / 10**6, "USDC");
        console2.log("  WETH:", wethAmount / 10**18, "WETH");
        
        console2.log("\nYour balances:");
        console2.log("  USDC:", usdc.balanceOf(msg.sender) / 10**6, "USDC");
        console2.log("  WETH:", weth.balanceOf(msg.sender) / 10**18, "WETH");
        
        console2.log("\nTokens ready for use!");
        console2.log("You can now:");
        console2.log("1. Deposit tokens to TLISHook");
        console2.log("2. Submit intents through the UI");

        vm.stopBroadcast();
    }
}
