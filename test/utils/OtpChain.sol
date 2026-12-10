// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

/// @notice Builds a one-way hash chain: H0 = seed, Hn = keccak256(Hn-1).
/// @dev The contract stores H100 and accepts H99 downwards.
library OtpChain {
    function build(bytes32 seed, uint256 depth) internal pure returns (bytes32[] memory chain) {
        chain = new bytes32[](depth + 1);
        chain[0] = seed;
        for (uint256 i = 1; i <= depth; ++i) {
            chain[i] = keccak256(abi.encodePacked(chain[i - 1]));
        }
    }
}
