// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {QuantbitSafe} from "../src/QuantbitSafe.sol";
import {OtpChain} from "./utils/OtpChain.sol";
import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeEmergencyTest is BaseTest {
    function test_BlockedBeforeDelay() public {
        deposit(AMOUNT, 99);

        address[] memory tokens = new address[](1);
        tokens[0] = address(token);

        vm.prank(owner);
        vm.expectRevert("Emergency withdraw not yet available");
        vault.emergencyWithdraw(tokens);
    }

    function test_SucceedsAfterDelay() public {
        deposit(AMOUNT, 99);

        vm.roll(block.number + vault.EMERGENCY_DELAY_BLOCKS());
        uint256 balanceBefore = token.balanceOf(owner);

        emergencyWithdrawToken(address(token));

        assertEq(token.balanceOf(owner) - balanceBefore, AMOUNT);
    }

    function test_AvailableBlockView() public view {
        uint256 expected = vault.lastActivityBlock() + vault.EMERGENCY_DELAY_BLOCKS();
        assertEq(vault.getEmergencyWithdrawAvailableBlock(), expected);
    }

    function test_ReceiptBalanceZeroForUndepositedToken() public view {
        assertEq(vault.getReceiptBalance(address(token)), 0);
    }

    function test_AirBudgetZeroBeforeFunding() public view {
        assertEq(vault.getAirBudget(address(token)), 0);
    }

    function test_EmergencyOnlyDrainsListedToken() public {
        token.mint(owner, AMOUNT);
        address tokenAddress = address(token);
        token.approve(address(vault), type(uint256).max);
        deposit(AMOUNT, 99);

        vm.roll(block.number + vault.EMERGENCY_DELAY_BLOCKS());
        emergencyWithdrawToken(tokenAddress);

        assertEq(token.balanceOf(address(vault)), 0);
        assertEq(vault.getReceiptBalance(tokenAddress), AMOUNT);
    }

    function test_TwoVaultsIndependent() public {
        bytes32[] memory secondChain = OtpChain.build(keccak256("second vault seed"), 100);
        vm.prank(attacker);
        QuantbitSafe second = QuantbitSafe(factory.createSafe(secondChain[100]));

        vm.prank(owner);
        token.transfer(attacker, AMOUNT * 2);
        vm.prank(attacker);
        token.approve(address(second), type(uint256).max);
        deposit(AMOUNT, 99);
        vm.prank(attacker);
        second.deposit(address(token), AMOUNT * 2, secondChain[99]);

        assertEq(vault.getReceiptBalance(address(token)), AMOUNT);
        assertEq(second.getReceiptBalance(address(token)), AMOUNT * 2);
    }
}
