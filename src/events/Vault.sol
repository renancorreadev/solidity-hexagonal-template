// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {VaultState} from "../types/Vault.sol";

// Events are the vault's public record: off-chain services rebuild balances and state from them. Every state change
// emits one, after the change and before any external call that could reorder logs.

/// @notice An account deposited into the vault.
/// @param account Depositor.
/// @param amount Amount deposited.
/// @param balance Balance of the account after the deposit.
event Deposited(address indexed account, uint256 amount, uint256 balance);

/// @notice An account withdrew from the vault.
/// @param account Owner of the balance.
/// @param amount Amount withdrawn.
/// @param balance Balance of the account after the withdrawal.
event Withdrawn(address indexed account, uint256 amount, uint256 balance);

/// @notice The per-account deposit limit changed.
/// @param previous Previous limit.
/// @param current New limit.
event DepositLimitUpdated(uint256 previous, uint256 current);

/// @notice The vault moved to the next lifecycle state.
/// @param previous State before.
/// @param current State after.
event StateChanged(VaultState indexed previous, VaultState indexed current);
