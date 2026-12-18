// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

/// @notice Lifecycle of the vault. It only moves forward: Open -> WithdrawOnly -> Closed.
/// - Open: deposits and withdrawals.
/// - WithdrawOnly: wind-down; withdrawals only, so every holder can leave.
/// - Closed: terminal; reachable only once every deposit has been withdrawn.
enum VaultState {
    Open,
    WithdrawOnly,
    Closed
}
