// SPDX-License-Identifier: MIT
pragma solidity 0.8.34;

import {Test} from "forge-std/Test.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {QuantbitSafe} from "../src/QuantbitSafe.sol";

contract VectorConsistencyTest is Test {
    QuantbitSafe internal vault;

    function setUp() public {
        vault = new QuantbitSafe();
    }

    function test_OtpVectorsMatchKeccakChain() public view {
        string memory json = vm.readFile("spec/vectors/otp-chain.json");
        for (uint256 i = 0; i < 5; ++i) {
            string memory base = string.concat(".vectors[", vm.toString(i), "]");
            bytes32 seed = vm.parseJsonBytes32(json, string.concat(base, ".seed"));
            bytes32 expected100 = vm.parseJsonBytes32(json, string.concat(base, ".H100"));
            bytes32 head = seed;
            for (uint256 j = 0; j < 100; ++j) {
                head = keccak256(abi.encodePacked(head));
            }
            assertEq(head, expected100);
        }
    }

    function test_CommitHashVectorsMatchContract() public view {
        string memory json = vm.readFile("spec/vectors/commit-hashes.json");
        bytes32 proof = vm.parseJsonBytes32(json, ".actions.deposit.values[1]");
        address token = vm.parseJsonAddress(json, ".actions.deposit.values[2]");
        uint256 amount = vm.parseJsonUint(json, ".actions.deposit.values[3]");

        assertEq(vault.depositHash(proof, token, amount), vm.parseJsonBytes32(json, ".actions.deposit.hash"));
        assertEq(
            vault.withdrawHash(proof, token, amount), vm.parseJsonBytes32(json, ".actions.withdraw.hash")
        );
        assertEq(
            vault.fundAirBudgetHash(proof, token, amount),
            vm.parseJsonBytes32(json, ".actions.fundAirBudget.hash")
        );
        assertEq(
            vault.reclaimAirBudgetHash(proof, token),
            vm.parseJsonBytes32(json, ".actions.reclaimAirBudget.hash")
        );

        uint256 nonce = vm.parseJsonUint(json, ".actions.transfer.values[2]");
        address recipient = vm.parseJsonAddress(json, ".actions.transfer.values[4]");
        assertEq(
            vault.transferHash(proof, nonce, token, recipient, amount),
            vm.parseJsonBytes32(json, ".actions.transfer.hash")
        );

        bytes32 newHead = vm.parseJsonBytes32(json, ".actions.recharge.values[2]");
        assertEq(vault.rechargeHash(proof, newHead), vm.parseJsonBytes32(json, ".actions.recharge.hash"));
    }

    function test_Eip712VectorDigestAndSignature() public view {
        string memory json = vm.readFile("spec/vectors/eip712.json");
        bytes32 digest = _voucherDigest(json);
        assertEq(digest, vm.parseJsonBytes32(json, ".vectors[0].digest"));

        uint256 privateKey = vm.parseUint(vm.parseJsonString(json, ".privateKey"));
        bytes memory signature = vm.parseBytes(vm.parseJsonString(json, ".vectors[0].signature"));
        assertEq(ECDSA.recover(digest, signature), vm.addr(privateKey));
    }

    function _voucherDigest(string memory json) internal view returns (bytes32) {
        return keccak256(abi.encodePacked("\x19\x01", _domainSeparator(json), _voucherStructHash(json)));
    }

    function _domainSeparator(string memory json) internal view returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId)"),
                keccak256(bytes("QuantbitVoucher")),
                keccak256(bytes("1")),
                vm.parseJsonUint(json, ".domain.chainId")
            )
        );
    }

    function _voucherStructHash(string memory json) internal view returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256(
                    "Voucher(address token,uint256 amount,address recipient,uint256 deadline,bytes32 nonce,bytes32 transferCodeHash)"
                ),
                vm.parseJsonAddress(json, ".vectors[0].message.token"),
                vm.parseJsonUint(json, ".vectors[0].message.amount"),
                vm.parseJsonAddress(json, ".vectors[0].message.recipient"),
                vm.parseJsonUint(json, ".vectors[0].message.deadline"),
                vm.parseJsonBytes32(json, ".vectors[0].message.nonce"),
                vm.parseJsonBytes32(json, ".vectors[0].message.transferCodeHash")
            )
        );
    }

    function test_StorageLayoutHeadAtSlotOne() public view {
        string memory json = vm.readFile("spec/vectors/storage-layout.json");
        assertEq(vm.parseJsonString(json, ".storage[1].label"), "proofChainHead");
        assertEq(vm.parseJsonString(json, ".storage[1].slot"), "1");
        assertEq(vm.parseJsonString(json, ".storage[1].type"), "t_bytes32");
    }
}
