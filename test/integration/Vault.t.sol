// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {IAccessManaged} from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {Initializable} from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

import {Vault} from "../../src/Vault.sol";
import {InvalidAccount} from "../../src/errors/Common.sol";
import {
    Vault__BalanceMismatch,
    Vault__DepositAboveLimit,
    Vault__InvalidState,
    Vault__NotAllowed,
    Vault__NotEmpty
} from "../../src/errors/Vault.sol";
import {DepositLimitUpdated, Deposited, StateChanged, Withdrawn} from "../../src/events/Vault.sol";
import {IComplianceRegistry} from "../../src/interfaces/outbound/IComplianceRegistry.sol";
import {VaultState} from "../../src/types/Vault.sol";
import {MockComplianceRegistry, MockFeeOnTransferToken} from "../mocks/Mocks.sol";
import {VaultBase} from "../utils/VaultBase.t.sol";

/// @title Vault adapter: storage, roles, pause, asset and compliance wired around the core
contract Vault_Integration_Test is VaultBase {
    /* ---------------------------------------------------------------- deployment */

    function test_Initialize_StartsOpenUnpausedWithTheLimit() external view {
        assertEq(uint8(vault.state()), uint8(VaultState.Open));
        assertFalse(vault.paused());
        assertEq(vault.depositLimit(), LIMIT);
        assertEq(address(vault.ASSET()), address(asset));
        assertEq(address(vault.COMPLIANCE()), address(compliance));
        assertEq(vault.authority(), address(accessManager));
    }

    function test_RevertWhen_InitializedTwice() external {
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        vault.initialize(address(accessManager), LIMIT);
    }

    function test_RevertWhen_ConstructorZeroAddress() external {
        vm.expectRevert(abi.encodeWithSelector(InvalidAccount.selector, address(0)));
        new Vault(asset, IComplianceRegistry(address(0)));
    }

    function test_RevertWhen_InitializeZeroManager() external {
        Vault implementation = new Vault(asset, IComplianceRegistry(address(compliance)));
        vm.expectRevert(abi.encodeWithSelector(InvalidAccount.selector, address(0)));
        new ERC1967Proxy(address(implementation), abi.encodeCall(Vault.initialize, (address(0), LIMIT)));
    }

    /* ---------------------------------------------------------------- deposit */

    function test_Deposit_MovesTheAssetAndCredits() external {
        vm.expectEmit(address(vault));
        emit Deposited(alice, 300e18, 300e18);
        _deposit(alice, 300e18);

        assertEq(vault.balanceOf(alice), 300e18);
        assertEq(vault.totalDeposits(), 300e18);
        assertEq(asset.balanceOf(address(vault)), 300e18);
        assertEq(asset.balanceOf(alice), FUNDS - 300e18);
    }

    function test_RevertWhen_DepositByAccountNotAllowed() external {
        vm.expectRevert(abi.encodeWithSelector(Vault__NotAllowed.selector, stranger));
        _deposit(stranger, 1e18);
    }

    function test_RevertWhen_DepositAboveTheLimit() external {
        _deposit(alice, LIMIT);
        vm.expectRevert(abi.encodeWithSelector(Vault__DepositAboveLimit.selector, 1, 0));
        _deposit(alice, 1);
    }

    function test_RevertWhen_DepositWhilePaused() external {
        vm.prank(pauser);
        vault.pause();
        vm.expectRevert(Pausable.EnforcedPause.selector);
        _deposit(alice, 1e18);
    }

    function test_RevertWhen_DepositFeeOnTransferAsset() external {
        MockFeeOnTransferToken feeToken = new MockFeeOnTransferToken();
        Vault implementation = new Vault(feeToken, IComplianceRegistry(address(compliance)));
        Vault feeVault = Vault(
            address(
                new ERC1967Proxy(
                    address(implementation), abi.encodeCall(Vault.initialize, (address(accessManager), LIMIT))
                )
            )
        );
        feeToken.mint(alice, 100e18);
        vm.startPrank(alice);
        feeToken.approve(address(feeVault), 100e18);
        vm.expectRevert(abi.encodeWithSelector(Vault__BalanceMismatch.selector, 99e18, 100e18));
        feeVault.deposit(100e18);
        vm.stopPrank();
    }

    /* ---------------------------------------------------------------- withdraw */

    function test_Withdraw_ReturnsTheAsset() external {
        _deposit(alice, 300e18);
        vm.expectEmit(address(vault));
        emit Withdrawn(alice, 100e18, 200e18);
        _withdraw(alice, 100e18);

        assertEq(vault.balanceOf(alice), 200e18);
        assertEq(vault.totalDeposits(), 200e18);
        assertEq(asset.balanceOf(alice), FUNDS - 200e18);
    }

    function test_Withdraw_WorksWhilePaused() external {
        _deposit(alice, 300e18);
        vm.prank(pauser);
        vault.pause();
        _withdraw(alice, 300e18);
        assertEq(vault.balanceOf(alice), 0);
    }

    function test_Withdraw_WorksAfterComplianceRevokesTheAccount() external {
        _deposit(alice, 300e18);
        compliance.setAllowed(alice, false);
        _withdraw(alice, 300e18);
        assertEq(asset.balanceOf(alice), FUNDS);
    }

    /* ---------------------------------------------------------------- operations and roles */

    function test_SetDepositLimit_ByManager() external {
        vm.expectEmit(address(vault));
        emit DepositLimitUpdated(LIMIT, 5e18);
        vm.prank(manager);
        vault.setDepositLimit(5e18);
        assertEq(vault.depositLimit(), 5e18);
    }

    function test_RevertWhen_RestrictedFunctionsByOthers() external {
        bytes memory denied = abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, stranger);
        vm.startPrank(stranger);
        vm.expectRevert(denied);
        vault.setDepositLimit(1);
        vm.expectRevert(denied);
        vault.startWindDown();
        vm.expectRevert(denied);
        vault.close();
        vm.expectRevert(denied);
        vault.pause();
        vm.expectRevert(denied);
        vault.upgradeToAndCall(address(1), "");
        vm.stopPrank();
    }

    function test_RevertWhen_PauserManagesOrManagerPauses() external {
        vm.prank(pauser);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, pauser));
        vault.setDepositLimit(1);
        vm.prank(manager);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, manager));
        vault.pause();
    }

    /* ---------------------------------------------------------------- lifecycle */

    function test_WindDown_StopsDepositsKeepsWithdrawals() external {
        _deposit(alice, 300e18);
        vm.expectEmit(address(vault));
        emit StateChanged(VaultState.Open, VaultState.WithdrawOnly);
        vm.prank(manager);
        vault.startWindDown();

        vm.expectRevert(abi.encodeWithSelector(Vault__InvalidState.selector, VaultState.WithdrawOnly));
        _deposit(bob, 1e18);
        _withdraw(alice, 300e18);
    }

    function test_Close_OnlyWhenEmpty() external {
        _deposit(alice, 300e18);
        vm.startPrank(manager);
        vault.startWindDown();
        vm.expectRevert(abi.encodeWithSelector(Vault__NotEmpty.selector, 300e18));
        vault.close();
        vm.stopPrank();

        _withdraw(alice, 300e18);
        vm.prank(manager);
        vault.close();
        assertEq(uint8(vault.state()), uint8(VaultState.Closed));
    }

    /* ---------------------------------------------------------------- upgrade */

    function test_Upgrade_ByAdminKeepsState() external {
        _deposit(alice, 300e18);
        Vault next = new Vault(asset, IComplianceRegistry(address(compliance)));
        vm.prank(governor);
        vault.upgradeToAndCall(address(next), "");
        assertEq(vault.balanceOf(alice), 300e18);
        assertEq(vault.totalDeposits(), 300e18);
    }

    function test_Compliance_IsAnOutboundPort() external {
        MockComplianceRegistry other = new MockComplianceRegistry();
        Vault implementation = new Vault(asset, IComplianceRegistry(address(other)));
        assertEq(address(implementation.COMPLIANCE()), address(other));
    }
}
