// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {Test} from "forge-std/Test.sol";
import {QuantbitSafe} from "../../src/QuantbitSafe.sol";
import {MockERC20} from "../mocks/MockERC20.sol";

contract QuantbitSafeHandler is Test {
    QuantbitSafe public immutable vault;
    MockERC20 public immutable token;
    address public immutable recipient;
    address public immutable owner;

    bytes32[] internal chain;
    uint256 public nextProof;
    bytes32 public lastUsedProof;

    constructor(
        QuantbitSafe vault_,
        MockERC20 token_,
        bytes32[] memory chain_,
        address recipient_,
        address owner_
    ) {
        vault = vault_;
        token = token_;
        chain = chain_;
        recipient = recipient_;
        owner = owner_;
        nextProof = chain_.length - 2;
    }

    function _nextProof() internal returns (bytes32 proof, bool ok) {
        if (nextProof == 0) return (bytes32(0), false);
        proof = chain[nextProof];
        nextProof -= 1;
        ok = true;
    }

    function deposit(uint256 amountSeed) external {
        uint256 balance = token.balanceOf(owner);
        uint256 minimum = vault.MINIMUM_DEPOSIT_AMOUNT();
        if (balance < minimum) return;

        (bytes32 proof, bool ok) = _nextProof();
        if (!ok) return;

        uint256 amount = bound(amountSeed, minimum, balance);
        bytes32 hash = vault.depositHash(proof, address(token), amount);
        vm.prank(owner);
        vault.commitAction(hash);
        vm.warp(block.timestamp + 1);

        vm.prank(owner);
        vault.deposit(address(token), amount, proof);
        lastUsedProof = proof;
    }

    function withdraw(uint256 amountSeed) external {
        uint256 receipt = vault.getReceiptBalance(address(token));
        if (receipt == 0) return;

        (bytes32 proof, bool ok) = _nextProof();
        if (!ok) return;

        uint256 amount = bound(amountSeed, 1, receipt);
        bytes32 hash = vault.withdrawHash(proof, address(token), amount);
        vm.prank(owner);
        vault.commitAction(hash);
        vm.warp(block.timestamp + 1);

        vm.prank(owner);
        vault.withdraw(address(token), amount, proof);
        lastUsedProof = proof;
    }

    function fundAirBudget(uint256 amountSeed) external {
        uint256 receipt = vault.getReceiptBalance(address(token));
        if (receipt == 0) return;

        (bytes32 proof, bool ok) = _nextProof();
        if (!ok) return;

        uint256 amount = bound(amountSeed, 1, receipt);
        bytes32 hash = vault.fundAirBudgetHash(proof, address(token), amount);
        vm.prank(owner);
        vault.commitAction(hash);
        vm.warp(block.timestamp + 1);

        vm.prank(owner);
        vault.fundAirBudget(address(token), amount, proof);
        lastUsedProof = proof;
    }

    function reclaimAirBudget() external {
        if (vault.getAirBudget(address(token)) == 0) return;

        (bytes32 proof, bool ok) = _nextProof();
        if (!ok) return;

        bytes32 hash = vault.reclaimAirBudgetHash(proof, address(token));
        vm.prank(owner);
        vault.commitAction(hash);
        vm.warp(block.timestamp + 1);

        vm.prank(owner);
        vault.reclaimAirBudget(address(token), proof);
        lastUsedProof = proof;
    }

    function transferTo(uint256 amountSeed) external {
        uint256 receipt = vault.getReceiptBalance(address(token));
        if (receipt == 0) return;

        (bytes32 proof, bool ok) = _nextProof();
        if (!ok) return;

        uint256 amount = bound(amountSeed, 1, receipt);
        uint256 nonce = block.timestamp;
        bytes32 hash = vault.transferHash(proof, nonce, address(token), recipient, amount);
        vm.prank(owner);
        vault.commitAction(hash);
        vm.warp(block.timestamp + 1);

        vm.prank(owner);
        vault.finalizeTransfer(address(token), recipient, amount, proof, nonce);
        lastUsedProof = proof;
    }
}
