// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {VaultLogic} from "../../src/core/VaultLogic.sol";
import {VaultState} from "../../src/types/Vault.sol";

/// @notice Exposes the core library as external functions, so tests can expect its reverts and Halmos can call it.
contract VaultLogicHarness {
    function deposit(VaultState state, uint256 balance, uint256 amount, uint256 limit) external pure returns (uint256) {
        return VaultLogic.deposit(state, balance, amount, limit);
    }

    function withdraw(VaultState state, uint256 balance, uint256 amount) external pure returns (uint256) {
        return VaultLogic.withdraw(state, balance, amount);
    }

    function transition(VaultState from, VaultState to, uint256 totalDeposits) external pure {
        VaultLogic.transition(from, to, totalDeposits);
    }
}
