// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {QuantbitSafe} from "../src/QuantbitSafe.sol";
import {OtpChain} from "./utils/OtpChain.sol";
import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeTransferTest is BaseTest {
    function test_CommitRevealTransfer() public {
        deposit(AMOUNT * 2, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 42;
        bytes32 initHash = commitHash(proof, nonce, address(token), recipient, AMOUNT);

        vm.prank(owner);
        vault.initTransfer(initHash);
        vm.roll(block.number + 1);

        uint256 recipientBefore = token.balanceOf(recipient);
        vm.prank(owner);
        vault.finalizeTransfer(address(token), recipient, AMOUNT, proof, nonce);

        assertEq(token.balanceOf(recipient) - recipientBefore, AMOUNT);
        assertEq(vault.getReceiptBalance(address(token)), AMOUNT);
    }

    function test_FinalizeEmitsTransferFinalized() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 7;
        bytes32 initHash = commitHash(proof, nonce, address(token), recipient, AMOUNT);
        vm.prank(owner);
        vault.initTransfer(initHash);
        vm.roll(block.number + 1);

        vm.expectEmit(true, true, false, true, address(vault));
        emit TransferFinalized(address(token), recipient, AMOUNT);
        vm.prank(owner);
        vault.finalizeTransfer(address(token), recipient, AMOUNT, proof, nonce);
    }

    function test_FinalizeWrongProofReverts() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 11;
        bytes32 initHash = commitHash(proof, nonce, address(token), recipient, AMOUNT);
        vm.prank(owner);
        vault.initTransfer(initHash);
        vm.roll(block.number + 1);

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.finalizeTransfer(address(token), recipient, AMOUNT, chain[97], nonce);
    }

    function test_InitNotFoundReverts() public {
        deposit(AMOUNT, 99);

        vm.prank(owner);
        vm.expectRevert("Init not found");
        vault.finalizeTransfer(address(token), recipient, AMOUNT, chain[98], 1);
    }

    function test_MustWaitOneBlockAfterInit() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 3;
        bytes32 initHash = commitHash(proof, nonce, address(token), recipient, AMOUNT);
        vm.prank(owner);
        vault.initTransfer(initHash);

        vm.prank(owner);
        vm.expectRevert("Must wait one block after init");
        vault.finalizeTransfer(address(token), recipient, AMOUNT, proof, nonce);
    }

    function test_InitExpiresAfterCommitWindow() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 4;
        bytes32 initHash = commitHash(proof, nonce, address(token), recipient, AMOUNT);
        vm.prank(owner);
        vault.initTransfer(initHash);

        vm.roll(block.number + 1);
        vm.warp(block.timestamp + 601);

        vm.prank(owner);
        vm.expectRevert("Init expired");
        vault.finalizeTransfer(address(token), recipient, AMOUNT, proof, nonce);
    }

    function test_CannotTransferToSelf() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 5;
        bytes32 initHash = commitHash(proof, nonce, address(token), owner, AMOUNT);
        vm.prank(owner);
        vault.initTransfer(initHash);
        vm.roll(block.number + 1);

        vm.prank(owner);
        vm.expectRevert("Cannot transfer to yourself");
        vault.finalizeTransfer(address(token), owner, AMOUNT, proof, nonce);
    }

    function test_InvalidRecipientReverts() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 6;
        bytes32 initHash = commitHash(proof, nonce, address(token), address(0), AMOUNT);
        vm.prank(owner);
        vault.initTransfer(initHash);
        vm.roll(block.number + 1);

        vm.prank(owner);
        vm.expectRevert("Invalid recipient");
        vault.finalizeTransfer(address(token), address(0), AMOUNT, proof, nonce);
    }

    function test_FinalizeInsufficientReceiptBalanceReverts() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 8;
        bytes32 initHash = commitHash(proof, nonce, address(token), recipient, AMOUNT * 2);
        vm.prank(owner);
        vault.initTransfer(initHash);
        vm.roll(block.number + 1);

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

        vm.prank(freshSigner);
        fresh.deposit(address(token), AMOUNT, mini[2]);
        vm.prank(freshSigner);
        fresh.deposit(address(token), AMOUNT, mini[1]);

        bytes32[] memory nextChain = OtpChain.build(keccak256("next seed"), 3);
        vm.prank(freshSigner);
        fresh.rechargeChain(nextChain[3], mini[0]);

        vm.prank(freshSigner);
        fresh.deposit(address(token), AMOUNT, nextChain[2]);

        assertEq(fresh.getReceiptBalance(address(token)), AMOUNT * 3);
    }

    function test_RechargeWrongCurrentProofReverts() public {
        bytes32[] memory nextChain = OtpChain.build(keccak256("next seed"), 100);

        vm.prank(owner);
        vm.expectRevert("Invalid recharge proof");
        vault.rechargeChain(nextChain[100], keccak256("wrong"));
    }

    function test_RechargeZeroNewHeadReverts() public {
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
        vm.prank(freshSigner);
        fresh.deposit(address(token), AMOUNT, mini[1]);

        vm.expectEmit(true, false, false, true, address(fresh));
        emit ChainRecharged(nextChain[3]);
        vm.prank(freshSigner);
        fresh.rechargeChain(nextChain[3], mini[0]);
    }
}
