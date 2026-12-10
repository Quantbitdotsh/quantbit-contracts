// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {QuantbitSafe} from "../src/QuantbitSafe.sol";
import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeFactoryTest is BaseTest {
    function test_OwnerSet() public view {
        assertEq(vault.owner(), owner);
    }

    function test_ImplementationIsDeployed() public view {
        assertTrue(factory.safeImplementation() != address(0));
    }

    function test_InitializeTwiceReverts() public {
        vm.prank(owner);
        vm.expectRevert("Already initialized");
        vault.initialize(owner, chain[100]);
    }

    function test_CreateSafeTwiceReverts() public {
        vm.prank(owner);
        vm.expectRevert("Safe already exists for this wallet");
        factory.createSafe(chain[100]);
    }

    function test_CreateSafeZeroHeadReverts() public {
        vm.prank(attacker);
        vm.expectRevert("Invalid chain head");
        factory.createSafe(bytes32(0));
    }

    function test_HasSafe() public view {
        assertTrue(factory.hasSafe(owner));
    }

    function test_HasSafeFalse() public view {
        assertFalse(factory.hasSafe(attacker));
    }

    function test_GetSafe() public view {
        assertEq(factory.getSafe(owner), address(vault));
    }

    function test_TwoSafesAreIndependentClones() public {
        QuantbitSafe second = createSafeFor(attacker, keccak256("second seed"));
        assertTrue(address(second) != address(vault));
        assertEq(second.owner(), attacker);
        assertTrue(factory.hasSafe(attacker));
    }
}
