// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeAirTest is BaseTest {
    bytes32 internal constant NONCE = keccak256("voucher nonce 1");
    bytes32 internal constant CODE_HASH = keccak256("transfer code 1");
    uint256 internal deadline;

    function _fundAirBudget() internal {
        deposit(AMOUNT * 2, 99);
        fundAir(AMOUNT, 98);
        deadline = block.timestamp + 3600;
    }

    function test_FundAirBudgetReducesReceiptBalance() public {
        _fundAirBudget();
        assertEq(vault.getAirBudget(address(token)), AMOUNT);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT);
    }

    function test_ReclaimAirBudgetRestoresReceiptBalance() public {
        deposit(AMOUNT * 2, 99);
        fundAir(AMOUNT, 98);
        reclaimAir(97);

        assertEq(vault.getAirBudget(address(token)), 0);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT * 2);
    }

    function test_FundWithWrongProofReverts() public {
        deposit(AMOUNT * 2, 99);

        bytes32 proof = chain[97];
        commitAction(vault.fundAirBudgetHash(proof, address(token), AMOUNT));
        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.fundAirBudget(address(token), AMOUNT, proof);
    }

    function test_FundExceedingReceiptBalanceReverts() public {
        deposit(AMOUNT * 2, 99);

        bytes32 proof = chain[98];
        commitAction(vault.fundAirBudgetHash(proof, address(token), AMOUNT * 5));
        vm.prank(owner);
        vm.expectRevert("Insufficient receipt balance");
        vault.fundAirBudget(address(token), AMOUNT * 5, proof);
    }

    function test_ReclaimWithoutBudgetReverts() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        commitAction(vault.reclaimAirBudgetHash(proof, address(token)));
        vm.prank(owner);
        vm.expectRevert("No air budget to reclaim");
        vault.reclaimAirBudget(address(token), proof);
    }

    function test_OnlyOwnerCanFund() public {
        deposit(AMOUNT * 2, 99);

        vm.prank(attacker);
        vm.expectRevert("Not vault owner");
        vault.fundAirBudget(address(token), AMOUNT, chain[98]);
    }

    function test_FundEmitsAirBudgetFunded() public {
        deposit(AMOUNT * 2, 99);

        bytes32 proof = chain[98];
        commitAction(vault.fundAirBudgetHash(proof, address(token), AMOUNT));

        vm.expectEmit(true, false, false, true, address(vault));
        emit AirBudgetFunded(address(token), AMOUNT);
        vm.prank(owner);
        vault.fundAirBudget(address(token), AMOUNT, proof);
    }

    function test_ReclaimEmitsAirBudgetReclaimed() public {
        deposit(AMOUNT * 2, 99);
        fundAir(AMOUNT, 98);

        bytes32 proof = chain[97];
        commitAction(vault.reclaimAirBudgetHash(proof, address(token)));

        vm.expectEmit(true, false, false, true, address(vault));
        emit AirBudgetReclaimed(address(token), AMOUNT);
        vm.prank(owner);
        vault.reclaimAirBudget(address(token), proof);
    }

    function test_FundBindsAmount() public {
        deposit(AMOUNT * 2, 99);

        bytes32 proof = chain[98];
        commitAction(vault.fundAirBudgetHash(proof, address(token), AMOUNT));

        vm.prank(owner);
        vm.expectRevert("Action not committed");
        vault.fundAirBudget(address(token), AMOUNT / 2, proof);
    }

    function test_ClaimVoucherFromAirBudgetOnly() public {
        _fundAirBudget();

        bytes memory signature =
            signVoucher(OWNER_PK, address(token), AMOUNT, recipient, deadline, NONCE, CODE_HASH);
        uint256 receiptBefore = vault.getReceiptBalance(address(token));
        uint256 recipientBefore = token.balanceOf(recipient);

        vm.prank(recipient);
        vault.claimVoucher(address(token), AMOUNT, recipient, deadline, NONCE, CODE_HASH, signature);

        assertEq(token.balanceOf(recipient) - recipientBefore, AMOUNT);
        assertEq(vault.getAirBudget(address(token)), 0);
        assertEq(vault.getReceiptBalance(address(token)), receiptBefore);
    }

    function test_ClaimExceedingAirBudgetReverts() public {
        _fundAirBudget();

        bytes memory signature =
            signVoucher(OWNER_PK, address(token), AMOUNT * 5, recipient, deadline, NONCE, CODE_HASH);

        vm.prank(recipient);
        vm.expectRevert("Insufficient air budget");
        vault.claimVoucher(address(token), AMOUNT * 5, recipient, deadline, NONCE, CODE_HASH, signature);
    }

    function test_ClaimExpiredVoucherReverts() public {
        _fundAirBudget();
        uint256 pastDeadline = block.timestamp - 1;

        bytes memory signature =
            signVoucher(OWNER_PK, address(token), AMOUNT, recipient, pastDeadline, NONCE, CODE_HASH);

        vm.prank(recipient);
        vm.expectRevert("Voucher expired");
        vault.claimVoucher(address(token), AMOUNT, recipient, pastDeadline, NONCE, CODE_HASH, signature);
    }

    function test_ClaimNonceReplayReverts() public {
        _fundAirBudget();
        bytes32 secondNonce = keccak256("voucher nonce 2");

        bytes memory first =
            signVoucher(OWNER_PK, address(token), AMOUNT / 2, recipient, deadline, NONCE, CODE_HASH);
        vm.prank(recipient);
        vault.claimVoucher(address(token), AMOUNT / 2, recipient, deadline, NONCE, CODE_HASH, first);

        bytes memory second =
            signVoucher(OWNER_PK, address(token), AMOUNT / 2, recipient, deadline, secondNonce, CODE_HASH);
        vm.prank(recipient);
        vault.claimVoucher(address(token), AMOUNT / 2, recipient, deadline, secondNonce, CODE_HASH, second);

        vm.prank(recipient);
        vm.expectRevert("Voucher already redeemed");
        vault.claimVoucher(address(token), AMOUNT / 2, recipient, deadline, NONCE, CODE_HASH, first);
    }

    function test_ClaimWrongSignerReverts() public {
        _fundAirBudget();

        bytes memory signature =
            signVoucher(uint256(0xCAFE), address(token), AMOUNT, recipient, deadline, NONCE, CODE_HASH);

        vm.prank(recipient);
        vm.expectRevert("Sig not from vault owner");
        vault.claimVoucher(address(token), AMOUNT, recipient, deadline, NONCE, CODE_HASH, signature);
    }

    function test_ClaimEmitsVoucherClaimed() public {
        _fundAirBudget();
        bytes memory signature =
            signVoucher(OWNER_PK, address(token), AMOUNT, recipient, deadline, NONCE, CODE_HASH);

        vm.expectEmit(true, true, true, true, address(vault));
        emit VoucherClaimed(NONCE, address(token), AMOUNT, recipient);
        vm.prank(recipient);
        vault.claimVoucher(address(token), AMOUNT, recipient, deadline, NONCE, CODE_HASH, signature);
    }
}
