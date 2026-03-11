// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Script} from "forge-std/Script.sol";
import {Treasury} from "../src/core/Treasury.sol";

contract TreasuryScript is Script {
    Treasury public treasury;

    function setUp() public {}

    function run() public {
        vm.startBroadcast();

        treasury = new Treasury();

        vm.stopBroadcast();
    }
}
