// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {Test} from "forge-std/Test.sol";
import {QuantbitSafe} from "../../src/QuantbitSafe.sol";
import {QuantbitSafeFactory} from "../../src/QuantbitSafeFactory.sol";
import {SafeReceiptToken} from "../../src/SafeReceiptToken.sol";
import {MockERC20} from "../mocks/MockERC20.sol";
import {OtpChain} from "../utils/OtpChain.sol";
import {QuantbitSafeHandler} from "./QuantbitSafeHandler.sol";

contract QuantbitSafeInvariantTest is Test {
    address internal constant OWNER = address(0xA11CE);
    address internal constant RECIPIENT = address(0xBEEF);

    QuantbitSafeFactory internal factory;
    QuantbitSafe internal vault;
    MockERC20 internal token;
    QuantbitSafeHandler internal handler;

    function setUp() public {
        bytes32[] memory chain = OtpChain.build(keccak256("invariant seed"), 100);

        factory = new QuantbitSafeFactory();
        vm.prank(OWNER);
        vault = QuantbitSafe(factory.createSafe(chain[100]));

        token = new MockERC20("USD Coin", "USDC", 6);
        handler = new QuantbitSafeHandler(vault, token, chain, RECIPIENT, OWNER);
        token.mint(OWNER, 1_000_000e6);
        vm.prank(OWNER);
        token.approve(address(vault), type(uint256).max);

        targetContract(address(handler));
    }

    function invariant_ReceiptSupplyPlusAirEqualsVaultBalance() public view {
        address receiptToken = vault.getReceiptToken(address(token));
        uint256 supply = receiptToken == address(0) ? 0 : SafeReceiptToken(receiptToken).totalSupply();
        assertEq(token.balanceOf(address(vault)), supply + vault.getAirBudget(address(token)));
    }

    function invariant_AirBudgetNeverExceedsVaultBalance() public view {
        assertLe(vault.getAirBudget(address(token)), token.balanceOf(address(vault)));
    }

    function invariant_ReceiptSupplyMatchesOwnerBalance() public view {
        address receiptToken = vault.getReceiptToken(address(token));
        if (receiptToken == address(0)) return;
        assertEq(SafeReceiptToken(receiptToken).totalSupply(), vault.getReceiptBalance(address(token)));
    }
}
