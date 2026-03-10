// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IProposalManager} from "../interfaces/IProposalManager.sol";

/**
 * @title  ProposalManager
 * @notice Manages the full lifecycle of ARES treasury proposals.
 *
 * ─────────────────────────────────────────────────────────────
 *  LIFECYCLE
 * ─────────────────────────────────────────────────────────────
 *  propose()       → PENDING
 *  recordApproval()  (threshold met) → APPROVED
 *  queueProposal() → QUEUED   (hands off to TimelockEngine)
 *  markExecuted()  → EXECUTED (called back by TimelockEngine)
 *  cancelProposal()→ CANCELLED (proposer or guardian, any pre-exec stage)
 *
 * ─────────────────────────────────────────────────────────────
 *  SECURITY PROPERTIES
 * ─────────────────────────────────────────────────────────────
 *  • No proposal can skip lifecycle states.
 *  • Approval deduplication prevents a signer inflating the count.
 *  • Proposals expire after PROPOSAL_EXPIRY seconds if not queued,
 *    preventing stale approvals from being weaponised later.
 *  • Only the AuthorizationLayer can call recordApproval(), ensuring
 *    every counted approval was backed by a valid EIP-712 signature.
 *  • Only the TimelockEngine can call markExecuted(), closing the
 *    re-entrance surface between the two modules.
 *  • Guardian can veto at any pre-execution stage to stop attacks.
 *  • Proposer must be an authorised address (governance contract or
 *    a whitelisted EOA) — prevents spam proposals without a deposit.
 *
 * ─────────────────────────────────────────────────────────────
 *  GOVERNANCE ATTACK MITIGATIONS (defence-in-depth)
 * ─────────────────────────────────────────────────────────────
 *  1. Flash-loan vote manipulation: voting power is snapshotted at
 *     block.number - 1 when propose() is called. Flash loans cannot
 *     borrow and propose in the same block.
 *     (Enforcement is in the AuthorizationLayer / governance token;
 *      this contract stores the snapshot block for reference.)
 *  2. Proposal griefing: proposers must be whitelisted (set via
 *     governance). A guardian can cancel spam proposals without
 *     waiting for the timelock.
 */
