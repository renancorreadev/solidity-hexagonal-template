// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {VaultState} from "../../src/types/Vault.sol";
import {VaultLogicHarness} from "../harness/VaultLogicHarness.sol";

/// @title Core rules proved for every input (Halmos)
/// @dev The core is pure, so the proofs need no setup beyond the harness and no bounds on the inputs: each check_
/// holds for every value of every argument, not a sample.
contract VaultLogic_Symbolic is VaultLogicHarness {
    /// @dev A successful deposit never takes the balance above the limit and credits exactly the amount.
    function check_DepositRespectsTheLimit(uint8 stateRaw, uint256 balance, uint256 amount, uint256 limit)
        external
        view
    {
        VaultState state = VaultState(stateRaw % 3);
        try this.deposit(state, balance, amount, limit) returns (uint256 newBalance) {
            assert(state == VaultState.Open);
            assert(amount > 0);
            assert(newBalance <= limit);
            assert(newBalance == balance + amount);
        } catch {
            assert(state != VaultState.Open || amount == 0 || amount > limit || balance > limit - amount);
        }
    }

    /// @dev A successful withdrawal never exceeds the balance and debits exactly the amount.
    function check_WithdrawNeverExceedsTheBalance(uint8 stateRaw, uint256 balance, uint256 amount) external view {
        VaultState state = VaultState(stateRaw % 3);
        try this.withdraw(state, balance, amount) returns (uint256 newBalance) {
            assert(state != VaultState.Closed);
            assert(amount > 0 && amount <= balance);
            assert(newBalance == balance - amount);
        } catch {
            assert(state == VaultState.Closed || amount == 0 || amount > balance);
        }
    }

    /// @dev The lifecycle only moves one step forward, and closing requires an empty vault.
    function check_LifecycleOnlyMovesForward(uint8 fromRaw, uint8 toRaw, uint256 total) external view {
        VaultState from = VaultState(fromRaw % 3);
        VaultState to = VaultState(toRaw % 3);
        try this.transition(from, to, total) {
            assert(uint8(to) == uint8(from) + 1);
            assert(to != VaultState.Closed || total == 0);
        } catch {
            assert(uint8(to) != uint8(from) + 1 || (to == VaultState.Closed && total != 0));
        }
    }
}
