// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/EIP712.sol";

import "./Transaction.sol";
contract Vote is Transaction{
    Transaction public transaction;
    mapping(address => uint256) public nonces;
    constructor(address _transaction, uint256 _threshold) Transaction(_threshold) {
        transaction = Transaction(address(this));
    }
    mapping(bytes32 => mapping(address => bool)) public hasVoted;
    
    
    function castVote(bytes32 _hash, bytes memory signature) external {
        P_Lib.T_Proposal storage proposal = Proposals[_hash];
        require(proposal.id != 0, "Proposal does not exist");
        require(proposal.status == P_Lib.Status.Pending, "Proposal not pending");
        if (hasVoted[_hash][msg.sender]) revert("You already voted");
        hasVoted[_hash][msg.sender] = true;
        bytes32 messageHash = keccak256(
            abi.encodePacked(proposal.proposer, proposal.descriptionHash, address(this), nonces[proposal.proposer])
        );
        if(!this.verifySignature(msg.sender, messageHash, signature)) revert("Invalid signature");
        proposal.approvalCount++;

        if(proposal.approvalCount >= threshold) { 
            proposal.status = P_Lib.Status.Approved;
            this.queueProposal(_hash);
        }
    }
    function verifySignature(
        address signer,
        bytes32 messageHash,
        bytes memory signature
    ) external pure returns (bool) {
        return ECDSA.recover(messageHash, signature) == signer;
    }

    
}
