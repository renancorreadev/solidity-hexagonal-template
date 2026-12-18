// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

// AccessManager role ids. ADMIN_ROLE (0) is the AccessManager's own and governs upgrades; give it to a timelock.
// The deployment binds each restricted function to its role with AccessManager.setTargetFunctionRole.

/// @dev Sets the deposit limit and winds the vault down (setDepositLimit, startWindDown, close).
uint64 constant VAULT_MANAGER_ROLE = 1;

/// @dev Pauses and unpauses deposits (pause, unpause). Withdrawals are never paused.
uint64 constant PAUSER_ROLE = 2;
