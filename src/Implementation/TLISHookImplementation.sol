// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {TLISHook} from "../TLISHook.sol";
import {BaseHook} from "lib/v4-periphery/src/utils/BaseHook.sol";
import {IPoolManager} from "lib/v4-periphery/lib/v4-core/src/interfaces/IPoolManager.sol";
import {Hooks} from "lib/v4-periphery/lib/v4-core/src/libraries/Hooks.sol";

/**
 * @title TLISHookImplementation
 * @notice Implementation contract for testing with proper hook address flags
 * @dev This contract is used to deploy the hook at an address with correct permission flags
 */
contract TLISHookImplementation is TLISHook {
    constructor(
        IPoolManager _poolManager,
        TLISHook addressToEtch,
        address _drandOracle
    ) TLISHook(_poolManager, _drandOracle) {
        Hooks.validateHookPermissions(addressToEtch, getHookPermissions());
    }

    // make this a no-op in testing
    function validateHookAddress(BaseHook _this) internal pure override {}
}