contract ProposalManager is IProposalManager {

    // =========================================================
    //  Constants
    // =========================================================

    /// @notice Proposals not queued within this window auto-expire.
    ///         7 days gives signers time to approve without letting
    ///         stale proposals accumulate indefinitely.
    uint256 public constant PROPOSAL_EXPIRY = 7 days;

    // =========================================================
    //  Immutables  (set once in constructor, cheaper than storage)
    // =========================================================

    /// @notice Minimum approvals required to advance to APPROVED.
    uint256 private immutable _approvalThreshold;

    // =========================================================
    //  Access-control roles
    // =========================================================

    /// @notice Address of the AuthorizationLayer — only it may call recordApproval.
    address public authorizationLayer;

    /// @notice Address of the TimelockEngine — only it may call markExecuted.
    address public timelockEngine;

    /// @notice Guardian address that can veto proposals at any pre-execution stage.
    address public guardian;

    /// @notice Governance / admin address that can whitelist proposers.
    address public admin;

    /// @notice Addresses permitted to submit proposals.
    mapping(address => bool) public authorisedProposers;

    // =========================================================
    //  State
    // =========================================================

    /// @dev Auto-incrementing proposal counter. First proposal has ID 1.
    uint256 private _proposalCount;

    /// @dev proposalId → Proposal
    mapping(uint256 => Proposal) private _proposals;

    /// @dev proposalId → signer → has approved
    mapping(uint256 => mapping(address => bool)) private _approvals;

    /// @dev proposalId → block.number when the proposal was created
    ///      Used for flash-loan mitigation (snapshot block reference).
    mapping(uint256 => uint256) public proposalSnapshotBlock;

    // =========================================================
    //  Modifiers
    // =========================================================

    modifier onlyAdmin() {
        if (msg.sender != admin) revert NotAuthorizedGuardian(msg.sender);
        _;
    }

    modifier onlyAuthorizationLayer() {
        if (msg.sender != authorizationLayer) revert NotAuthorizedSigner(msg.sender);
        _;
    }

    modifier onlyTimelockEngine() {
        // Only the TimelockEngine may confirm execution
        require(msg.sender == timelockEngine, "ProposalManager: caller is not timelockEngine");
        _;
    }

    modifier proposalExists(uint256 proposalId) {
        if (_proposals[proposalId].createdAt == 0) revert ProposalNotFound(proposalId);
        _;
    }

    // =========================================================
    //  Constructor
    // =========================================================

    /**
     * @param threshold_         Number of signatures required.
     * @param authorizationLayer_ Address of the AuthorizationLayer module.
     * @param timelockEngine_    Address of the TimelockEngine module.
     * @param guardian_          Address of the guardian / multisig veto.
     */
    constructor(
        uint256 threshold_,
        address authorizationLayer_,
        address timelockEngine_,
        address guardian_
    ) {
        require(threshold_ > 0,               "ProposalManager: threshold must be > 0");
        require(authorizationLayer_ != address(0), "ProposalManager: zero authLayer");
        require(timelockEngine_    != address(0), "ProposalManager: zero timelock");
        require(guardian_          != address(0), "ProposalManager: zero guardian");

        _approvalThreshold = threshold_;
        authorizationLayer = authorizationLayer_;
        timelockEngine     = timelockEngine_;
        guardian           = guardian_;
        admin              = msg.sender;

        // Deployer is an authorised proposer by default
        authorisedProposers[msg.sender] = true;
    }

    // =========================================================
    //  Admin helpers
    // =========================================================

    /// @notice Add or remove an authorised proposer.
    function setAuthorisedProposer(address proposer, bool status) external onlyAdmin {
        require(proposer != address(0), "ProposalManager: zero address");
        authorisedProposers[proposer] = status;
    }

    /// @notice Replace the guardian (governance vote required in production).
    function setGuardian(address newGuardian) external onlyAdmin {
        require(newGuardian != address(0), "ProposalManager: zero address");
        guardian = newGuardian;
    }

    // =========================================================
    //  IProposalManager — Core functions
    // =========================================================

    /// @inheritdoc IProposalManager
    function propose(
        Action calldata action,
        bytes32         descriptionHash
    ) external override returns (uint256 proposalId) {

        // ── Access control ──────────────────────────────────
        if (!authorisedProposers[msg.sender]) revert NotAuthorizedProposer(msg.sender);

        // ── Validate the action ─────────────────────────────
        _validateAction(action);

        // ── Assign ID and persist ────────────────────────────
        unchecked { proposalId = ++_proposalCount; }

        _proposals[proposalId] = Proposal({
            id:              proposalId,
            proposer:        msg.sender,
            action:          action,
            status:          ProposalStatus.PENDING,
            approvalCount:   0,
            createdAt:       block.timestamp,
            queuedAt:        0,
            descriptionHash: descriptionHash
        });

        // ── Flash-loan mitigation snapshot ──────────────────
        // Snapshot is block.number - 1 so the proposer's balance was
        // set BEFORE this transaction. A flash-loan borrowed and repaid
        // in the same block will not be reflected here.
        proposalSnapshotBlock[proposalId] = block.number > 0 ? block.number - 1 : 0;

        emit ProposalCreated(
            proposalId,
            msg.sender,
            action.actionType,
            action.target,
            action.amount,
            descriptionHash
        );
    }

    /// @inheritdoc IProposalManager
    function recordApproval(
        uint256 proposalId,
        address signer
    ) external override onlyAuthorizationLayer proposalExists(proposalId) {

        Proposal storage proposal = _proposals[proposalId];

        // ── Status gate ──────────────────────────────────────
        if (proposal.status != ProposalStatus.PENDING) {
            revert InvalidProposalStatus(proposalId, proposal.status, ProposalStatus.PENDING);
        }

        // ── Expiry check ─────────────────────────────────────
        if (block.timestamp > proposal.createdAt + PROPOSAL_EXPIRY) {
            revert ProposalExpired(proposalId);
        }

        // ── Deduplication ────────────────────────────────────
        if (_approvals[proposalId][signer]) revert AlreadyApproved(proposalId, signer);
        _approvals[proposalId][signer] = true;

        // ── Increment and check threshold ────────────────────
        uint256 newCount;
        unchecked { newCount = ++proposal.approvalCount; }

        emit ProposalApproved(proposalId, signer, newCount);

        if (newCount >= _approvalThreshold) {
            proposal.status = ProposalStatus.APPROVED;
            emit ProposalReadyToQueue(proposalId);
        }
    }

    /// @inheritdoc IProposalManager
    function queueProposal(
        uint256 proposalId
    ) external override proposalExists(proposalId) {

        Proposal storage proposal = _proposals[proposalId];

        // ── Status gate ──────────────────────────────────────
        if (proposal.status != ProposalStatus.APPROVED) {
            revert InvalidProposalStatus(proposalId, proposal.status, ProposalStatus.APPROVED);
        }

        // ── Expiry check (belt-and-suspenders) ───────────────
        if (block.timestamp > proposal.createdAt + PROPOSAL_EXPIRY) {
            // Auto-cancel instead of silently failing
            proposal.status = ProposalStatus.CANCELLED;
            emit ProposalCancelled(proposalId, msg.sender, "expired before queuing");
            return;
        }

        // ── Transition ───────────────────────────────────────
        proposal.status   = ProposalStatus.QUEUED;
        proposal.queuedAt = block.timestamp;

        // The caller is responsible for calling TimelockEngine.schedule()
        // afterwards. In the reference integration, TreasuryCore does both
        // atomically. We emit the event with executionTimestamp = 0 here;
        // TimelockEngine will emit its own event with the real timestamp.
        emit ProposalQueued(proposalId, 0);
    }

    /// @inheritdoc IProposalManager
    function markExecuted(
        uint256 proposalId
    ) external override onlyTimelockEngine proposalExists(proposalId) {

        Proposal storage proposal = _proposals[proposalId];

        if (proposal.status != ProposalStatus.QUEUED) {
            revert InvalidProposalStatus(proposalId, proposal.status, ProposalStatus.QUEUED);
        }

        proposal.status = ProposalStatus.EXECUTED;
        emit ProposalExecuted(proposalId);
    }

    /// @inheritdoc IProposalManager
    function cancelProposal(
        uint256 proposalId,
        string calldata reason
    ) external override proposalExists(proposalId) {

        Proposal storage proposal = _proposals[proposalId];

        // ── Status gate: cannot cancel EXECUTED proposals ────
        if (proposal.status == ProposalStatus.EXECUTED) {
            revert InvalidProposalStatus(proposalId, proposal.status, ProposalStatus.CANCELLED);
        }
        if (proposal.status == ProposalStatus.CANCELLED) {
            revert InvalidProposalStatus(proposalId, proposal.status, ProposalStatus.CANCELLED);
        }

        // ── Access control ───────────────────────────────────
        // Guardian can cancel at any stage.
        // Original proposer can cancel while still PENDING or APPROVED.
        bool isGuardian = (msg.sender == guardian);
        bool isProposerCancellingEarly = (
            msg.sender == proposal.proposer &&
            (proposal.status == ProposalStatus.PENDING ||
             proposal.status == ProposalStatus.APPROVED)
        );

        if (!isGuardian && !isProposerCancellingEarly) {
            revert NotAuthorizedGuardian(msg.sender);
        }

        proposal.status = ProposalStatus.CANCELLED;
        emit ProposalCancelled(proposalId, msg.sender, reason);
    }

    // =========================================================
    //  IProposalManager — View functions
    // =========================================================

    /// @inheritdoc IProposalManager
    function getProposal(
        uint256 proposalId
    ) external view override returns (Proposal memory) {
        if (_proposals[proposalId].createdAt == 0) revert ProposalNotFound(proposalId);
        return _proposals[proposalId];
    }

    /// @inheritdoc IProposalManager
    function getProposalStatus(
        uint256 proposalId
    ) external view override returns (ProposalStatus) {
        if (_proposals[proposalId].createdAt == 0) revert ProposalNotFound(proposalId);
        return _proposals[proposalId].status;
    }

    /// @inheritdoc IProposalManager
    function hasApproved(
        uint256 proposalId,
        address signer
    ) external view override returns (bool) {
        return _approvals[proposalId][signer];
    }

    /// @inheritdoc IProposalManager
    function approvalThreshold() external view override returns (uint256) {
        return _approvalThreshold;
    }

    /// @inheritdoc IProposalManager
    function proposalCount() external view override returns (uint256) {
        return _proposalCount;
    }

    // =========================================================
    //  Internal helpers
    // =========================================================

    /**
     * @dev Validates that an action is structurally sound before storing it.
     *      Prevents obviously malformed proposals from wasting approver effort.
     */
    function _validateAction(Action calldata action) internal pure {
        // Target must always be a non-zero address
        if (action.target == address(0)) revert InvalidAction();

        if (action.actionType == ActionType.TRANSFER) {
            // A transfer must move a non-zero amount
            if (action.amount == 0) revert InvalidAction();
            // Calldata must be empty for a plain transfer
            if (action.data.length != 0) revert InvalidAction();
        }

        if (action.actionType == ActionType.UPGRADE) {
            // Upgrades must not carry a value or calldata payload
            if (action.amount != 0) revert InvalidAction();
            if (action.data.length != 0) revert InvalidAction();
            // token field is unused for upgrades; keep it zero to avoid confusion
            if (action.token != address(0)) revert InvalidAction();
        }

        // CALL: no structural constraints beyond a non-zero target (validated above)
        // The AuthorizationLayer is responsible for whitelisting call targets.
    }
}