// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {VaultState} from "../../types/Vault.sol";
import {IComplianceRegistry} from "../outbound/IComplianceRegistry.sol";

/// @title Vault (inbound port)
/// @notice The vault's external API: what accounts, operators and off-chain services call. Errors and events are
/// file-level declarations in errors/Vault.sol and events/Vault.sol.
interface IVault {
    /// @notice Deposits `amount` of the asset for the caller.
    /// @dev Open state, not paused, caller allowed by the compliance registry, within the deposit limit. The caller
    /// approves the vault first.
    /// @param amount Amount to deposit (asset units).
    function deposit(uint256 amount) external;

    /// @notice Withdraws `amount` of the caller's balance. Never blocked by the pause: holders can always leave.
    /// @param amount Amount to withdraw (asset units).
    function withdraw(uint256 amount) external;

    /// @notice Sets the per-account deposit limit. Lowering it never touches existing balances.
    /// @param newLimit New limit (asset units).
    function setDepositLimit(uint256 newLimit) external;

    /// @notice Starts the wind-down: deposits stop for good, withdrawals continue.
    function startWindDown() external;

    /// @notice Closes the vault for good, once every deposit has been withdrawn.
    function close() external;

    /// @notice Pauses deposits.
    function pause() external;

    /// @notice Lifts the pause.
    function unpause() external;

    /// @notice Asset the vault holds.
    function ASSET() external view returns (IERC20 asset);

    /// @notice Registry that decides who may deposit.
    function COMPLIANCE() external view returns (IComplianceRegistry registry);

    /// @notice Balance of `account` in the vault.
    function balanceOf(address account) external view returns (uint256 balance);

    /// @notice Sum of every balance in the vault.
    function totalDeposits() external view returns (uint256 total);

    /// @notice Per-account deposit limit.
    function depositLimit() external view returns (uint256 limit);

    /// @notice Current lifecycle state.
    function state() external view returns (VaultState current);
}
