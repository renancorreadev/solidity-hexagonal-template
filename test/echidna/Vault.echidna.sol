// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {Vault_Invariant_Test} from "../invariant/Vault.invariant.t.sol";

/// @title Echidna adapter for the vault invariants
/// @dev Echidna (foundry test mode) calls setUp() and checks every invariant_ function, but fuzzes only the public
/// functions of this contract and ignores targetContract: they forward to the same handler Foundry drives.
contract Vault_Echidna is Vault_Invariant_Test {
    function deposit(uint256 actorIndex, uint256 amount) external {
        handler.deposit(actorIndex, amount);
    }

    function withdraw(uint256 actorIndex, uint256 amount) external {
        handler.withdraw(actorIndex, amount);
    }

    function togglePause(bool pause) external {
        handler.togglePause(pause);
    }

    function setLimit(uint256 limit) external {
        handler.setLimit(limit);
    }

    function setCompliance(uint256 actorIndex, bool allowed) external {
        handler.setCompliance(actorIndex, allowed);
    }

    function advanceLifecycle(bool close) external {
        handler.advanceLifecycle(close);
    }
}
