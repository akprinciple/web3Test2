//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// import "@Openzeppelin/contracts/security/ReentrancyGuard.sol";
import "./Timelock.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "../Libraries/Library.sol";
contract Claim is Timelock{
        mapping(bytes32 => mapping(address => bool)) public hasClaimed;
        Timelock public timelock;
        uint256 public constant AMOUNT_LIMIT = 100_000;

       constructor(address _vote, uint256 _threshold) Timelock(_vote, _threshold) {
           timelock = Timelock(address(this));
       }

       function ClaimTokens(bytes32 _hash) external nonReentrant {
        if(msg.sender == address(0)) revert("Address zero found");
        if(msg.sender != Proposals[_hash].proposer) revert("Only proposer can claim");
         if(Proposals[_hash].status != P_Lib.Status.Executed) revert("Proposal not executed");
        if(hasClaimed[_hash][msg.sender]) revert("You already claimed");
        hasClaimed[_hash][msg.sender] = true;
         P_Lib.Action memory action = Proposals[_hash].action;
         if(action.amount > AMOUNT_LIMIT) revert("Amount exceeds limit");
         if(action.actionType == P_Lib.ActionType.Transfer) {
             IERC20(action.token).transferFrom(msg.sender, owner, action.amount);
         }
         else if(action.actionType == P_Lib.ActionType.Call) {
             (bool success, ) = action.target.call{value: action.amount}("");
             require(success, "Call failed");
         }
          else if(action.actionType == P_Lib.ActionType.Upgrade) {
             
         }
       }
}
        
       
