// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {Script} from "forge-std/Script.sol";
import {QuantbitSafeFactory} from "../src/QuantbitSafeFactory.sol";

/// @notice Deploys the QuantbitSafeFactory. The implementation is deployed by the factory constructor.
/// @dev Reads DEPLOYER_PRIVATE_KEY from the environment and never logs it.
contract Deploy is Script {
    function run() external returns (QuantbitSafeFactory factory) {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");

        vm.startBroadcast(deployerPrivateKey);
        factory = new QuantbitSafeFactory();
        vm.stopBroadcast();
    }
}
