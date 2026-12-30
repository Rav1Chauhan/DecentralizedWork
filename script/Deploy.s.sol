// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {Dework} from "../src/Dework.sol";

contract DeployDework is Script {
    function run() external returns (Dework dework) {
        address owner = vm.envAddress("OWNER");

        vm.startBroadcast();
        dework = new Dework(owner);
        vm.stopBroadcast();

        console.log("Dework deployed at:", address(dework));
    }
}
