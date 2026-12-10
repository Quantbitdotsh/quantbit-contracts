// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {MockERC20} from "./mocks/MockERC20.sol";
import {BaseTest} from "./BaseTest.sol";

contract QuantbitSafeIsolationTest is BaseTest {
    MockERC20 internal tokenB;

    function setUp() public override {
        super.setUp();
        tokenB = new MockERC20("Wrapped Ether", "WETH", 18);
        tokenB.mint(owner, FUNDED);
        vm.prank(owner);
        tokenB.approve(address(vault), type(uint256).max);
    }

    function test_DepositTokenADoesNotAffectTokenB() public {
        deposit(AMOUNT, 99);
        assertEq(vault.getReceiptBalance(address(tokenB)), 0);
    }

    function test_WithdrawTokenADoesNotAffectTokenB() public {
        deposit(AMOUNT, 99);
        vm.prank(owner);
        vault.deposit(address(tokenB), AMOUNT, chain[98]);
        vm.prank(owner);
        vault.withdraw(address(token), AMOUNT, chain[97]);

        assertEq(vault.getReceiptBalance(address(tokenB)), AMOUNT);
    }

    function test_NeverDepositedTokenReturnsZero() public view {
        assertEq(vault.getReceiptBalance(address(tokenB)), 0);
    }

    function test_MultipleTokensAccumulateIndependently() public {
        deposit(AMOUNT, 99);
        vm.prank(owner);
        vault.deposit(address(tokenB), AMOUNT * 2, chain[98]);

        assertEq(vault.getReceiptBalance(address(token)), AMOUNT);
        assertEq(vault.getReceiptBalance(address(tokenB)), AMOUNT * 2);
    }

    function test_ReceiptTokensAreDistinct() public {
        deposit(AMOUNT, 99);
        vm.prank(owner);
        vault.deposit(address(tokenB), AMOUNT, chain[98]);

        assertTrue(vault.getReceiptToken(address(token)) != vault.getReceiptToken(address(tokenB)));
    }

    function test_AirBudgetIsolation() public {
        deposit(AMOUNT * 2, 99);
        vm.prank(owner);
        vault.deposit(address(tokenB), AMOUNT, chain[98]);
        vm.prank(owner);
        vault.fundAirBudget(address(token), AMOUNT, chain[97]);

        assertEq(vault.getAirBudget(address(tokenB)), 0);
    }

    function test_ReclaimIsolation() public {
        deposit(AMOUNT * 2, 99);
        vm.prank(owner);
        vault.deposit(address(tokenB), AMOUNT, chain[98]);
        vm.prank(owner);
        vault.fundAirBudget(address(token), AMOUNT, chain[97]);
        vm.prank(owner);
        vault.reclaimAirBudget(address(token), chain[96]);

        assertEq(vault.getReceiptBalance(address(token)), AMOUNT * 2);
        assertEq(vault.getReceiptBalance(address(tokenB)), AMOUNT);
    }

    function test_EmergencyOnlyDrainsListedToken() public {
        deposit(AMOUNT, 99);
        vm.prank(owner);
        vault.deposit(address(tokenB), AMOUNT, chain[98]);

        vm.roll(block.number + vault.EMERGENCY_DELAY_BLOCKS());
        emergencyWithdrawToken(address(token));

        assertEq(vault.getReceiptBalance(address(tokenB)), AMOUNT);
        assertEq(tokenB.balanceOf(address(vault)), AMOUNT);
    }
}
