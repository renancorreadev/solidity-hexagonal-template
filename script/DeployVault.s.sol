// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Script, console} from "forge-std/Script.sol";

import {Vault} from "../src/Vault.sol";
import {IComplianceRegistry} from "../src/interfaces/outbound/IComplianceRegistry.sol";

/// @title Deploys the vault implementation and its proxy
/// @notice Reads every address from the environment, never from code: ACCESS_MANAGER, ASSET, COMPLIANCE and
/// DEPOSIT_LIMIT. Binding the restricted functions to their roles (types/Roles.sol) is an AccessManager admin action,
/// done by governance after this script.
/// @dev Simulate first; broadcast only to a laboratory network unless the release process authorizes it:
///   forge script script/DeployVault.s.sol --rpc-url <lab-rpc>
contract DeployVault is Script {
    function run() external returns (Vault vault) {
        address accessManager = vm.envAddress("ACCESS_MANAGER");
        IERC20 asset = IERC20(vm.envAddress("ASSET"));
        IComplianceRegistry compliance = IComplianceRegistry(vm.envAddress("COMPLIANCE"));
        uint256 limit = vm.envUint("DEPOSIT_LIMIT");

        vm.startBroadcast();
        Vault implementation = new Vault(asset, compliance);
        vault = Vault(
            address(new ERC1967Proxy(address(implementation), abi.encodeCall(Vault.initialize, (accessManager, limit))))
        );
        vm.stopBroadcast();

        console.log("implementation", address(implementation));
        console.log("vault (proxy)", address(vault));
    }
}
