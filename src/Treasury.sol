// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;



contract Transaction {
    address[] public Admins;
    uint256 public threshold;
    mapping(address => bool) public Admin;

    address public owner;
    uint256 public treasuryBalance = 5_000_000;    

    constructor(address[] memory _admins, address _owner, uint256 quorum) payable {
        require(_owner != address(0), "Address zero found");
        require(quorum > 0, "Quorum not provided");
        require(_admins.length > 0, "No admins provided");
        owner = _owner;
        for (uint256 i = 0; i < _admins.length; i++) {
            require(_admins[i] != address(0), "Address zero found");
            require(_admins[i] != owner, "Owner is already added as Admin");
            Admin[_admins[i]] = true;
            Admins.push(_admins[i]);
        }
        threshold = quorum;
        Admin[_owner] = true;
        Admins.push(_owner);
    }
    // Transaction proposal
    
   
    modifier onlyOwner() {
        require(msg.sender == owner, "Only owner can call this function");
        _;
    }
    modifier onlyAdmin() {
        require(Admin[msg.sender] == true, "Only admin can call this function");
        _;
    }
    function addAdmin(address newAdmin) public onlyOwner {
        require(newAdmin != address(0), "Address zero found");
        require(!Admin[newAdmin], "Admin already exists");
        Admin[newAdmin] = true;
        Admins.push(newAdmin);
    }


}