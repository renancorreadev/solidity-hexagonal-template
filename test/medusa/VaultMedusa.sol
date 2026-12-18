// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {AccessManager} from "@openzeppelin/contracts/access/manager/AccessManager.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

import {Vault} from "../../src/Vault.sol";
import {IComplianceRegistry} from "../../src/interfaces/outbound/IComplianceRegistry.sol";
import {VaultState} from "../../src/types/Vault.sol";
import {MockComplianceRegistry, MockERC20} from "../mocks/Mocks.sol";

/// @notice One depositor account the harness drives (Medusa has no prank).
contract Depositor {
    function approve(MockERC20 asset, address spender) external {
        asset.approve(spender, type(uint256).max);
    }

    function deposit(Vault vault, uint256 amount) external {
        vault.deposit(amount);
    }

    function withdraw(Vault vault, uint256 amount) external {
        vault.withdraw(amount);
    }
}

/// @title Medusa harness for the vault
/// @dev Medusa never calls setUp() and only counts properties returning bool, so the system is built in the
/// constructor and each invariant is a property_ function. The harness is the AccessManager's admin, so it can pause
/// and wind down directly. Same properties as the Foundry and Echidna invariant suite.
contract VaultMedusa {
    MockERC20 internal asset;
    MockComplianceRegistry internal compliance;
    Vault internal vault;
    Depositor[2] internal depositors;

    uint256 internal ghostSum;
    bool internal ghostWithdrawBlocked;
    uint8 internal ghostMaxState;
    bool internal ghostStateWentBack;

    constructor() {
        AccessManager manager = new AccessManager(address(this));
        asset = new MockERC20();
        compliance = new MockComplianceRegistry();
        Vault implementation = new Vault(asset, IComplianceRegistry(address(compliance)));
        vault = Vault(
            address(
                new ERC1967Proxy(address(implementation), abi.encodeCall(Vault.initialize, (address(manager), 1000e18)))
            )
        );
        for (uint256 i; i < 2; ++i) {
            depositors[i] = new Depositor();
            compliance.setAllowed(address(depositors[i]), true);
            asset.mint(address(depositors[i]), 1_000_000e18);
            depositors[i].approve(asset, address(vault));
        }
    }

    function deposit(uint256 who, uint256 amount) external {
        amount = amount % 2000e18 + 1;
        try depositors[who % 2].deposit(vault, amount) {
            ghostSum += amount;
        } catch {}
        _track();
    }

    function withdraw(uint256 who, uint256 amount) external {
        Depositor depositor = depositors[who % 2];
        uint256 balance = vault.balanceOf(address(depositor));
        if (balance == 0) return;
        amount = amount % balance + 1;
        try depositor.withdraw(vault, amount) {
            ghostSum -= amount;
        } catch {
            ghostWithdrawBlocked = true;
        }
        _track();
    }

    function togglePause(bool pause) external {
        if (pause) {
            try vault.pause() {} catch {}
        } else {
            try vault.unpause() {} catch {}
        }
    }

    function setLimit(uint256 limit) external {
        vault.setDepositLimit(limit % 5000e18);
    }

    function setCompliance(uint256 who, bool allowed) external {
        compliance.setAllowed(address(depositors[who % 2]), allowed);
    }

    function advanceLifecycle(bool close) external {
        if (close) {
            try vault.close() {} catch {}
        } else {
            try vault.startWindDown() {} catch {}
        }
        _track();
    }

    function property_TotalEqualsSumOfBalances() external view returns (bool) {
        uint256 sum = vault.balanceOf(address(depositors[0])) + vault.balanceOf(address(depositors[1]));
        return vault.totalDeposits() == sum && sum == ghostSum;
    }

    function property_Solvent() external view returns (bool) {
        return asset.balanceOf(address(vault)) >= vault.totalDeposits();
    }

    function property_StateNeverGoesBack() external view returns (bool) {
        return !ghostStateWentBack;
    }

    function property_WithdrawalsNeverBlocked() external view returns (bool) {
        return !ghostWithdrawBlocked;
    }

    function _track() private {
        uint8 current = uint8(vault.state());
        if (current < ghostMaxState) ghostStateWentBack = true;
        if (current > ghostMaxState) ghostMaxState = current;
    }

    function property_ClosedMeansEmpty() external view returns (bool) {
        return vault.state() != VaultState.Closed || vault.totalDeposits() == 0;
    }
}
