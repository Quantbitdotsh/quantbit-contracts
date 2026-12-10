// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {QuantbitSafe} from "../src/QuantbitSafe.sol";
import {OtpChain} from "./utils/OtpChain.sol";
import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeTransferTest is BaseTest {
    function test_CommitRevealTransfer() public {
        deposit(AMOUNT * 2, 99);

        uint256 recipientBefore = token.balanceOf(recipient);
        transferTo(address(token), recipient, AMOUNT, 98, 42);

        assertEq(token.balanceOf(recipient) - recipientBefore, AMOUNT);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT);
    }

    function test_TransferBindsToCommittedParameters() public {
        deposit(AMOUNT * 2, 99);

        bytes32 proof = chain[98];
        bytes32 actionHash = vault.transferHash(proof, 42, address(token), recipient, AMOUNT);
        commitAction(actionHash);

        vm.prank(owner);
        vm.expectRevert("Action not committed");
        vault.finalizeTransfer(address(token), recipient, AMOUNT / 2, proof, 42);
    }

    function test_TransferBindsActionType() public {
        deposit(AMOUNT * 2, 99);

        bytes32 proof = chain[98];
        commitAction(vault.depositHash(proof, address(token), AMOUNT));

        vm.prank(owner);
        vm.expectRevert("Action not committed");
        vault.finalizeTransfer(address(token), recipient, AMOUNT, proof, 42);
    }

    function test_FinalizeEmitsTransferFinalized() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 7;
        commitAction(vault.transferHash(proof, nonce, address(token), recipient, AMOUNT));

        vm.expectEmit(true, true, false, true, address(vault));
        emit TransferFinalized(address(token), recipient, AMOUNT);
        vm.prank(owner);
        vault.finalizeTransfer(address(token), recipient, AMOUNT, proof, nonce);
    }

    function test_ActionNotCommittedReverts() public {
        deposit(AMOUNT, 99);

        vm.prank(owner);
        vm.expectRevert("Action not committed");
        vault.finalizeTransfer(address(token), recipient, AMOUNT, chain[98], 1);
    }

    function test_MustWaitOneSecondAfterCommit() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 3;
        bytes32 actionHash = vault.transferHash(proof, nonce, address(token), recipient, AMOUNT);
        vm.prank(owner);
        vault.commitAction(actionHash);

        vm.prank(owner);
        vm.expectRevert("Must wait one second after commit");
        vault.finalizeTransfer(address(token), recipient, AMOUNT, proof, nonce);
    }

    function test_ActionExpiresAfterCommitWindow() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 4;
        bytes32 actionHash = vault.transferHash(proof, nonce, address(token), recipient, AMOUNT);
        vm.prank(owner);
        vault.commitAction(actionHash);

        vm.warp(block.timestamp + 601);

        vm.prank(owner);
        vm.expectRevert("Action expired");
        vault.finalizeTransfer(address(token), recipient, AMOUNT, proof, nonce);
    }

    function test_ActionCannotBeUsedTwice() public {
        deposit(AMOUNT * 2, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 5;
        bytes32 actionHash = vault.transferHash(proof, nonce, address(token), recipient, AMOUNT);
        commitAction(actionHash);
        vm.prank(owner);
        vault.finalizeTransfer(address(token), recipient, AMOUNT, proof, nonce);

        vm.prank(owner);
        vm.expectRevert("Action already used");
        vault.finalizeTransfer(address(token), recipient, AMOUNT, proof, nonce);
    }

    function test_CannotTransferToSelf() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 6;
        commitAction(vault.transferHash(proof, nonce, address(token), owner, AMOUNT));

        vm.prank(owner);
        vm.expectRevert("Cannot transfer to yourself");
        vault.finalizeTransfer(address(token), owner, AMOUNT, proof, nonce);
    }

    function test_InvalidRecipientReverts() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 7;
        commitAction(vault.transferHash(proof, nonce, address(token), address(0), AMOUNT));

        vm.prank(owner);
        vm.expectRevert("Invalid recipient");
        vault.finalizeTransfer(address(token), address(0), AMOUNT, proof, nonce);
    }

    function test_FinalizeInsufficientReceiptBalanceReverts() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 8;
        commitAction(vault.transferHash(proof, nonce, address(token), recipient, AMOUNT * 2));

        vm.prank(owner);
        vm.expectRevert("Insufficient receipt balance");
        vault.finalizeTransfer(address(token), recipient, AMOUNT * 2, proof, nonce);
    }

    function test_RechargeWithH0() public {
        address freshSigner = address(0xF00D);
        bytes32[] memory mini = OtpChain.build(keccak256("mini seed"), 3);

        vm.prank(freshSigner);
        QuantbitSafe fresh = QuantbitSafe(factory.createSafe(mini[3]));

        token.mint(freshSigner, AMOUNT * 10);
        vm.prank(freshSigner);
        token.approve(address(fresh), type(uint256).max);

        depositOn(fresh, freshSigner, address(token), AMOUNT, mini[2]);
        depositOn(fresh, freshSigner, address(token), AMOUNT, mini[1]);

        bytes32[] memory nextChain = OtpChain.build(keccak256("next seed"), 3);
        rechargeOn(fresh, freshSigner, nextChain[3], mini[0]);
        depositOn(fresh, freshSigner, address(token), AMOUNT, nextChain[2]);

        assertEq(fresh.getReceiptBalance(address(token)), AMOUNT * 3);
    }

    function test_RechargeConsumesCurrentProof() public {
        address freshSigner = address(0xF00D);
        bytes32[] memory mini = OtpChain.build(keccak256("mini seed"), 2);

        vm.prank(freshSigner);
        QuantbitSafe fresh = QuantbitSafe(factory.createSafe(mini[2]));
        token.mint(freshSigner, AMOUNT);
        vm.prank(freshSigner);
        token.approve(address(fresh), type(uint256).max);
        depositOn(fresh, freshSigner, address(token), AMOUNT, mini[1]);

        bytes32[] memory nextChain = OtpChain.build(keccak256("next seed"), 3);
        rechargeOn(fresh, freshSigner, nextChain[3], mini[0]);

        bytes32 actionHash = fresh.rechargeHash(mini[0], nextChain[2]);
        commitActionOn(fresh, freshSigner, actionHash);
        vm.prank(freshSigner);
        vm.expectRevert("Invalid vault proof");
        fresh.rechargeChain(nextChain[2], mini[0]);
    }

    function test_RechargeWrongCurrentProofReverts() public {
        bytes32[] memory nextChain = OtpChain.build(keccak256("next seed"), 100);
        bytes32 wrong = keccak256("wrong");
        commitAction(vault.rechargeHash(wrong, nextChain[100]));

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.rechargeChain(nextChain[100], wrong);
    }

    function test_RechargeZeroNewHeadReverts() public {
        commitAction(vault.rechargeHash(chain[99], bytes32(0)));

        vm.prank(owner);
        vm.expectRevert("Invalid new chain head");
        vault.rechargeChain(bytes32(0), chain[99]);
    }

    function test_OnlyOwnerCanRecharge() public {
        bytes32[] memory nextChain = OtpChain.build(keccak256("next seed"), 100);

        vm.prank(attacker);
        vm.expectRevert("Not vault owner");
        vault.rechargeChain(nextChain[100], chain[99]);
    }

    function test_RechargeEmitsChainRecharged() public {
        address freshSigner = address(0xF00D);
        bytes32[] memory mini = OtpChain.build(keccak256("mini seed"), 2);
        bytes32[] memory nextChain = OtpChain.build(keccak256("next seed"), 3);

        vm.prank(freshSigner);
        QuantbitSafe fresh = QuantbitSafe(factory.createSafe(mini[2]));

        token.mint(freshSigner, AMOUNT);
        vm.prank(freshSigner);
        token.approve(address(fresh), type(uint256).max);
        depositOn(fresh, freshSigner, address(token), AMOUNT, mini[1]);

        commitActionOn(fresh, freshSigner, fresh.rechargeHash(mini[0], nextChain[3]));
        vm.expectEmit(true, false, false, true, address(fresh));
        emit ChainRecharged(nextChain[3]);
        vm.prank(freshSigner);
        fresh.rechargeChain(nextChain[3], mini[0]);
    }
}
