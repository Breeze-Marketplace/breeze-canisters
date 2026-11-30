import List "mo:core/List";
import { type Result } "mo:core/Result";

import { type ReleaseCanisterDependencies; type ReleaseCanisterFunction } "../../api/canister_management/lib";

/// The canister factory's pool and core's `releaseCanister`, recording every call.
module CanisterFactoryMock {
    public type AddCanisterToPoolFunction = (Principal) -> async Result<(), { #Unauthorized : Text }>;

    public type AddCanisterToPoolCall = {
        canisterId : Principal;
    };

    /// A factory whose `addCanisterToPool` answers with `implementation`, or `#ok` when null.
    public func new(implementation : ?AddCanisterToPoolFunction) : {
        canisterFactory : { addCanisterToPool : AddCanisterToPoolFunction };
        calls : List.List<AddCanisterToPoolCall>;
    } {
        let calls = List.empty<AddCanisterToPoolCall>();
        let canisterFactory = {
            addCanisterToPool = func(canisterId : Principal) : async Result<(), { #Unauthorized : Text }> {
                List.add(calls, { canisterId });
                switch (implementation) {
                    case (?addCanisterToPool) {
                        await addCanisterToPool(canisterId);
                    };
                    case (null) { #ok };
                };
            };
        };
        { canisterFactory; calls };
    };

    public type ReleaseCanisterCall = {
        args : (Principal, ReleaseCanisterDependencies);
    };

    /// A `releaseCanister` that only records its calls.
    public func releaseCanister() : {
        fn : ReleaseCanisterFunction;
        calls : List.List<ReleaseCanisterCall>;
    } {
        let calls = List.empty<ReleaseCanisterCall>();
        let fn = func(canisterId : Principal, dependencies : ReleaseCanisterDependencies) : async () {
            List.add(calls, { args = (canisterId, dependencies) });
        };
        { fn; calls };
    };
};
