// Formal properties of the Vault adapter, verified on the implementation contract with the test ERC-20 linked as its
// asset. The compliance registry's answer is a ghost the Prover picks and the AccessManager's answer is free (NONDET),
// so every rule holds for any compliance list and any role configuration. upgradeToAndCall is excluded from parametric
// rules: it replaces the whole code and is governed by ADMIN_ROLE. The domain rules themselves are proved on the core
// by Halmos (test/symbolic).
//
// Limit: the Prover does not resolve SafeERC20's low-level call to the token, so it treats the transfer as unknown
// code that may change any other contract. Rules therefore speak about the vault's own storage; that the asset really
// moves is checked by the Foundry tests and by the solvency invariant (Foundry, Echidna, Medusa).

methods {
    function deposit(uint256) external;
    function withdraw(uint256) external;
    function balanceOf(address) external returns (uint256) envfree;
    function totalDeposits() external returns (uint256) envfree;
    function depositLimit() external returns (uint256) envfree;
    function state() external returns (Vault.VaultState) envfree;
    function paused() external returns (bool) envfree;

    function _.canCall(address, address, bytes4) external => NONDET;
    function _.consumeScheduledOp(address, bytes) external => NONDET;
    // Compliance registry (outbound port), chosen by the Prover.
    function _.isAllowed(address account) external => allowedOf(account) expect bool;
}

// persistent: the unresolved token call must not wipe the registry's answer.
persistent ghost mapping(address => bool) allowedGhost;

function allowedOf(address account) returns bool {
    return allowedGhost[account];
}

definition notUpgrade(method f) returns bool = f.selector != sig:upgradeToAndCall(address, bytes).selector;

/// A deposit happens only for an allowed account, in the Open state, unpaused and within the limit, and credits exactly
/// the caller and the total.
rule depositCreditsCallerAndTotal(env e, uint256 amount) {
    require e.msg.sender != currentContract;
    mathint balanceBefore = balanceOf(e.msg.sender);
    mathint totalBefore = totalDeposits();
    bool wasPaused = paused();
    Vault.VaultState stateBefore = state();

    deposit(e, amount);

    assert allowedGhost[e.msg.sender], "only an allowed account deposits";
    assert !wasPaused && stateBefore == Vault.VaultState.Open, "only while open and unpaused";
    assert balanceOf(e.msg.sender) == balanceBefore + amount, "credits the caller";
    assert totalDeposits() == totalBefore + amount, "credits the total";
    assert balanceOf(e.msg.sender) <= depositLimit(), "within the limit";
}

/// A withdrawal debits exactly the caller and the total.
rule withdrawDebitsCallerAndTotal(env e, uint256 amount) {
    require e.msg.sender != currentContract;
    mathint balanceBefore = balanceOf(e.msg.sender);
    mathint totalBefore = totalDeposits();

    withdraw(e, amount);

    assert balanceOf(e.msg.sender) == balanceBefore - amount, "debits the caller";
    assert totalDeposits() == totalBefore - amount, "debits the total";
}

/// No call changes the balance of anyone but the caller.
rule onlyTheCallersBalanceMoves(env e, method f, calldataarg args, address other) filtered { f -> notUpgrade(f) } {
    require other != e.msg.sender;
    uint256 before = balanceOf(other);

    f(e, args);

    assert balanceOf(other) == before;
}

/// The lifecycle never moves backwards, whatever is called.
rule lifecycleNeverGoesBack(env e, method f, calldataarg args) filtered { f -> notUpgrade(f) } {
    Vault.VaultState before = state();

    f(e, args);

    assert assert_uint8(state()) >= assert_uint8(before);
}

/// A closed vault holds no deposit.
invariant closedMeansEmpty()
    state() == Vault.VaultState.Closed => totalDeposits() == 0
    filtered { f -> notUpgrade(f) }
