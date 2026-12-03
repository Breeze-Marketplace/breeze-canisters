import Map "mo:core/Map";
import Principal "mo:core/Principal";
import Text "mo:core/Text";

import Moderation "Moderation";
import RateLimit "RateLimit";

/// Platform-permission checks against core, for canisters whose staff methods anyone can call
/// (cycles_dispenser BRE-177, feedback BRE-243). Every core lookup costs the caller's canister cycles,
/// so answers are cached per caller and permission, lookups share one budget, and only a few run at
/// once. A role change in core takes up to `CACHE_NANOS` to show, so use this only where that lag is
/// acceptable (reads, and writes that move no funds).
module {
    public let CACHE_NANOS : Int = 300_000_000_000;
    public let MAX_CACHED = 1_000;
    public let MAX_IN_FLIGHT = 5;
    public let LOOKUPS_PER_MINUTE = 60;

    /// Transient: an upgrade only empties the cache.
    public type State = {
        cache : Map.Map<Text, { allowed : Bool; at : Int }>;
        budget : RateLimit.Global;
        var inFlight : Nat;
    };

    public func empty() : State {
        {
            cache = Map.empty();
            budget = RateLimit.global(LOOKUPS_PER_MINUTE, 60_000_000_000);
            var inFlight = 0;
        };
    };

    public type Decision = { #allowed; #denied; #busy };

    /// Core's `hasPlatformPermission`, or a fake in tests.
    public type AskCoreFor = Moderation.AskCore;

    func cacheKey(caller : Principal, permission : Text) : Text = caller.toText() # "/" # permission;

    /// Whether `caller` holds `permission`. Controllers (`isController`) always do; the anonymous
    /// principal never does. `#busy` when a lookup in core is needed but the budget or the in-flight
    /// limit is spent: the caller should retry later.
    public func check(state : State, caller : Principal, isController : Bool, permission : Text, askCore : ?AskCoreFor, now : Int) : async* Decision {
        if (isController) return #allowed;
        if (caller.isAnonymous()) return #denied;
        let key = cacheKey(caller, permission);
        switch (state.cache.get(Text.compare, key)) {
            case (?entry) if (now - entry.at < CACHE_NANOS) {
                return if (entry.allowed) #allowed else #denied;
            };
            case null {};
        };
        if (state.inFlight >= MAX_IN_FLIGHT or not RateLimit.takeGlobal(state.budget, now)) {
            return #busy;
        };
        state.inFlight += 1;
        let allowed = try {
            await* Moderation.hasPlatformPermission(caller, permission, askCore);
        } finally {
            state.inFlight -= 1;
        };
        if (state.cache.size() >= MAX_CACHED) state.cache.clear();
        state.cache.add(Text.compare, key, { allowed; at = now });
        if (allowed) #allowed else #denied;
    };
};
