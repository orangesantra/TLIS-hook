// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "lib/v4-periphery/lib/v4-core/lib/openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";

contract TestWETH is ERC20 {
    constructor() ERC20("Test Wrapped Ether", "WETH") {
        // Mint 1000 WETH to deployer
        _mint(msg.sender, 1000 * 10 ** 18);
    }

    function decimals() public pure override returns (uint8) {
        return 18;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    // Allow depositing ETH
    function deposit() external payable {
        _mint(msg.sender, msg.value);
    }

    // Allow withdrawing ETH
    function withdraw(uint256 amount) external {
        _burn(msg.sender, amount);
        payable(msg.sender).transfer(amount);
    }

    receive() external payable {
        _mint(msg.sender, msg.value);
    }
}
