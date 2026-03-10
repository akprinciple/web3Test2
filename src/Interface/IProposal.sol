// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "../Libraries/Library.sol";
interface IProposals {
    function proposeTransaction(P_Lib.Action calldata _action, bytes32 _hash) external;
    function queueProposal(bytes32 _hash) external;
    function executeProposal(bytes32 _hash) external;
    function cancelProposal(bytes32 _hash, string calldata reason) external;
    function getProposal(bytes32 _hash) external view returns (P_Lib.T_Proposal memory);
    function countAllProposals() external view returns (uint256);
}