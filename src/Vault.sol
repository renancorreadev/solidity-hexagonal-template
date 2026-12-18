// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {
    AccessManagedUpgradeable
} from "@openzeppelin/contracts-upgradeable/access/manager/AccessManagedUpgradeable.sol";
import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";

import {VaultLogic} from "./core/VaultLogic.sol";
import {InvalidAccount} from "./errors/Common.sol";
import {Vault__BalanceMismatch, Vault__NotAllowed} from "./errors/Vault.sol";
import {DepositLimitUpdated, Deposited, StateChanged, Withdrawn} from "./events/Vault.sol";
import {IVault} from "./interfaces/inbound/IVault.sol";
import {IComplianceRegistry} from "./interfaces/outbound/IComplianceRegistry.sol";
import {VaultState} from "./types/Vault.sol";

/// @title Vault (adapter)
/// @notice Holds one ERC-20 asset for accounts the compliance registry allows, up to a per-account limit, through a
/// one-way lifecycle (Open -> WithdrawOnly -> Closed). Withdrawals are never paused.
/// @dev The hexagonal shell around core/VaultLogic: this contract only reads storage, asks the core, writes the result,
/// emits the event and talks to the outside (asset, compliance registry, AccessManager). No business rule lives here.
/// UUPS behind an ERC1967Proxy, administered through the AccessManager:
/// - setDepositLimit, startWindDown and close are bound to VAULT_MANAGER_ROLE, pause and unpause to PAUSER_ROLE
///   (types/Roles.sol), by the deployment;
/// - upgradeToAndCall keeps the AccessManager default, ADMIN_ROLE, which should be a timelock.
/// @custom:security The asset is trusted to be a plain ERC-20: a fee-on-transfer or rebasing token is rejected at
/// deposit (balance check). The compliance registry is trusted to answer honestly; it is a view call (STATICCALL).
contract Vault is
    Initializable,
    AccessManagedUpgradeable,
    PausableUpgradeable,
    ReentrancyGuardTransient,
    UUPSUpgradeable,
    IVault
{
    using SafeERC20 for IERC20;

    /// @custom:storage-location erc7201:template.storage.Vault
    struct VaultStorage {
        mapping(address account => uint256 balance) balanceOf;
        uint256 totalDeposits;
        uint256 depositLimit;
        VaultState state;
    }

    // keccak256(abi.encode(uint256(keccak256("template.storage.Vault")) - 1)) & ~bytes32(uint256(0xff))
    bytes32 private constant STORAGE_LOCATION = 0x6e9a52d79c5fe3f0f0ddab9857d4618afebbc3e66d3f03ab3d02a3f0981db900;

    /// @inheritdoc IVault
    IERC20 public immutable ASSET;
    /// @inheritdoc IVault
    IComplianceRegistry public immutable COMPLIANCE;

    /// @param asset ERC-20 the vault holds. Immutable in the implementation: changing it requires an upgrade.
    /// @param compliance Registry that decides who may deposit. Immutable in the implementation.
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor(IERC20 asset, IComplianceRegistry compliance) {
        if (address(asset) == address(0)) revert InvalidAccount(address(asset));
        if (address(compliance) == address(0)) revert InvalidAccount(address(compliance));
        ASSET = asset;
        COMPLIANCE = compliance;
        _disableInitializers();
    }

    /// @notice Initializes the proxy: AccessManager and first deposit limit. The vault starts Open and unpaused.
    /// @param accessManager AccessManager that authorizes every restricted function.
    /// @param initialLimit Per-account deposit limit.
    function initialize(address accessManager, uint256 initialLimit) external initializer {
        if (accessManager == address(0)) revert InvalidAccount(accessManager);
        __AccessManaged_init(accessManager);
        __Pausable_init();
        _getStorage().depositLimit = initialLimit;
        emit DepositLimitUpdated(0, initialLimit);
    }

    /* ---------------------------------------------------------------- accounts */

    /// @inheritdoc IVault
    /// @dev Effects before the transfer; the received-balance check after it reverts the whole deposit if the asset
    /// delivered a different amount. nonReentrant: the asset is an external call with state at stake.
    function deposit(uint256 amount) external nonReentrant whenNotPaused {
        if (!COMPLIANCE.isAllowed(msg.sender)) revert Vault__NotAllowed(msg.sender);
        VaultStorage storage $ = _getStorage();
        uint256 newBalance = VaultLogic.deposit($.state, $.balanceOf[msg.sender], amount, $.depositLimit);

        $.balanceOf[msg.sender] = newBalance;
        $.totalDeposits += amount;
        emit Deposited(msg.sender, amount, newBalance);

        uint256 before = ASSET.balanceOf(address(this));
        ASSET.safeTransferFrom(msg.sender, address(this), amount);
        uint256 received = ASSET.balanceOf(address(this)) - before;
        if (received != amount) revert Vault__BalanceMismatch(received, amount);
    }

    /// @inheritdoc IVault
    /// @dev Not paused on purpose: holders can always leave. Checks-effects-interactions, nonReentrant.
    function withdraw(uint256 amount) external nonReentrant {
        VaultStorage storage $ = _getStorage();
        uint256 newBalance = VaultLogic.withdraw($.state, $.balanceOf[msg.sender], amount);

        $.balanceOf[msg.sender] = newBalance;
        $.totalDeposits -= amount;
        emit Withdrawn(msg.sender, amount, newBalance);

        ASSET.safeTransfer(msg.sender, amount);
    }

    /* ---------------------------------------------------------------- operations (AccessManager) */

    /// @inheritdoc IVault
    function setDepositLimit(uint256 newLimit) external restricted {
        VaultStorage storage $ = _getStorage();
        // The only external call before the event is the AccessManager check of `restricted` (governance contract).
        // forge-lint: disable-next-line(reentrancy-events)
        emit DepositLimitUpdated($.depositLimit, newLimit);
        $.depositLimit = newLimit;
    }

    /// @inheritdoc IVault
    function startWindDown() external restricted {
        _moveTo(VaultState.WithdrawOnly);
    }

    /// @inheritdoc IVault
    function close() external restricted {
        _moveTo(VaultState.Closed);
    }

    /// @inheritdoc IVault
    function pause() external restricted {
        _pause();
    }

    /// @inheritdoc IVault
    function unpause() external restricted {
        _unpause();
    }

    /* ---------------------------------------------------------------- views */

    /// @inheritdoc IVault
    function balanceOf(address account) external view returns (uint256 balance) {
        return _getStorage().balanceOf[account];
    }

    /// @inheritdoc IVault
    function totalDeposits() external view returns (uint256 total) {
        return _getStorage().totalDeposits;
    }

    /// @inheritdoc IVault
    function depositLimit() external view returns (uint256 limit) {
        return _getStorage().depositLimit;
    }

    /// @inheritdoc IVault
    function state() external view returns (VaultState current) {
        return _getStorage().state;
    }

    /* ---------------------------------------------------------------- internal */

    function _moveTo(VaultState next) private {
        VaultStorage storage $ = _getStorage();
        VaultState current = $.state;
        VaultLogic.transition(current, next, $.totalDeposits);
        $.state = next;
        // Callers are `restricted`: the only external call before the event is the AccessManager check.
        // forge-lint: disable-next-line(reentrancy-events)
        emit StateChanged(current, next);
    }

    /// @dev Upgrades go through the AccessManager: by default upgradeToAndCall requires ADMIN_ROLE.
    function _authorizeUpgrade(address) internal override restricted {}

    function _getStorage() private pure returns (VaultStorage storage $) {
        assembly {
            $.slot := STORAGE_LOCATION
        }
    }
}
