// SPDX-License-Identifier: MIT
// Derived from the upstream MIT vault implementation. See THIRD_PARTY_NOTICES.md.
pragma solidity 0.8.34;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @notice Non-transferable receipt token for a deposit in a QuantbitSafe.
/// @dev Only the vault can mint or burn. Transfers and approvals always revert.
contract SafeReceiptToken is ERC20 {
    address public vault;
    uint8 private _decimals;

    modifier onlyVault() {
        require(msg.sender == vault, "Only vault can call this");
        _;
    }

    constructor(string memory name, string memory symbol, address _vault, uint8 decimals_)
        ERC20(name, symbol)
    {
        vault = _vault;
        _decimals = decimals_;
    }

    function decimals() public view override returns (uint8) {
        return _decimals;
    }

    function mint(address to, uint256 amount) external onlyVault {
        _mint(to, amount);
    }

    function burn(address from, uint256 amount) external onlyVault {
        _burn(from, amount);
    }

    function transfer(address, uint256) public pure override returns (bool) {
        revert("Receipt token: transfers disabled");
    }

    function transferFrom(address, address, uint256) public pure override returns (bool) {
        revert("Receipt token: transfers disabled");
    }

    function approve(address, uint256) public pure override returns (bool) {
        revert("Receipt token: approvals disabled");
    }
}
