// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {ZeroAmount} from "../errors/Common.sol";
import {
    Vault__DepositAboveLimit,
    Vault__InsufficientBalance,
    Vault__InvalidState,
    Vault__InvalidTransition,
    Vault__NotEmpty
} from "../errors/Vault.sol";
import {VaultState} from "../types/Vault.sol";

/// @title Vault domain rules (core)
/// @notice Every business decision of the vault, as pure functions over plain values: no storage, no external call,
/// no msg.sender. The contract (the adapter) reads its storage, asks this library, then writes the result and talks to
/// the outside. Being pure, these rules are tested, fuzzed and proved symbolically on their own (test/unit/core,
/// test/symbolic).
library VaultLogic {
    /// @notice Balance of an account after a deposit, or a revert with the rule that forbids it.
    /// @param state Lifecycle state of the vault.
    /// @param balance Current balance of the account.
    /// @param amount Amount to deposit.
    /// @param limit Per-account deposit limit.
    /// @return newBalance Balance after the deposit.
    function deposit(VaultState state, uint256 balance, uint256 amount, uint256 limit)
        internal
        pure
        returns (uint256 newBalance)
    {
        if (amount == 0) revert ZeroAmount();
        if (state != VaultState.Open) revert Vault__InvalidState(state);
        uint256 available = limit > balance ? limit - balance : 0;
        if (amount > available) revert Vault__DepositAboveLimit(amount, available);
        return balance + amount;
    }

    /// @notice Balance of an account after a withdrawal, or a revert with the rule that forbids it.
    /// @dev Allowed in Open and WithdrawOnly; a Closed vault holds nothing.
    /// @param state Lifecycle state of the vault.
    /// @param balance Current balance of the account.
    /// @param amount Amount to withdraw.
    /// @return newBalance Balance after the withdrawal.
    function withdraw(VaultState state, uint256 balance, uint256 amount) internal pure returns (uint256 newBalance) {
        if (amount == 0) revert ZeroAmount();
        if (state == VaultState.Closed) revert Vault__InvalidState(state);
        if (amount > balance) revert Vault__InsufficientBalance(balance, amount);
        return balance - amount;
    }

    /// @notice Reverts unless `from -> to` is a legal lifecycle step: Open -> WithdrawOnly, or WithdrawOnly -> Closed
    /// with no deposit left.
    /// @param from Current state.
    /// @param to Requested state.
    /// @param totalDeposits Deposits the vault still holds.
    function transition(VaultState from, VaultState to, uint256 totalDeposits) internal pure {
        if (from == VaultState.Open && to == VaultState.WithdrawOnly) return;
        if (from == VaultState.WithdrawOnly && to == VaultState.Closed) {
            if (totalDeposits != 0) revert Vault__NotEmpty(totalDeposits);
            return;
        }
        revert Vault__InvalidTransition(from, to);
    }
}
