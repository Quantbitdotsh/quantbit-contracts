// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeReplayTest is BaseTest {
    function test_ProofFromCalldataIsNotReusable() public {
        deposit(AMOUNT * 2, 99);

        bytes32 proof = chain[99];
        commitAction(vault.withdrawHash(proof, address(token), AMOUNT));

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.withdraw(address(token), AMOUNT, proof);
    }

    function test_AttackerWithProofCannotCall() public {
        vm.prank(attacker);
        vm.expectRevert("Not vault owner");
        vault.deposit(address(token), AMOUNT, chain[99]);
    }

    function test_AttackerCannotWithdrawWithObservedProof() public {
        deposit(AMOUNT, 99);

        vm.prank(attacker);
        vm.expectRevert("Not vault owner");
        vault.withdraw(address(token), AMOUNT, chain[99]);
    }

    function test_StoredHeadIsNotAValidProof() public {
        bytes32 proof = chain[100];
        commitAction(vault.depositHash(proof, address(token), AMOUNT));

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.deposit(address(token), AMOUNT, proof);
    }

    function test_RevealedProofCannotBeReused() public {
        deposit(AMOUNT, 99);
        transferTo(address(token), recipient, AMOUNT / 2, 98, 21);

        bytes32 proof = chain[98];
        commitAction(vault.withdrawHash(proof, address(token), AMOUNT / 2));

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.withdraw(address(token), AMOUNT / 2, proof);
    }

    function testFuzz_UsedProofCannotBeReused(uint96 amountSeed) public {
        uint256 amount = bound(uint256(amountSeed), AMOUNT * 2, FUNDED);
        deposit(amount, 99);

        bytes32 proof = chain[99];
        commitAction(vault.depositHash(proof, address(token), AMOUNT));

        vm.prank(owner);
        vm.expectRevert("Invalid vault proof");
        vault.deposit(address(token), AMOUNT, proof);
    }
}
