// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {SafeReceiptToken} from "../src/SafeReceiptToken.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {BaseTest} from "./BaseTest.sol";

contract SafeReceiptTokenTest is BaseTest {
    function _receiptForToken() internal returns (SafeReceiptToken receipt) {
        deposit(AMOUNT, 99);
        receipt = SafeReceiptToken(vault.getReceiptToken(address(token)));
    }

    function test_MetadataFollowsUnderlying() public {
        SafeReceiptToken receipt = _receiptForToken();
        assertEq(receipt.name(), "qbUSD Coin");
        assertEq(receipt.symbol(), "qbUSDC");
        assertEq(receipt.decimals(), 6);
        assertEq(receipt.vault(), address(vault));
        assertEq(receipt.balanceOf(owner), AMOUNT);
    }

    function test_TransferDisabled() public {
        SafeReceiptToken receipt = _receiptForToken();

        vm.prank(owner);
        vm.expectRevert("Receipt token: transfers disabled");
        receipt.transfer(recipient, 1);
    }

    function test_TransferFromDisabled() public {
        SafeReceiptToken receipt = _receiptForToken();

        vm.prank(owner);
        vm.expectRevert("Receipt token: transfers disabled");
        receipt.transferFrom(owner, recipient, 1);
    }

    function test_ApproveDisabled() public {
        SafeReceiptToken receipt = _receiptForToken();

        vm.prank(owner);
        vm.expectRevert("Receipt token: approvals disabled");
        receipt.approve(recipient, 1);
    }

    function test_OnlyVaultCanMint() public {
        SafeReceiptToken receipt = _receiptForToken();

        vm.prank(owner);
        vm.expectRevert("Only vault can call this");
        receipt.mint(owner, 1);

        vm.prank(attacker);
        vm.expectRevert("Only vault can call this");
        receipt.mint(attacker, 1);
    }

    function test_OnlyVaultCanBurn() public {
        SafeReceiptToken receipt = _receiptForToken();

        vm.prank(owner);
        vm.expectRevert("Only vault can call this");
        receipt.burn(owner, 1);

        vm.prank(attacker);
        vm.expectRevert("Only vault can call this");
        receipt.burn(owner, 1);
    }

    function test_EighteenDecimalUnderlying() public {
        MockERC20 token18 = new MockERC20("Wrapped Ether", "WETH", 18);
        token18.mint(owner, AMOUNT);
        vm.prank(owner);
        token18.approve(address(vault), type(uint256).max);

        vm.prank(owner);
        vault.deposit(address(token18), AMOUNT, chain[99]);

        SafeReceiptToken receipt = SafeReceiptToken(vault.getReceiptToken(address(token18)));
        assertEq(receipt.decimals(), 18);
        assertEq(receipt.symbol(), "qbWETH");
        assertEq(receipt.balanceOf(owner), AMOUNT);
    }
}
