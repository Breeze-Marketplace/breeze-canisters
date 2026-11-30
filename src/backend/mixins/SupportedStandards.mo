import Standards "../lib/Standards";

/// ICRC-10's `icrc10_supported_standards` over the including canister's constant list (BRE-193).
mixin (supportedStandards : [Standards.Standard]) {
    /// The standards this canister implements: ICRC-10 and the Murmur standards (`MURMUR-*`) whose
    /// methods it has. Fixed for a given wasm version, so clients may cache it per version. No caller
    /// check: it is the same for everyone.
    public query func icrc10_supported_standards() : async [Standards.Standard] {
        supportedStandards;
    };
};
