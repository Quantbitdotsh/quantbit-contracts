// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {Test} from "forge-std/Test.sol";
import {QuantbitSafe} from "../src/QuantbitSafe.sol";
import {QuantbitSafeFactory} from "../src/QuantbitSafeFactory.sol";
import {SafeReceiptToken} from "../src/SafeReceiptToken.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {OtpChain} from "./utils/OtpChain.sol";

abstract contract BaseTest is Test {
    uint256 internal constant OWNER_PK = 0xA11CE;
    address internal owner;
    address internal attacker = address(0xBAD);
    address internal recipient = address(0xB0B);

    QuantbitSafeFactory internal factory;
    QuantbitSafe internal vault;
    MockERC20 internal token;
    bytes32[] internal chain;

    uint256 internal constant AMOUNT = 1_000_000;
    uint256 internal constant FUNDED = 100_000e6;
    bytes32 internal constant SEED = keccak256("quantbit b2 test seed");

    event ChainRecharged(bytes32 newHead);
    event AirBudgetFunded(address indexed token, uint256 amount);
    event AirBudgetReclaimed(address indexed token, uint256 amount);
    event ReceiptTokenCreated(address indexed token, address indexed receiptToken);
    event TransferFinalized(address indexed token, address indexed to, uint256 amount);
    event VoucherClaimed(
        bytes32 indexed nonce, address indexed token, uint256 amount, address indexed recipient
    );

    function setUp() public virtual {
        owner = vm.addr(OWNER_PK);
        chain = OtpChain.build(SEED, 100);

        factory = new QuantbitSafeFactory();
        vm.prank(owner);
        vault = QuantbitSafe(factory.createSafe(chain[100]));

        token = new MockERC20("USD Coin", "USDC", 6);
        token.mint(owner, FUNDED);
        vm.prank(owner);
        token.approve(address(vault), type(uint256).max);
    }

    function commitAction(bytes32 actionHash) internal {
        vm.prank(owner);
        vault.commitAction(actionHash);
        vm.warp(block.timestamp + 1);
    }

    function commitActionOn(QuantbitSafe target, address who, bytes32 actionHash) internal {
        vm.prank(who);
        target.commitAction(actionHash);
        vm.warp(block.timestamp + 1);
    }

    function deposit(uint256 amount, uint256 proofIndex) internal {
        depositToken(address(token), amount, proofIndex);
    }

    function depositToken(address tokenAddress, uint256 amount, uint256 proofIndex) internal {
        bytes32 proof = chain[proofIndex];
        commitAction(vault.depositHash(proof, tokenAddress, amount));
        vm.prank(owner);
        vault.deposit(tokenAddress, amount, proof);
    }

    function withdraw(uint256 amount, uint256 proofIndex) internal {
        withdrawToken(address(token), amount, proofIndex);
    }

    function withdrawToken(address tokenAddress, uint256 amount, uint256 proofIndex) internal {
        bytes32 proof = chain[proofIndex];
        commitAction(vault.withdrawHash(proof, tokenAddress, amount));
        vm.prank(owner);
        vault.withdraw(tokenAddress, amount, proof);
    }

    function fundAir(uint256 amount, uint256 proofIndex) internal {
        fundAirToken(address(token), amount, proofIndex);
    }

    function fundAirToken(address tokenAddress, uint256 amount, uint256 proofIndex) internal {
        bytes32 proof = chain[proofIndex];
        commitAction(vault.fundAirBudgetHash(proof, tokenAddress, amount));
        vm.prank(owner);
        vault.fundAirBudget(tokenAddress, amount, proof);
    }

    function reclaimAir(uint256 proofIndex) internal {
        reclaimAirToken(address(token), proofIndex);
    }

    function reclaimAirToken(address tokenAddress, uint256 proofIndex) internal {
        bytes32 proof = chain[proofIndex];
        commitAction(vault.reclaimAirBudgetHash(proof, tokenAddress));
        vm.prank(owner);
        vault.reclaimAirBudget(tokenAddress, proof);
    }

    function transferTo(address tokenAddress, address to, uint256 amount, uint256 proofIndex, uint256 nonce)
        internal
    {
        bytes32 proof = chain[proofIndex];
        commitAction(vault.transferHash(proof, nonce, tokenAddress, to, amount));
        vm.prank(owner);
        vault.finalizeTransfer(tokenAddress, to, amount, proof, nonce);
    }

    function depositOn(QuantbitSafe target, address who, address tokenAddress, uint256 amount, bytes32 proof)
        internal
    {
        commitActionOn(target, who, target.depositHash(proof, tokenAddress, amount));
        vm.prank(who);
        target.deposit(tokenAddress, amount, proof);
    }

    function rechargeOn(QuantbitSafe target, address who, bytes32 newHead, bytes32 currentProof) internal {
        commitActionOn(target, who, target.rechargeHash(currentProof, newHead));
        vm.prank(who);
        target.rechargeChain(newHead, currentProof);
    }

    function createSafeFor(address who, bytes32 seed) internal returns (QuantbitSafe safe) {
        bytes32[] memory newChain = OtpChain.build(seed, 100);
        vm.prank(who);
        safe = QuantbitSafe(factory.createSafe(newChain[newChain.length - 1]));
    }

    function commitHash(bytes32 proof, uint256 nonce, address tokenAddress, address to, uint256 amount)
        internal
        pure
        returns (bytes32)
    {
        return keccak256(abi.encode(uint8(3), proof, nonce, tokenAddress, to, amount));
    }

    function voucherDigest(
        address tokenAddress,
        uint256 amount,
        address to,
        uint256 deadline,
        bytes32 nonce,
        bytes32 transferCodeHash
    ) internal view returns (bytes32) {
        bytes32 domainSeparator = keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId)"),
                keccak256(bytes("QuantbitVoucher")),
                keccak256(bytes("1")),
                block.chainid
            )
        );
        bytes32 structHash = keccak256(
            abi.encode(
                keccak256(
                    "Voucher(address token,uint256 amount,address recipient,uint256 deadline,bytes32 nonce,bytes32 transferCodeHash)"
                ),
                tokenAddress,
                amount,
                to,
                deadline,
                nonce,
                transferCodeHash
            )
        );
        return keccak256(abi.encodePacked("\x19\x01", domainSeparator, structHash));
    }

    function signVoucher(
        uint256 privateKey,
        address tokenAddress,
        uint256 amount,
        address to,
        uint256 deadline,
        bytes32 nonce,
        bytes32 transferCodeHash
    ) internal returns (bytes memory signature) {
        bytes32 digest = voucherDigest(tokenAddress, amount, to, deadline, nonce, transferCodeHash);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(privateKey, digest);
        signature = abi.encodePacked(r, s, v);
    }

    function emergencyWithdrawToken(address tokenAddress) internal {
        address[] memory tokens = new address[](1);
        tokens[0] = tokenAddress;
        vm.prank(owner);
        vault.emergencyWithdraw(tokens);
    }
}
