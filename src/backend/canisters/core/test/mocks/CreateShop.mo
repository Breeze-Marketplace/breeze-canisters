import List "mo:core/List";
import Principal "mo:core/Principal";

import { type CreateShopFunction; type CreateShopResponse } "../../provisioning/shop/lib";

/// Core's shop provisioning `createShop`, recording every call.
module CreateShopMock {
    public type CreateShopCall = {
        args : (Principal, Blob, { canisterId : Principal; isNewCanister : Bool }, { controllers : [Principal]; details : { name : Text; description : Text } });
    };

    /// A `createShop` that answers with `implementation`, or `#ok(aaaaa-aa)` when null.
    public func new(implementation : ?CreateShopFunction) : {
        fn : CreateShopFunction;
        calls : List.List<CreateShopCall>;
    } {
        let calls = List.empty<CreateShopCall>();
        let fn = func(
            caller : Principal,
            wasm : Blob,
            canister : { canisterId : Principal; isNewCanister : Bool },
            args : {
                controllers : [Principal];
                details : { name : Text; description : Text };
            },
        ) : async CreateShopResponse {
            List.add(calls, { args = (caller, wasm, canister, args) });
            switch (implementation) {
                case (?createShop) {
                    await createShop(caller, wasm, canister, args);
                };
                case (null) { #ok(Principal.fromText("aaaaa-aa")) };
            };
        };
        { fn; calls };
    };

    /// A `createShop` implementation that ignores its arguments and answers with `respond`.
    public func respondingWith(respond : () -> async CreateShopResponse) : CreateShopFunction {
        func(
            _ : Principal,
            _ : Blob,
            _ : { canisterId : Principal; isNewCanister : Bool },
            _ : {
                controllers : [Principal];
                details : { name : Text; description : Text };
            },
        ) : async CreateShopResponse {
            await respond();
        };
    };
};
