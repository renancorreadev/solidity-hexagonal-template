// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {Test} from "forge-std/Test.sol";

import {Vault} from "../../src/Vault.sol";
import {VaultState} from "../../src/types/Vault.sol";
import {MockComplianceRegistry} from "../mocks/Mocks.sol";
import {VaultBase} from "../utils/VaultBase.t.sol";

/// @title Handler for the vault invariants
/// @notice Drives deposits, withdrawals, the pause, the limit, compliance and the lifecycle in random order, and keeps
/// ghost values: the expected sum of balances, the furthest state reached, and whether a withdrawal of an existing
/// balance ever failed.
contract VaultHandler is Test {
    Vault internal immutable VAULT;
    MockComplianceRegistry internal immutable COMPLIANCE;
    address internal immutable MANAGER;
    address internal immutable PAUSER;
    address[] internal actors;

    uint256 public ghostSum;
    uint8 public ghostMaxState;
    bool public ghostStateWentBack;
    bool public ghostWithdrawBlocked;

    constructor(
        Vault vault,
        MockComplianceRegistry compliance,
        address manager,
        address pauser,
        address[] memory actors_
    ) {
        VAULT = vault;
        COMPLIANCE = compliance;
        MANAGER = manager;
        PAUSER = pauser;
        actors = actors_;
    }

    function deposit(uint256 actorIndex, uint256 amount) external {
        address actor = _actor(actorIndex);
        amount = bound(amount, 1, 2000e18);
        vm.prank(actor);
        try VAULT.deposit(amount) {
            ghostSum += amount;
        } catch {}
        _track();
    }

    /// @dev Withdraws part of an existing balance: in Open or WithdrawOnly it must always succeed (never paused).
    function withdraw(uint256 actorIndex, uint256 amount) external {
        address actor = _actor(actorIndex);
        uint256 balance = VAULT.balanceOf(actor);
        if (balance == 0) return;
        amount = bound(amount, 1, balance);
        vm.prank(actor);
        try VAULT.withdraw(amount) {
            ghostSum -= amount;
        } catch {
            ghostWithdrawBlocked = true;
        }
        _track();
    }

    function togglePause(bool pause) external {
        vm.prank(PAUSER);
        if (pause) {
            try VAULT.pause() {} catch {}
        } else {
            try VAULT.unpause() {} catch {}
        }
    }

    function setLimit(uint256 limit) external {
        vm.prank(MANAGER);
        VAULT.setDepositLimit(bound(limit, 0, 5000e18));
    }

    function setCompliance(uint256 actorIndex, bool allowed) external {
        COMPLIANCE.setAllowed(_actor(actorIndex), allowed);
    }

    function advanceLifecycle(bool close) external {
        vm.prank(MANAGER);
        if (close) {
            try VAULT.close() {} catch {}
        } else {
            try VAULT.startWindDown() {} catch {}
        }
        _track();
    }

    function actorCount() external view returns (uint256) {
        return actors.length;
    }

    function actorAt(uint256 index) external view returns (address) {
        return actors[index];
    }

    function _actor(uint256 index) private view returns (address) {
        return actors[bound(index, 0, actors.length - 1)];
    }

    function _track() private {
        uint8 current = uint8(VAULT.state());
        if (current < ghostMaxState) ghostStateWentBack = true;
        if (current > ghostMaxState) ghostMaxState = current;
    }
}

/// @title Vault invariants
contract Vault_Invariant_Test is VaultBase {
    VaultHandler internal handler;

    function setUp() public virtual override {
        VaultBase.setUp();
        address[] memory actors = new address[](2);
        actors[0] = alice;
        actors[1] = bob;
        handler = new VaultHandler(vault, compliance, manager, pauser, actors);
        targetContract(address(handler));
    }

    /// @dev The total equals the sum of every balance, and the deposits the handler saw.
    function invariant_TotalEqualsSumOfBalances() external view {
        uint256 sum;
        for (uint256 i; i < handler.actorCount(); ++i) {
            sum += vault.balanceOf(handler.actorAt(i));
        }
        assertEq(vault.totalDeposits(), sum, "total == sum of balances");
        assertEq(vault.totalDeposits(), handler.ghostSum(), "total == ghost sum");
    }

    /// @dev The vault always holds at least what it owes.
    function invariant_Solvent() external view {
        assertGe(asset.balanceOf(address(vault)), vault.totalDeposits());
    }

    /// @dev The lifecycle only moves forward.
    function invariant_StateNeverGoesBack() external view {
        assertFalse(handler.ghostStateWentBack());
    }

    /// @dev Holders can always withdraw what they own: neither the pause nor compliance can trap funds.
    function invariant_WithdrawalsNeverBlocked() external view {
        assertFalse(handler.ghostWithdrawBlocked());
    }

    /// @dev A closed vault holds nothing.
    function invariant_ClosedMeansEmpty() external view {
        if (vault.state() == VaultState.Closed) assertEq(vault.totalDeposits(), 0);
    }
}
