// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IProposalManager
 * @notice Interface for the ARES Treasury Proposal Manager
 * @dev Defines the full proposal lifecycle:
 *      PENDING → APPROVED → QUEUED → EXECUTED
 *                         ↘ CANCELLED
 *
 *      - PENDING:   Proposal submitted, awaiting cryptographic approvals
 *      - APPROVED:  Threshold of signers reached, ready to be queued
 *      - QUEUED:    Handed off to TimelockEngine, countdown started
 *      - EXECUTED:  Successfully executed after timelock delay
 *      - CANCELLED: Vetoed by guardian or expired
 */
interface IProposalManager {

    // =========================================================
    //  Enums & Structs
    // =========================================================

    /// @notice All possible states a proposal can occupy
    enum ProposalStatus {
        PENDING,    // 0 – submitted, collecting approvals
        APPROVED,   // 1 – approval threshold met, not yet queued
        QUEUED,     // 2 – in timelock, execution countdown running
        EXECUTED,   // 3 – successfully executed
        CANCELLED   // 4 – vetoed or expired
    }

    /// @notice The three treasury action types supported
    enum ActionType {
        TRANSFER,   // ERC-20 / native token transfer
        CALL,       // Arbitrary external call
        UPGRADE     // Contract upgrade (UUPS / proxy)
    }

    /**
     * @notice Encodes a single treasury action.
     * @param actionType  One of TRANSFER, CALL, or UPGRADE.
     * @param token       Token address (TRANSFER) or address(0) for native ETH.
     * @param target      Recipient (TRANSFER), contract to call (CALL),
     *                    or new implementation (UPGRADE).
     * @param amount      Wei / token amount. Zero for CALL and UPGRADE.
     * @param data        Calldata for CALL; empty for TRANSFER and UPGRADE.
     */
    struct Action {
        ActionType actionType;
        address    token;
        address    target;
        uint256    amount;
        bytes      data;
    }

    /**
     * @notice Full proposal record stored on-chain.
     * @param id            Unique proposal identifier (incrementing uint256).
     * @param proposer      Address that submitted the proposal.
     * @param action        The treasury action to execute.
     * @param status        Current lifecycle state.
     * @param approvalCount Number of valid cryptographic approvals collected.
     * @param createdAt     Block timestamp of submission.
     * @param queuedAt      Block timestamp when the proposal entered the timelock
     *                      (0 until queued).
     * @param descriptionHash keccak256 of the off-chain description / IPFS CID.
     *                        Binds context to the on-chain record without storing
     *                        full text (saves gas, enables off-chain verification).
     */
    struct Proposal {
        uint256        id;
        address        proposer;
        Action         action;
        ProposalStatus status;
        uint256        approvalCount;
        uint256        createdAt;
        uint256        queuedAt;
        bytes32        descriptionHash;
    }

    // =========================================================
    //  Events
    // =========================================================

    /// @notice Emitted when a new proposal is submitted.
    event ProposalCreated(
        uint256 indexed proposalId,
        address indexed proposer,
        ActionType      actionType,
        address         target,
        uint256         amount,
        bytes32         descriptionHash
    );

    /// @notice Emitted each time a signer approves a proposal.
    event ProposalApproved(
        uint256 indexed proposalId,
        address indexed signer,
        uint256         newApprovalCount
    );

    /// @notice Emitted when the approval threshold is reached.
    event ProposalReadyToQueue(uint256 indexed proposalId);

    /// @notice Emitted when a proposal is handed to the TimelockEngine.
    event ProposalQueued(
        uint256 indexed proposalId,
        uint256         executionTimestamp
    );

    /// @notice Emitted upon successful execution.
    event ProposalExecuted(uint256 indexed proposalId);

    /// @notice Emitted when a proposal is cancelled.
    event ProposalCancelled(
        uint256 indexed proposalId,
        address indexed cancelledBy,
        string          reason
    );

    // =========================================================
    //  Errors  (custom errors save gas vs. revert strings)
    // =========================================================

    error ProposalNotFound(uint256 proposalId);
    error InvalidProposalStatus(uint256 proposalId, ProposalStatus current, ProposalStatus required);
    error AlreadyApproved(uint256 proposalId, address signer);
    error NotAuthorizedProposer(address caller);
    error NotAuthorizedSigner(address caller);
    error NotAuthorizedGuardian(address caller);
    error InvalidAction();
    error ThresholdNotMet(uint256 proposalId, uint256 current, uint256 required);
    error ProposalExpired(uint256 proposalId);

    // =========================================================
    //  Core Functions
    // =========================================================

    /**
     * @notice Submit a new treasury proposal.
     * @dev    Proposals start in PENDING status.
     *         Emits {ProposalCreated}.
     * @param action          The treasury action struct.
     * @param descriptionHash keccak256 of the proposal description / IPFS CID.
     * @return proposalId     The ID assigned to the new proposal.
     */
    function propose(
        Action calldata action,
        bytes32         descriptionHash
    ) external returns (uint256 proposalId);

    /**
     * @notice Record a cryptographic approval for a proposal.
     * @dev    Called by the AuthorizationLayer once it verifies a valid
     *         EIP-712 signature from an authorised signer.
     *         If this approval meets the threshold, status advances to APPROVED.
     *         Emits {ProposalApproved} and possibly {ProposalReadyToQueue}.
     * @param proposalId  Target proposal.
     * @param signer      Address whose signature was verified off-chain.
     */
    function recordApproval(uint256 proposalId, address signer) external;

    /**
     * @notice Move an APPROVED proposal into the TimelockEngine queue.
     * @dev    Transfers execution responsibility to the timelock.
     *         Emits {ProposalQueued}.
     * @param proposalId  Target proposal (must be in APPROVED status).
     */
    function queueProposal(uint256 proposalId) external;

    /**
     * @notice Mark a QUEUED proposal as EXECUTED.
     * @dev    Must only be called by the TimelockEngine after executing the
     *         action. Emits {ProposalExecuted}.
     * @param proposalId  Target proposal.
     */
    function markExecuted(uint256 proposalId) external;

    /**
     * @notice Cancel a proposal that has not yet been executed.
     * @dev    Callable by the original proposer (if PENDING/APPROVED) or a
     *         guardian at any pre-execution stage.
     *         Emits {ProposalCancelled}.
     * @param proposalId  Target proposal.
     * @param reason      Short human-readable reason string.
     */
    function cancelProposal(uint256 proposalId, string calldata reason) external;

    // =========================================================
    //  View Functions
    // =========================================================

    /// @notice Returns the full proposal struct for a given ID.
    function getProposal(uint256 proposalId) external view returns (Proposal memory);

    /// @notice Returns the current status of a proposal.
    function getProposalStatus(uint256 proposalId) external view returns (ProposalStatus);

    /// @notice Returns true if `signer` has already approved `proposalId`.
    function hasApproved(uint256 proposalId, address signer) external view returns (bool);

    /// @notice Returns the number of approvals required to advance to APPROVED.
    function approvalThreshold() external view returns (uint256);

    /// @notice Returns the total number of proposals ever created.
    function proposalCount() external view returns (uint256);
}