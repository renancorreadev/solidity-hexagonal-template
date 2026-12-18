// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {Test} from "forge-std/Test.sol";

import {ZeroAmount} from "../../../src/errors/Common.sol";
import {
    Vault__DepositAboveLimit,
    Vault__InsufficientBalance,
    Vault__InvalidState,
    Vault__InvalidTransition,
    Vault__NotEmpty
} from "../../../src/errors/Vault.sol";
import {VaultState} from "../../../src/types/Vault.sol";
import {VaultLogicHarness} from "../../harness/VaultLogicHarness.sol";

/// @title Core rules of the vault, tested alone (no proxy, no token, no roles)
contract VaultLogic_Unit_Test is Test {
    VaultLogicHarness internal logic;

    function setUp() public {
        logic = new VaultLogicHarness();
    }

    /* ---------------------------------------------------------------- deposit */

    function test_Deposit_AddsToBalance() external view {
        assertEq(logic.deposit(VaultState.Open, 100, 50, 1000), 150);
    }

    function test_Deposit_UpToTheLimitExactly() external view {
        assertEq(logic.deposit(VaultState.Open, 900, 100, 1000), 1000);
    }

    function test_RevertWhen_DepositZero() external {
        vm.expectRevert(ZeroAmount.selector);
        logic.deposit(VaultState.Open, 0, 0, 1000);
    }

    function test_RevertWhen_DepositAboveLimit() external {
        vm.expectRevert(abi.encodeWithSelector(Vault__DepositAboveLimit.selector, 101, 100));
        logic.deposit(VaultState.Open, 900, 101, 1000);
    }

    function test_RevertWhen_DepositWithBalanceAboveALoweredLimit() external {
        vm.expectRevert(abi.encodeWithSelector(Vault__DepositAboveLimit.selector, 1, 0));
        logic.deposit(VaultState.Open, 1500, 1, 1000);
    }

    function test_RevertWhen_DepositNotOpen() external {
        vm.expectRevert(abi.encodeWithSelector(Vault__InvalidState.selector, VaultState.WithdrawOnly));
        logic.deposit(VaultState.WithdrawOnly, 0, 1, 1000);
    }

    function testFuzz_Deposit_NeverAboveTheLimit(uint256 balance, uint256 amount, uint256 limit) external view {
        balance = bound(balance, 0, 1e36);
        limit = bound(limit, 0, 1e36);
        amount = bound(amount, 1, 1e36);
        try logic.deposit(VaultState.Open, balance, amount, limit) returns (uint256 newBalance) {
            assertLe(newBalance, limit, "never above the limit");
            assertEq(newBalance, balance + amount, "credits exactly the amount");
        } catch {
            assertGt(balance + amount, limit, "rejected only above the limit");
        }
    }

    /* ---------------------------------------------------------------- withdraw */

    function test_Withdraw_SubtractsFromBalance() external view {
        assertEq(logic.withdraw(VaultState.Open, 100, 40), 60);
        assertEq(logic.withdraw(VaultState.WithdrawOnly, 100, 100), 0);
    }

    function test_RevertWhen_WithdrawZero() external {
        vm.expectRevert(ZeroAmount.selector);
        logic.withdraw(VaultState.Open, 100, 0);
    }

    function test_RevertWhen_WithdrawAboveBalance() external {
        vm.expectRevert(abi.encodeWithSelector(Vault__InsufficientBalance.selector, 100, 101));
        logic.withdraw(VaultState.Open, 100, 101);
    }

    function test_RevertWhen_WithdrawClosed() external {
        vm.expectRevert(abi.encodeWithSelector(Vault__InvalidState.selector, VaultState.Closed));
        logic.withdraw(VaultState.Closed, 100, 1);
    }

    function testFuzz_Withdraw_NeverAboveTheBalance(uint256 balance, uint256 amount) external view {
        amount = bound(amount, 1, type(uint256).max);
        try logic.withdraw(VaultState.Open, balance, amount) returns (uint256 newBalance) {
            assertEq(newBalance, balance - amount);
        } catch {
            assertGt(amount, balance, "rejected only above the balance");
        }
    }

    /* ---------------------------------------------------------------- lifecycle */

    function test_Transition_OpenToWithdrawOnly() external view {
        logic.transition(VaultState.Open, VaultState.WithdrawOnly, 500);
    }

    function test_Transition_WithdrawOnlyToClosedWhenEmpty() external view {
        logic.transition(VaultState.WithdrawOnly, VaultState.Closed, 0);
    }

    function test_RevertWhen_CloseWithDeposits() external {
        vm.expectRevert(abi.encodeWithSelector(Vault__NotEmpty.selector, 1));
        logic.transition(VaultState.WithdrawOnly, VaultState.Closed, 1);
    }

    function test_RevertWhen_TransitionSkipsOrGoesBack() external {
        vm.expectRevert(abi.encodeWithSelector(Vault__InvalidTransition.selector, VaultState.Open, VaultState.Closed));
        logic.transition(VaultState.Open, VaultState.Closed, 0);
        vm.expectRevert(
            abi.encodeWithSelector(Vault__InvalidTransition.selector, VaultState.WithdrawOnly, VaultState.Open)
        );
        logic.transition(VaultState.WithdrawOnly, VaultState.Open, 0);
        vm.expectRevert(abi.encodeWithSelector(Vault__InvalidTransition.selector, VaultState.Closed, VaultState.Closed));
        logic.transition(VaultState.Closed, VaultState.Closed, 0);
    }
}
