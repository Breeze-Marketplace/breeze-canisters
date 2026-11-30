import Array "mo:core/Array";
import Error "mo:core/Error";
import Principal "mo:core/Principal";

import ShopInterface "../../../interfaces/shop";

/// Subscribing core to a shop's events, and checking it still is (BRE-195). The shop calls core's
/// `onShopDetailsUpdated`, `onProductUpdated`, `onProductDeleted` and `onOrderUpdated` (BRE-233).
module {
    /// The shop is untrusted: a silent one must not hold up core's stop or upgrade (BRE-67/69/119).
    let callTimeoutSeconds : Nat32 = 30;

    /// The standard whose subscribe methods take no listener: the shop calls fixed methods on the
    /// caller (BRE-233).
    let EVENTS_STANDARD = "MURMUR-SHOP-EVENTS-1";

    /// Subscribes the caller (core) to the shop's details, product and order events. Throws if a call
    /// fails, or if the shop doesn't list `MURMUR-SHOP-EVENTS-1`: an older shop takes a function
    /// reference instead, so it has to be upgraded first.
    public func subscribe(shopId : Principal) : async () {
        let shop = actor (shopId.toText()) : ShopInterface.Shop;
        let standards = await (with timeout = callTimeoutSeconds) shop.icrc10_supported_standards();
        if (not Array.any(standards, func(standard : { name : Text; url : Text }) : Bool = standard.name == EVENTS_STANDARD)) {
            throw Error.reject("The shop doesn't list " # EVENTS_STANDARD # ": upgrade it before core can subscribe");
        };
        await (with timeout = callTimeoutSeconds) shop.subscribeToShopDetailsUpdated();
        await (with timeout = callTimeoutSeconds) shop.subscribeToProductUpdated();
        await (with timeout = callTimeoutSeconds) shop.subscribeToProductDeleted();
        await (with timeout = callTimeoutSeconds) shop.subscribeToOrderUpdated();
    };

    /// The events the shop sends the caller (core). Throws on shop versions from before BRE-195.
    public func subscriptions(shopId : Principal) : async [ShopInterface.EventKind] {
        let shop = actor (shopId.toText()) : ShopInterface.Shop;
        await (with timeout = callTimeoutSeconds) shop.getMyEventSubscriptions();
    };
};
