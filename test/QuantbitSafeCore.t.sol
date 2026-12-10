// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {Vm} from "forge-std/Vm.sol";
import {SafeReceiptToken} from "../src/SafeReceiptToken.sol";
import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeCoreTest is BaseTest {
    function test_DepositConsumesH99AndMintsReceipt() public {
        deposit(AMOUNT, 99);

        address receiptToken = vault.getReceiptToken(address(token));
        assertTrue(receiptToken != address(0));
        assertEq(SafeReceiptToken(receiptToken).balanceOf(owner), AMOUNT);
        assertEq(token.balanceOf(address(vault)), AMOUNT);
    }

    function test_DepositSequentialProofs() public {
        deposit(AMOUNT, 99);
        deposit(AMOUNT, 98);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT * 2);
    }

    function test_DepositFiveSequentialProofs() public {
        for (uint256 i = 99; i >= 95; --i) {
            deposit(AMOUNT, i);
        }
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT * 5);
    }

    function test_ReplayRejected() public {
        deposit(AMOUNT, 99);

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.deposit(address(token), AMOUNT, chain[99]);
    }

    function test_OutOfOrderProofRejected() public {
        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.deposit(address(token), AMOUNT, chain[98]);
    }

    function test_WrongProofRejected() public {
        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.deposit(address(token), AMOUNT, keccak256("wrong proof"));
    }

    function test_OnlyOwnerCanDeposit() public {
        vm.prank(attacker);
        vm.expectRevert("Not vault owner");
        vault.deposit(address(token), AMOUNT, chain[99]);
    }

    function test_BelowMinimumReverts() public {
        vm.prank(owner);
        vm.expectRevert("Amount below minimum");
        vault.deposit(address(token), 100, chain[99]);
    }

    function test_EmitsReceiptTokenCreatedOnFirstDeposit() public {
        vm.expectEmit(false, false, false, false, address(vault));
        emit ReceiptTokenCreated(address(0), address(0));
        deposit(AMOUNT, 99);
    }

    function test_DoesNotEmitReceiptTokenCreatedOnSecondDeposit() public {
        deposit(AMOUNT, 99);

        vm.recordLogs();
        deposit(AMOUNT, 98);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        bytes32 signature = keccak256("ReceiptTokenCreated(address,address)");
        for (uint256 i = 0; i < logs.length; ++i) {
            assertTrue(logs[i].topics[0] != signature);
        }
    }

    function test_WithdrawWithNextProof() public {
        deposit(AMOUNT * 3, 99);

        uint256 balanceBefore = token.balanceOf(owner);
        vm.prank(owner);
        vault.withdraw(address(token), AMOUNT, chain[98]);

        assertEq(token.balanceOf(owner) - balanceBefore, AMOUNT);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT * 2);
    }

    function test_WithdrawReplayRejected() public {
        deposit(AMOUNT, 99);
        vm.prank(owner);
        vault.withdraw(address(token), AMOUNT / 2, chain[98]);

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.withdraw(address(token), AMOUNT / 2, chain[98]);
    }

    function test_WithdrawWrongPositionRejected() public {
        deposit(AMOUNT, 99);

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.withdraw(address(token), AMOUNT, chain[97]);
    }

    function test_WithdrawInsufficientReceiptBalanceReverts() public {
        deposit(AMOUNT, 99);

        vm.prank(owner);
        vm.expectRevert("Insufficient receipt balance");
        vault.withdraw(address(token), AMOUNT * 2, chain[98]);
    }

    function test_WithdrawZeroAmountReverts() public {
        deposit(AMOUNT, 99);

        vm.prank(owner);
        vm.expectRevert("Amount must be greater than zero");
        vault.withdraw(address(token), 0, chain[98]);
    }

    function test_OnlyOwnerCanWithdraw() public {
        deposit(AMOUNT, 99);

        vm.prank(attacker);
        vm.expectRevert("Not vault owner");
        vault.withdraw(address(token), AMOUNT, chain[98]);
    }
}
