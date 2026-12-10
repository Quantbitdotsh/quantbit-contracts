// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeReplayTest is BaseTest {
    function test_ProofFromCalldataIsNotReusable() public {
        deposit(AMOUNT * 2, 99);

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.withdraw(address(token), AMOUNT, chain[99]);
    }

    function test_AttackerWithProofCannotCall() public {
        vm.prank(attacker);
        vm.expectRevert("Not vault owner");
        vault.deposit(address(token), AMOUNT, chain[99]);
    }

    function test_StoredHeadIsNotAValidProof() public {
        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.deposit(address(token), AMOUNT, chain[100]);
    }

    function test_AttackerCannotWithdrawWithObservedProof() public {
        deposit(AMOUNT, 99);

        vm.prank(attacker);
        vm.expectRevert("Not vault owner");
        vault.withdraw(address(token), AMOUNT, chain[99]);
    }

    function test_RevealedProofCannotBeReused() public {
        deposit(AMOUNT, 99);

        bytes32 proof = chain[98];
        uint256 nonce = 21;
        bytes32 initHash = commitHash(proof, nonce, address(token), recipient, AMOUNT / 2);
        vm.prank(owner);
        vault.initTransfer(initHash);
        vm.roll(block.number + 1);
        vm.prank(owner);
        vault.finalizeTransfer(address(token), recipient, AMOUNT / 2, proof, nonce);

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.withdraw(address(token), AMOUNT / 2, proof);
    }
}
