// SPDX-License-Identifier: MIT
// Derived from the upstream MIT vault implementation. See THIRD_PARTY_NOTICES.md.
pragma solidity 0.8.34;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {SafeReceiptToken} from "./SafeReceiptToken.sol";

contract QuantbitSafe is ReentrancyGuard {
    using SafeERC20 for IERC20;

    address public owner;
    bytes32 private proofChainHead;
    bool public initialized;

    uint256 public lastActivityBlock;
    uint256 public constant EMERGENCY_DELAY_BLOCKS = 1_296_000;
    uint256 public constant COMMIT_EXPIRY_SECONDS = 600;
    uint256 public constant MINIMUM_DEPOSIT_AMOUNT = 1e6;

    mapping(address => address) public receiptTokens;
    mapping(bytes32 => InitData) private inits;
    mapping(bytes32 => bool) public usedVoucherNonces;
    mapping(address => uint256) private airBudgets;

    struct InitData {
        uint256 blockNumber;
        uint256 timestamp;
        bool used;
    }

    bytes32 private constant _VOUCHER_DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId)");
    bytes32 private constant _VOUCHER_NAME_HASH = keccak256(bytes("QuantbitVoucher"));
    bytes32 private constant _VOUCHER_VERSION_HASH = keccak256(bytes("1"));

    bytes32 private constant _VOUCHER_TYPEHASH = keccak256(
        "Voucher(address token,uint256 amount,address recipient,uint256 deadline,bytes32 nonce,bytes32 transferCodeHash)"
    );

    event TokenDeposited(address indexed token, uint256 amount, address indexed receiptToken);
    event TokenWithdrawn(address indexed token, uint256 amount);
    event TransferInitiated(bytes32 indexed initHash);
    event TransferFinalized(address indexed token, address indexed to, uint256 amount);
    event ReceiptTokenCreated(address indexed token, address indexed receiptToken);
    event ChainRecharged(bytes32 newHead);
    event AirBudgetFunded(address indexed token, uint256 amount);
    event AirBudgetReclaimed(address indexed token, uint256 amount);
    event EmergencyExit(address indexed token, uint256 amount);
    event VoucherClaimed(
        bytes32 indexed nonce, address indexed token, uint256 amount, address indexed recipient
    );

    modifier onlyOwner() {
        require(msg.sender == owner, "Not vault owner");
        _;
    }

    modifier notInitialized() {
        require(!initialized, "Already initialized");
        _;
    }

    function initialize(address _owner, bytes32 _initialChainHead) external notInitialized {
        owner = _owner;
        proofChainHead = _initialChainHead;
        initialized = true;
        lastActivityBlock = block.number;
    }

    function _consumeProof(bytes32 proof) internal {
        require(keccak256(abi.encodePacked(proof)) == proofChainHead, "Invalid vault proof");
        proofChainHead = proof;
    }

    function _getOrCreateReceiptToken(address tokenAddress) internal returns (address) {
        if (receiptTokens[tokenAddress] != address(0)) {
            return receiptTokens[tokenAddress];
        }

        string memory name;
        string memory symbol;

        try ITokenMetadata(tokenAddress).name() returns (string memory n) {
            name = string(abi.encodePacked("qb", n));
        } catch {
            name = "qbToken";
        }

        try ITokenMetadata(tokenAddress).symbol() returns (string memory s) {
            symbol = string(abi.encodePacked("qb", s));
        } catch {
            symbol = "qbTKN";
        }

        uint8 underlyingDecimals = 18;
        try ITokenMetadata(tokenAddress).decimals() returns (uint8 d) {
            underlyingDecimals = d;
        } catch {}

        SafeReceiptToken receiptToken = new SafeReceiptToken(name, symbol, address(this), underlyingDecimals);
        receiptTokens[tokenAddress] = address(receiptToken);

        emit ReceiptTokenCreated(tokenAddress, address(receiptToken));
        return address(receiptToken);
    }

    // ── Deposit tokens into the vault ────────────────────────────────────────
    function deposit(address tokenAddress, uint256 amount, bytes32 proof) external onlyOwner nonReentrant {
        _consumeProof(proof);
        require(amount >= MINIMUM_DEPOSIT_AMOUNT, "Amount below minimum");

        uint256 balanceBefore = IERC20(tokenAddress).balanceOf(address(this));
        IERC20(tokenAddress).safeTransferFrom(msg.sender, address(this), amount);
        uint256 received = IERC20(tokenAddress).balanceOf(address(this)) - balanceBefore;

        address receiptTokenAddress = _getOrCreateReceiptToken(tokenAddress);
        SafeReceiptToken(receiptTokenAddress).mint(owner, received);

        lastActivityBlock = block.number;
        emit TokenDeposited(tokenAddress, received, receiptTokenAddress);
    }

    // ── Withdraw tokens from the vault ───────────────────────────────────────
    function withdraw(address tokenAddress, uint256 amount, bytes32 proof) external onlyOwner nonReentrant {
        _consumeProof(proof);
        require(amount > 0, "Amount must be greater than zero");

        address receiptTokenAddress = receiptTokens[tokenAddress];
        require(receiptTokenAddress != address(0), "Token not deposited");
        require(
            SafeReceiptToken(receiptTokenAddress).balanceOf(owner) >= amount, "Insufficient receipt balance"
        );

        SafeReceiptToken(receiptTokenAddress).burn(owner, amount);
        IERC20(tokenAddress).safeTransfer(owner, amount);

        lastActivityBlock = block.number;
        emit TokenWithdrawn(tokenAddress, amount);
    }

    // ── Step 1 of the commit-reveal transfer ─────────────────────────────────
    function initTransfer(bytes32 initHash) external onlyOwner {
        require(inits[initHash].blockNumber == 0, "Init already exists");

        inits[initHash] = InitData({blockNumber: block.number, timestamp: block.timestamp, used: false});

        lastActivityBlock = block.number;
        emit TransferInitiated(initHash);
    }

    // ── Step 2 of the commit-reveal transfer ─────────────────────────────────
    function finalizeTransfer(address tokenAddress, address to, uint256 amount, bytes32 proof, uint256 nonce)
        external
        onlyOwner
        nonReentrant
    {
        _consumeProof(proof);
        require(amount > 0, "Amount must be greater than zero");
        require(to != address(0), "Invalid recipient");
        require(to != msg.sender, "Cannot transfer to yourself");

        bytes32 initHash = keccak256(abi.encodePacked(proof, nonce, tokenAddress, to, amount));
        InitData storage init = inits[initHash];
        require(init.blockNumber != 0, "Init not found");
        require(!init.used, "Init already used");
        require(block.number > init.blockNumber, "Must wait one block after init");
        require(block.timestamp <= init.timestamp + COMMIT_EXPIRY_SECONDS, "Init expired");

        init.used = true;

        address receiptTokenAddress = receiptTokens[tokenAddress];
        require(receiptTokenAddress != address(0), "Token not deposited");
        require(
            SafeReceiptToken(receiptTokenAddress).balanceOf(owner) >= amount, "Insufficient receipt balance"
        );

        SafeReceiptToken(receiptTokenAddress).burn(owner, amount);
        IERC20(tokenAddress).safeTransfer(to, amount);

        lastActivityBlock = block.number;
        emit TransferFinalized(tokenAddress, to, amount);
    }

    // ── OTP chain: recharge when the chain is exhausted ──────────────────────
    function rechargeChain(bytes32 newHead, bytes32 currentProof) external onlyOwner {
        require(keccak256(abi.encodePacked(currentProof)) == proofChainHead, "Invalid recharge proof");
        require(newHead != bytes32(0), "Invalid new chain head");
        proofChainHead = newHead;
        lastActivityBlock = block.number;
        emit ChainRecharged(newHead);
    }

    // ── Move receipt balance into the offline voucher budget ─────────────────
    function fundAirBudget(address token, uint256 amount, bytes32 proof) external onlyOwner nonReentrant {
        _consumeProof(proof);
        require(amount > 0, "Amount must be greater than zero");

        address receiptTokenAddress = receiptTokens[token];
        require(receiptTokenAddress != address(0), "Token not deposited");
        require(
            SafeReceiptToken(receiptTokenAddress).balanceOf(owner) >= amount, "Insufficient receipt balance"
        );

        SafeReceiptToken(receiptTokenAddress).burn(owner, amount);
        airBudgets[token] += amount;

        lastActivityBlock = block.number;
        emit AirBudgetFunded(token, amount);
    }

    // ── Reclaim the unused voucher budget ────────────────────────────────────
    function reclaimAirBudget(address token, bytes32 proof) external onlyOwner nonReentrant {
        _consumeProof(proof);
        uint256 budget = airBudgets[token];
        require(budget > 0, "No air budget to reclaim");

        airBudgets[token] = 0;

        address receiptTokenAddress = _getOrCreateReceiptToken(token);
        SafeReceiptToken(receiptTokenAddress).mint(owner, budget);

        lastActivityBlock = block.number;
        emit AirBudgetReclaimed(token, budget);
    }

    // ── Redeem an offline-signed EIP-712 voucher ─────────────────────────────
    function claimVoucher(
        address token,
        uint256 amount,
        address recipient,
        uint256 deadline,
        bytes32 nonce,
        bytes32 transferCodeHash,
        bytes calldata signature
    ) external nonReentrant {
        require(token != address(0), "Invalid token");
        require(recipient != address(0), "Invalid recipient");
        require(amount > 0, "Zero amount");
        require(block.timestamp <= deadline, "Voucher expired");
        require(!usedVoucherNonces[nonce], "Voucher already redeemed");
        require(airBudgets[token] >= amount, "Insufficient air budget");

        bytes32 domainSeparator = keccak256(
            abi.encode(_VOUCHER_DOMAIN_TYPEHASH, _VOUCHER_NAME_HASH, _VOUCHER_VERSION_HASH, block.chainid)
        );

        bytes32 structHash = keccak256(
            abi.encode(_VOUCHER_TYPEHASH, token, amount, recipient, deadline, nonce, transferCodeHash)
        );

        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", domainSeparator, structHash));
        address signer = ECDSA.recover(digest, signature);
        require(signer == owner, "Sig not from vault owner");

        usedVoucherNonces[nonce] = true;
        airBudgets[token] -= amount;
        lastActivityBlock = block.number;

        IERC20(token).safeTransfer(recipient, amount);
        emit VoucherClaimed(nonce, token, amount, recipient);
    }

    // ── Emergency: withdraw after prolonged inactivity ───────────────────────
    function emergencyWithdraw(address[] calldata tokenAddresses) external onlyOwner nonReentrant {
        require(
            block.number >= lastActivityBlock + EMERGENCY_DELAY_BLOCKS, "Emergency withdraw not yet available"
        );

        for (uint256 i = 0; i < tokenAddresses.length; ++i) {
            address tokenAddress = tokenAddresses[i];
            uint256 balance = IERC20(tokenAddress).balanceOf(address(this));
            if (balance > 0) {
                IERC20(tokenAddress).safeTransfer(owner, balance);
                emit EmergencyExit(tokenAddress, balance);
            }
        }
    }

    // ── View functions ───────────────────────────────────────────────────────

    function getReceiptToken(address tokenAddress) external view returns (address) {
        return receiptTokens[tokenAddress];
    }

    function getReceiptBalance(address tokenAddress) external view returns (uint256) {
        address receiptTokenAddress = receiptTokens[tokenAddress];
        if (receiptTokenAddress == address(0)) return 0;
        return SafeReceiptToken(receiptTokenAddress).balanceOf(owner);
    }

    function getAirBudget(address token) external view returns (uint256) {
        return airBudgets[token];
    }

    function getEmergencyWithdrawAvailableBlock() external view returns (uint256) {
        return lastActivityBlock + EMERGENCY_DELAY_BLOCKS;
    }
}

interface ITokenMetadata {
    function name() external view returns (string memory);
    function symbol() external view returns (string memory);
    function decimals() external view returns (uint8);
}
