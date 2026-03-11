// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../Libraries/Library.sol";
import {IProposals} from "../Interface/IProposal.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract Transaction is IProposals, ReentrancyGuard {
    address[] public Admins;
    mapping(address => bool) public Admin;
    address public owner;
    uint256 private proposalCount;
    mapping(bytes32 => P_Lib.T_Proposal) public Proposals;
    uint256 public threshold;
    uint256 public constant EXPIRY_TIME = 7 days;
    constructor(uint256 _threshold) {
        owner = msg.sender;
        Admin[msg.sender] = true;
        Admins.push(msg.sender);
        threshold = _threshold;
    }

    modifier onlyAdmin() {
        require(Admin[msg.sender], "Only admin can call this function");
        _;
    }

    function proposeTransaction(P_Lib.Action calldata _action, bytes32 _descriptionHash) external onlyAdmin nonReentrant {
         if(_descriptionHash == bytes32(0)){
            revert("Description hash cannot be empty");
         }
        uint256 _id = proposalCount + 1;
        require(_id > 0, "ID must be greater than zero");
        
        Proposals[_descriptionHash] = P_Lib.T_Proposal({
            id: _id,
            proposer: msg.sender,
            action: _action,
            status: P_Lib.Status.Pending,
            approvalCount: 0,
            timeCreated: block.timestamp,
            timeQueued: 0,
            descriptionHash: _descriptionHash
        });
        proposalCount++;
    }

    function queueProposal(bytes32 _hash) external {
        P_Lib.T_Proposal storage proposal = Proposals[_hash];
        require(proposal.status == P_Lib.Status.Approved, "Proposal not approved");
        proposal.status = P_Lib.Status.Queued;
        proposal.timeQueued = block.timestamp;
    }
    function executeProposal(bytes32 _hash) external {
        P_Lib.T_Proposal storage proposal = Proposals[_hash];
        require(proposal.status == P_Lib.Status.Queued, "Proposal not queued");
        require(block.timestamp <= proposal.timeQueued + EXPIRY_TIME, "Time for this has elapsed");
        proposal.status = P_Lib.Status.Executed;
    }
     function cancelProposal(bytes32 _hash, string calldata reason) external {
        P_Lib.T_Proposal storage proposal = Proposals[_hash];
       
        require(proposal.status != P_Lib.Status.Executed, "Cannot cancel executed proposal");
        require(Admin[msg.sender], "Only proposer or admin can cancel");
        require(block.timestamp > proposal.timeQueued + EXPIRY_TIME, "Time for this has elapsed");

        proposal.status = P_Lib.Status.Rejected;
     }
     function getProposal(bytes32 _hash) external view returns (P_Lib.T_Proposal memory){
        P_Lib.T_Proposal storage proposal = Proposals[_hash];
        return proposal;
     }
     function countAllProposals() external view returns (uint256){
        return proposalCount;
     }
     function getAdmins() external view returns (address[] memory) {
        return Admins;
     }

    
}
