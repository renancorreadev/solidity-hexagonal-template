// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

/// @title Compliance registry (outbound port)
/// @notice What the vault needs from the outside to accept a deposit: whether an account is allowed. Any contract that
/// implements it is an adapter (a KYC registry, an allowlist, a sanctions screen); the vault depends only on this port.
interface IComplianceRegistry {
    /// @notice Whether `account` may deposit now.
    /// @param account The account.
    /// @return allowed True when the account may deposit.
    function isAllowed(address account) external view returns (bool allowed);
}
