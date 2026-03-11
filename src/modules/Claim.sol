//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// import "@Openzeppelin/contracts/security/ReentrancyGuard.sol";
import "./Timelock.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
contract Claim {
        mapping(bytes32 => mapping(address => bool)) public hasClaimed;
        Timelock public timelock;
       function ClaimTokens(bytes32 _hash) external nonReentrant {
        if(msg.sender == address(0)) revert("Address zero found");
        if(msg.sender != Proposal[_hash].proposer) revert("Only proposer can claim");
         if(Proposal[_hash].status != P_Lib.Status.Executed) revert("Proposal not executed");
        if(hasClaimed[_hash][msg.sender]) revert("You already claimed");
        hasClaimed[_hash][msg.sender] = true;
         P_Lib.Action memory action = Proposal[_hash].action;
         if(action.actionType == P_Lib.ActionType.Transfer) {
             IERC20(action.token).transfer(msg.sender, action.amount);
         }
         else if(action.actionType == P_Lib.ActionType.Call) {
             (bool success, ) = action.target.call{value: action.amount}("");
             require(success, "Call failed");
         }
          else if(action.actionType == P_Lib.ActionType.Upgrade) {
             
         }
       }
}
        
       
