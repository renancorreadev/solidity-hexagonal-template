// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {VaultState} from "../types/Vault.sol";

/// @notice The vault's state does not allow the operation.
/// @param current State of the vault.
error Vault__InvalidState(VaultState current);

/// @notice The deposit would take the account above the deposit limit.
/// @param amount Amount requested.
/// @param available What the account can still deposit.
error Vault__DepositAboveLimit(uint256 amount, uint256 available);

/// @notice The account withdraws more than it holds.
/// @param balance Balance of the account.
/// @param requested Amount requested.
error Vault__InsufficientBalance(uint256 balance, uint256 requested);

/// @notice The compliance registry does not allow the account to deposit.
/// @param account The account.
error Vault__NotAllowed(address account);

/// @notice The lifecycle does not allow this transition (it only moves forward, one step at a time).
/// @param from Current state.
/// @param to Requested state.
error Vault__InvalidTransition(VaultState from, VaultState to);

/// @notice The vault cannot close while it still holds deposits.
/// @param totalDeposits Deposits still held.
error Vault__NotEmpty(uint256 totalDeposits);

/// @notice The vault received a different amount than the one transferred (fee-on-transfer or rebasing asset).
/// @param received Amount actually received.
/// @param expected Amount of the deposit.
error Vault__BalanceMismatch(uint256 received, uint256 expected);
