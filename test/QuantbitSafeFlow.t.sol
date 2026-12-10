// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeFlowTest is BaseTest {
    uint256 internal constant FLOW_DEPOSIT = 10 * AMOUNT;
    uint256 internal constant FLOW_AIR = 2 * AMOUNT;
    uint256 internal constant FLOW_CLAIM = AMOUNT;
    uint256 internal constant FLOW_TRANSFER = 3 * AMOUNT;
    uint256 internal constant FLOW_WITHDRAW = 4 * AMOUNT;

    function test_FullLifecycle() public {
        deposit(FLOW_DEPOSIT, 99);

        vm.prank(owner);
        vault.fundAirBudget(address(token), FLOW_AIR, chain[98]);

        _claimVoucher();
        _transferToRecipient();
        _withdrawRemainder();

        uint256 receiptBalance = vault.getReceiptBalance(address(token));
        uint256 airBudget = vault.getAirBudget(address(token));

        assertEq(receiptBalance, AMOUNT);
        assertEq(airBudget, AMOUNT);
        assertEq(token.balanceOf(recipient), FLOW_CLAIM + FLOW_TRANSFER);
        assertEq(token.balanceOf(owner), FUNDED - FLOW_DEPOSIT + FLOW_WITHDRAW);
        assertEq(token.balanceOf(address(vault)), receiptBalance + airBudget);
    }

    function _claimVoucher() internal {
        uint256 deadline = block.timestamp + 3600;
        bytes32 nonce = keccak256("flow nonce");
        bytes32 codeHash = keccak256("flow code");
        bytes memory signature =
            signVoucher(OWNER_PK, address(token), FLOW_CLAIM, recipient, deadline, nonce, codeHash);
        vm.prank(recipient);
        vault.claimVoucher(address(token), FLOW_CLAIM, recipient, deadline, nonce, codeHash, signature);
    }

    function _transferToRecipient() internal {
        bytes32 proof = chain[97];
        uint256 nonce = 99;
        bytes32 initHash = commitHash(proof, nonce, address(token), recipient, FLOW_TRANSFER);
        vm.prank(owner);
        vault.initTransfer(initHash);
        vm.roll(block.number + 1);
        vm.prank(owner);
        vault.finalizeTransfer(address(token), recipient, FLOW_TRANSFER, proof, nonce);
    }

    function _withdrawRemainder() internal {
        vm.prank(owner);
        vault.withdraw(address(token), FLOW_WITHDRAW, chain[96]);
    }
}
