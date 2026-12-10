// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeAccountingTest is BaseTest {
    function _claimHalf() internal {
        deposit(AMOUNT * 2, 99);
        vm.prank(owner);
        vault.fundAirBudget(address(token), AMOUNT, chain[98]);

        uint256 deadline = block.timestamp + 3600;
        bytes32 nonce = keccak256("accounting nonce");
        bytes32 codeHash = keccak256("accounting code");
        bytes memory signature =
            signVoucher(OWNER_PK, address(token), AMOUNT / 2, recipient, deadline, nonce, codeHash);

        vm.prank(recipient);
        vault.claimVoucher(address(token), AMOUNT / 2, recipient, deadline, nonce, codeHash, signature);
    }

    function test_DepositIncreasesReceiptByExactAmount() public {
        deposit(AMOUNT, 99);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT);
    }

    function test_CumulativeDepositsAccumulate() public {
        deposit(AMOUNT, 99);
        deposit(AMOUNT * 2, 98);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT * 3);
    }

    function test_WithdrawDecreasesByExactAmount() public {
        deposit(AMOUNT * 3, 99);
        vm.prank(owner);
        vault.withdraw(address(token), AMOUNT, chain[98]);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT * 2);
    }

    function test_FundDecreasesReceiptByExactAmount() public {
        deposit(AMOUNT * 2, 99);
        vm.prank(owner);
        vault.fundAirBudget(address(token), AMOUNT, chain[98]);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT);
    }

    function test_ReclaimRestoresReceiptByExactAmount() public {
        deposit(AMOUNT * 2, 99);
        vm.prank(owner);
        vault.fundAirBudget(address(token), AMOUNT, chain[98]);
        vm.prank(owner);
        vault.reclaimAirBudget(address(token), chain[97]);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT * 2);
    }

    function test_AirBudgetIncreasesByExactAmount() public {
        deposit(AMOUNT * 2, 99);
        vm.prank(owner);
        vault.fundAirBudget(address(token), AMOUNT, chain[98]);
        assertEq(vault.getAirBudget(address(token)), AMOUNT);
    }

    function test_AirBudgetDecreasesAfterClaim() public {
        _claimHalf();
        assertEq(vault.getAirBudget(address(token)), AMOUNT / 2);
    }

    function test_ReceiptBalanceUnchangedAfterClaim() public {
        _claimHalf();
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT);
    }

    function test_AirBudgetZeroForNeverFundedToken() public view {
        assertEq(vault.getAirBudget(address(token)), 0);
    }
}
