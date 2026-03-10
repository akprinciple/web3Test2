// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

library P_Lib {
    enum Status { Pending, Approved, Queued, Executed, Rejected }
    enum ActionType { Transfer, Call, Upgrade }

     struct Action {
        ActionType actionType;
        address token;
        address target;
        uint256 amount;
    }

     struct T_Proposal {
        uint256 id;
        address proposer;
        Action action;
        Status status;
        uint256 approvalCount;
        uint256 timeCreated;
        uint256 timeQueued;
        bytes32 descriptionHash;

    }
    

    
}

