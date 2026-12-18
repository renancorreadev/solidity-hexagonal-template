// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

import {IComplianceRegistry} from "../../src/interfaces/outbound/IComplianceRegistry.sol";

/// @notice Plain ERC-20 asset with a public mint.
contract MockERC20 is ERC20 {
    constructor() ERC20("Mock Asset", "MOCK") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

/// @notice ERC-20 that keeps 1% of every transfer: the vault must reject it at deposit.
contract MockFeeOnTransferToken is ERC20 {
    constructor() ERC20("Fee Asset", "FEE") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function _update(address from, address to, uint256 value) internal override {
        if (from != address(0) && to != address(0)) {
            uint256 fee = value / 100;
            super._update(from, address(0), fee);
            value -= fee;
        }
        super._update(from, to, value);
    }
}

/// @notice Test adapter of the compliance port: an allowlist the test controls.
contract MockComplianceRegistry is IComplianceRegistry {
    mapping(address account => bool allowed) public allowed;

    function setAllowed(address account, bool isAllowed_) external {
        allowed[account] = isAllowed_;
    }

    function isAllowed(address account) external view returns (bool) {
        return allowed[account];
    }
}
