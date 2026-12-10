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

    uint256 public lastActivityTimestamp;
    uint256 public constant EMERGENCY_DELAY_SECONDS = 180 days;
    uint256 public constant COMMIT_EXPIRY_SECONDS = 600;
    uint256 public constant MINIMUM_DEPOSIT_AMOUNT = 1e6;

    uint8 public constant ACTION_DEPOSIT = 1;
    uint8 public constant ACTION_WITHDRAW = 2;
    uint8 public constant ACTION_TRANSFER = 3;
    uint8 public constant ACTION_RECHARGE = 4;
    uint8 public constant ACTION_FUND_AIR_BUDGET = 5;
    uint8 public constant ACTION_RECLAIM_AIR_BUDGET = 6;

    mapping(address => address) public receiptTokens;
    mapping(bytes32 => ActionData) private actions;
    mapping(bytes32 => bool) public usedVoucherNonces;
    mapping(address => uint256) private airBudgets;

    struct ActionData {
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
    event ActionCommitted(bytes32 indexed actionHash);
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
        lastActivityTimestamp = block.timestamp;
    }

    function _consumeProof(bytes32 proof) internal {
        require(keccak256(abi.encodePacked(proof)) == proofChainHead, "Invalid vault proof");
        proofChainHead = proof;
    }

    function _consumeAction(bytes32 actionHash) internal {
        ActionData storage action = actions[actionHash];
        require(action.timestamp != 0, "Action not committed");
        require(!action.used, "Action already used");
        require(block.timestamp > action.timestamp, "Must wait one second after commit");
        require(block.timestamp <= action.timestamp + COMMIT_EXPIRY_SECONDS, "Action expired");
        action.used = true;
    }

    function commitAction(bytes32 actionHash) external onlyOwner {
        require(actionHash != bytes32(0), "Invalid action hash");
        require(actions[actionHash].timestamp == 0, "Action already committed");
        actions[actionHash] = ActionData({timestamp: block.timestamp, used: false});
        lastActivityTimestamp = block.timestamp;
        emit ActionCommitted(actionHash);
    }

    function getActionState(bytes32 actionHash) external view returns (uint256 timestamp, bool used) {
        ActionData storage action = actions[actionHash];
        return (action.timestamp, action.used);
    }

    function depositHash(bytes32 proof, address tokenAddress, uint256 amount) public pure returns (bytes32) {
        return keccak256(abi.encode(ACTION_DEPOSIT, proof, tokenAddress, amount));
    }

    function withdrawHash(bytes32 proof, address tokenAddress, uint256 amount) public pure returns (bytes32) {
        return keccak256(abi.encode(ACTION_WITHDRAW, proof, tokenAddress, amount));
    }

    function transferHash(bytes32 proof, uint256 nonce, address tokenAddress, address to, uint256 amount)
        public
        pure
        returns (bytes32)
    {
        return keccak256(abi.encode(ACTION_TRANSFER, proof, nonce, tokenAddress, to, amount));
    }

    function rechargeHash(bytes32 currentProof, bytes32 newHead) public pure returns (bytes32) {
        return keccak256(abi.encode(ACTION_RECHARGE, currentProof, newHead));
    }

    function fundAirBudgetHash(bytes32 proof, address tokenAddress, uint256 amount)
        public
        pure
        returns (bytes32)
    {
        return keccak256(abi.encode(ACTION_FUND_AIR_BUDGET, proof, tokenAddress, amount));
    }

    function reclaimAirBudgetHash(bytes32 proof, address tokenAddress) public pure returns (bytes32) {
        return keccak256(abi.encode(ACTION_RECLAIM_AIR_BUDGET, proof, tokenAddress));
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
        _consumeAction(depositHash(proof, tokenAddress, amount));
        _consumeProof(proof);
        require(amount >= MINIMUM_DEPOSIT_AMOUNT, "Amount below minimum");

        uint256 balanceBefore = IERC20(tokenAddress).balanceOf(address(this));
        IERC20(tokenAddress).safeTransferFrom(msg.sender, address(this), amount);
        uint256 received = IERC20(tokenAddress).balanceOf(address(this)) - balanceBefore;

        address receiptTokenAddress = _getOrCreateReceiptToken(tokenAddress);
        SafeReceiptToken(receiptTokenAddress).mint(owner, received);

        lastActivityTimestamp = block.timestamp;
        emit TokenDeposited(tokenAddress, received, receiptTokenAddress);
    }

    // ── Withdraw tokens from the vault ───────────────────────────────────────
    function withdraw(address tokenAddress, uint256 amount, bytes32 proof) external onlyOwner nonReentrant {
        _consumeAction(withdrawHash(proof, tokenAddress, amount));
        _consumeProof(proof);
        require(amount > 0, "Amount must be greater than zero");

        address receiptTokenAddress = receiptTokens[tokenAddress];
        require(receiptTokenAddress != address(0), "Token not deposited");
        require(
            SafeReceiptToken(receiptTokenAddress).balanceOf(owner) >= amount, "Insufficient receipt balance"
        );

        SafeReceiptToken(receiptTokenAddress).burn(owner, amount);
        IERC20(tokenAddress).safeTransfer(owner, amount);

        lastActivityTimestamp = block.timestamp;
        emit TokenWithdrawn(tokenAddress, amount);
    }

    // ── Step 2 of the commit-reveal transfer ─────────────────────────────────
    function finalizeTransfer(address tokenAddress, address to, uint256 amount, bytes32 proof, uint256 nonce)
        external
        onlyOwner
        nonReentrant
    {
        _consumeAction(transferHash(proof, nonce, tokenAddress, to, amount));
        _consumeProof(proof);
        require(amount > 0, "Amount must be greater than zero");
        require(to != address(0), "Invalid recipient");
        require(to != msg.sender, "Cannot transfer to yourself");

        address receiptTokenAddress = receiptTokens[tokenAddress];
        require(receiptTokenAddress != address(0), "Token not deposited");
        require(
            SafeReceiptToken(receiptTokenAddress).balanceOf(owner) >= amount, "Insufficient receipt balance"
        );

        SafeReceiptToken(receiptTokenAddress).burn(owner, amount);
        IERC20(tokenAddress).safeTransfer(to, amount);

        lastActivityTimestamp = block.timestamp;
        emit TransferFinalized(tokenAddress, to, amount);
    }

    // ── OTP chain: recharge when the chain is exhausted ──────────────────────
    function rechargeChain(bytes32 newHead, bytes32 currentProof) external onlyOwner {
        _consumeAction(rechargeHash(currentProof, newHead));
        _consumeProof(currentProof);
        require(newHead != bytes32(0), "Invalid new chain head");
        proofChainHead = newHead;
        lastActivityTimestamp = block.timestamp;
        emit ChainRecharged(newHead);
    }

    // ── Move receipt balance into the offline voucher budget ─────────────────
    function fundAirBudget(address token, uint256 amount, bytes32 proof) external onlyOwner nonReentrant {
        _consumeAction(fundAirBudgetHash(proof, token, amount));
        _consumeProof(proof);
        require(amount > 0, "Amount must be greater than zero");

        address receiptTokenAddress = receiptTokens[token];
        require(receiptTokenAddress != address(0), "Token not deposited");
        require(
            SafeReceiptToken(receiptTokenAddress).balanceOf(owner) >= amount, "Insufficient receipt balance"
        );

        SafeReceiptToken(receiptTokenAddress).burn(owner, amount);
        airBudgets[token] += amount;

        lastActivityTimestamp = block.timestamp;
        emit AirBudgetFunded(token, amount);
    }

    // ── Reclaim the unused voucher budget ────────────────────────────────────
    function reclaimAirBudget(address token, bytes32 proof) external onlyOwner nonReentrant {
        _consumeAction(reclaimAirBudgetHash(proof, token));
        _consumeProof(proof);
        uint256 budget = airBudgets[token];
        require(budget > 0, "No air budget to reclaim");

        airBudgets[token] = 0;

        address receiptTokenAddress = _getOrCreateReceiptToken(token);
        SafeReceiptToken(receiptTokenAddress).mint(owner, budget);

        lastActivityTimestamp = block.timestamp;
        emit AirBudgetReclaimed(token, budget);
    }

    // ── Redeem an offline-signed EIP-712 voucher ─────────────────────────────
    /// @notice Redeems a voucher from the air budget.
    /// @dev WARNING: this path is authorised by the owner's ECDSA signature alone. No OTP proof is
    ///      required. It is single-factor by design until Prism Notes replace it (status: Research).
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
        lastActivityTimestamp = block.timestamp;

        IERC20(token).safeTransfer(recipient, amount);
        emit VoucherClaimed(nonce, token, amount, recipient);
    }

    // ── Emergency: withdraw after prolonged inactivity ───────────────────────
    function emergencyWithdraw(address[] calldata tokenAddresses) external onlyOwner nonReentrant {
        require(
            block.timestamp >= lastActivityTimestamp + EMERGENCY_DELAY_SECONDS,
            "Emergency withdraw not yet available"
        );

        for (uint256 i = 0; i < tokenAddresses.length; ++i) {
            address tokenAddress = tokenAddresses[i];
            address receiptTokenAddress = receiptTokens[tokenAddress];

            if (receiptTokenAddress != address(0)) {
                uint256 supply = SafeReceiptToken(receiptTokenAddress).totalSupply();
                if (supply > 0) {
                    SafeReceiptToken(receiptTokenAddress).burn(owner, supply);
                }
            }
            airBudgets[tokenAddress] = 0;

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

    function getEmergencyWithdrawAvailableAt() external view returns (uint256) {
        return lastActivityTimestamp + EMERGENCY_DELAY_SECONDS;
    }
}

interface ITokenMetadata {
    function name() external view returns (string memory);
    function symbol() external view returns (string memory);
    function decimals() external view returns (uint8);
}
