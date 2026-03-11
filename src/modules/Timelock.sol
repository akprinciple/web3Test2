// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./Vote.sol";
contract Timelock is Vote {
    Vote public vote;
    constructor(address _vote, uint256 _threshold) Vote(_vote, _threshold) {
        vote = Vote(address(this));
    }
    uint256 public delay;
    mapping(bytes32 => uint256) public queuedTransactions;
    uint256 public constant DELAY = 7 days;
   
   function execute(bytes32 _hash) external {
    this.executeProposal(_hash);
   }
   function cancel(bytes32 _hash, string calldata reason) external {
    this.cancelProposal(_hash, reason);
   }
    
}