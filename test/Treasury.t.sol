// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/core/Treasury.sol";
import "../src/Libraries/Library.sol";

contract TreasuryTest is Test {
    Treasury public treasury;
    
    address public owner;
    address public admin1;
    address public admin2;

    function setUp() public {
        owner = makeAddr("owner");
        admin1 = makeAddr("admin1");
        admin2 = makeAddr("admin2");

        address[] memory admins = new address[](2);
        admins[0] = admin1;
        admins[1] = admin2;

        vm.prank(owner);
        treasury = new Treasury(admins, 2);
    }

    function testDeployment() public {
        assertEq(treasury.owner(), owner);
    }
    function testAdminsExist() public{
         assertTrue(treasury.Admin(owner) == true);
         assertTrue(treasury.Admin(admin1) == true);
        assertTrue(treasury.Admin(admin2) == true);
    }

     function testAddAdmin() public {
        address newAdmin = makeAddr("newAdmin");
        vm.prank(owner);
        treasury.addAdmin(newAdmin);
        assertTrue(treasury.Admin(newAdmin) == true);
    }
    function testonlyAdminModifier() public {
        address newAdmin = makeAddr("newAdmin");
        vm.prank(admin1);
        vm.expectRevert("Only owner can call this function");
        treasury.addAdmin(newAdmin);
    }
    function testCountAdmins() public {
        assertEq(treasury.getAdmins().length, 3);
    }


}