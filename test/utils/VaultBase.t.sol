// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {AccessManager} from "@openzeppelin/contracts/access/manager/AccessManager.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {Test} from "forge-std/Test.sol";

import {Vault} from "../../src/Vault.sol";
import {IComplianceRegistry} from "../../src/interfaces/outbound/IComplianceRegistry.sol";
import {PAUSER_ROLE, VAULT_MANAGER_ROLE} from "../../src/types/Roles.sol";
import {MockComplianceRegistry, MockERC20} from "../mocks/Mocks.sol";

/// @title Vault test base
/// @notice Deploys the system the way the deployment will: AccessManager administered by the governor, the vault
/// behind an ERC1967Proxy, each restricted function bound to its role, and two allowed accounts with funds and
/// approval. Uses only cheatcodes Echidna implements (prank, label, deal-free minting), so the Echidna and invariant
/// suites share it.
abstract contract VaultBase is Test {
    uint256 internal constant LIMIT = 1000e18;
    uint256 internal constant FUNDS = 10_000e18;

    AccessManager internal accessManager;
    MockERC20 internal asset;
    MockComplianceRegistry internal compliance;
    Vault internal vault;

    address internal governor = makeAddr("governor");
    address internal manager = makeAddr("manager");
    address internal pauser = makeAddr("pauser");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal stranger = makeAddr("stranger");

    function setUp() public virtual {
        accessManager = new AccessManager(governor);
        asset = new MockERC20();
        compliance = new MockComplianceRegistry();
        Vault implementation = new Vault(asset, IComplianceRegistry(address(compliance)));
        vault = Vault(
            address(
                new ERC1967Proxy(
                    address(implementation), abi.encodeCall(Vault.initialize, (address(accessManager), LIMIT))
                )
            )
        );

        vm.startPrank(governor);
        _bind(Vault.setDepositLimit.selector, VAULT_MANAGER_ROLE);
        _bind(Vault.startWindDown.selector, VAULT_MANAGER_ROLE);
        _bind(Vault.close.selector, VAULT_MANAGER_ROLE);
        _bind(Vault.pause.selector, PAUSER_ROLE);
        _bind(Vault.unpause.selector, PAUSER_ROLE);
        accessManager.grantRole(VAULT_MANAGER_ROLE, manager, 0);
        accessManager.grantRole(PAUSER_ROLE, pauser, 0);
        vm.stopPrank();

        _onboard(alice);
        _onboard(bob);
    }

    /// @dev Allowed by compliance, funded and with the vault approved.
    function _onboard(address account) internal {
        compliance.setAllowed(account, true);
        asset.mint(account, FUNDS);
        vm.prank(account);
        asset.approve(address(vault), type(uint256).max);
    }

    function _bind(bytes4 selector, uint64 role) private {
        bytes4[] memory selectors = new bytes4[](1);
        selectors[0] = selector;
        accessManager.setTargetFunctionRole(address(vault), selectors, role);
    }

    function _deposit(address account, uint256 amount) internal {
        vm.prank(account);
        vault.deposit(amount);
    }

    function _withdraw(address account, uint256 amount) internal {
        vm.prank(account);
        vault.withdraw(amount);
    }
}
