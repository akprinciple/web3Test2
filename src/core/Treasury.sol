// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;


import "../modules/Claim.sol";

contract Treasury is Claim {
    uint256 public treasuryBalance = 5_000_000;    

    constructor(address[] memory _admins, uint256 _threshold) Claim(address(this), _threshold) {
        for (uint256 i = 0; i < _admins.length; i++) {
            require(_admins[i] != address(0), "Address zero found");
            require(_admins[i] != owner, "Owner is already added as Admin");
            Admin[_admins[i]] = true;
            Admins.push(_admins[i]);
            if (_admins[i] != address(0) && !Admin[_admins[i]]) {
                Admin[_admins[i]] = true;
                Admins.push(_admins[i]);
            }
        }
    }
    
    modifier onlyOwner() {
        require(msg.sender == owner, "Only owner can call this function");
        _;
    }

    function addAdmin(address newAdmin) public onlyOwner {
        require(newAdmin != address(0), "Address zero found");
        require(!Admin[newAdmin], "Admin already exists");
        Admin[newAdmin] = true;
        Admins.push(newAdmin);
    }
    
    receive() external payable {}
}