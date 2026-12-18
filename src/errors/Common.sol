// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

// Errors shared by every domain. Domain errors live in errors/<Domain>.sol with the `<Domain>__` prefix, so two
// domains can never declare the same file-level name.

/// @notice An address argument is the zero address, or otherwise unusable.
/// @param account The rejected address.
error InvalidAccount(address account);

/// @notice An amount argument is zero where a positive amount is required.
error ZeroAmount();
