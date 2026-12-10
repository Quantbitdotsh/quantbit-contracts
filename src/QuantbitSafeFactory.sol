// SPDX-License-Identifier: MIT
// Derived from the upstream MIT vault implementation. See THIRD_PARTY_NOTICES.md.
pragma solidity 0.8.34;

import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {QuantbitSafe} from "./QuantbitSafe.sol";

contract QuantbitSafeFactory {
    using Clones for address;

    address public immutable safeImplementation;
    mapping(address => address) private safes;

    event SafeCreated(address indexed owner, address indexed safe);

    constructor() {
        safeImplementation = address(new QuantbitSafe());
    }

    function createSafe(bytes32 initialChainHead) external returns (address safe) {
        require(safes[msg.sender] == address(0), "Safe already exists for this wallet");
        require(initialChainHead != bytes32(0), "Invalid chain head");

        safe = safeImplementation.clone();
        QuantbitSafe(safe).initialize(msg.sender, initialChainHead);
        safes[msg.sender] = safe;

        emit SafeCreated(msg.sender, safe);
    }

    function hasSafe(address wallet) external view returns (bool) {
        return safes[wallet] != address(0);
    }

    function getSafe(address wallet) external view returns (address) {
        return safes[wallet];
    }
}
