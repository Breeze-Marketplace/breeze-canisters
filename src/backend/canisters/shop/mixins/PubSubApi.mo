import Error "mo:core/Error";
import { type Result } "mo:core/Result";
import Principal "mo:core/Principal";

import AuthService "../lib/auth";
import ShopPermissions "../lib/permissions";
import PubSubService "../lib/pubsub";

/// Event subscriptions (per caller: subscribing again changes nothing). Core subscribes to all four.
///
/// The shop calls a fixed method on the subscriber's own canister for each event
/// (`PubSubService.LISTENER_METHODS`: `onProductUpdated`, `onProductDeleted`, `onShopDetailsUpdated`,
/// `onOrderUpdated`), never another canister, so a subscriber can't send a shop's events, which
/// carry buyers and order contents, elsewhere (BRE-233).
///
/// Only the shop's controllers and principals with the Owner, Admin or Marketplace role may
/// subscribe, and each event has at most `PubSubService.MAX_SUBSCRIBERS_PER_EVENT` subscribers
/// (BRE-67). A refused subscription throws, so the methods keep their `() -> ()` shape for core.
/// Core is a controller of the shops it creates; a shop registered with core's `registerShop` must
/// grant core `#Marketplace` (or make it a controller) before core can subscribe.
mixin (pubSubService : PubSubService.PubSubService, authService : AuthService.AuthService) {
    func requireSubscribed(result : Result<(), PubSubService.SubscribeError>) : async* () {
        switch (result) {
            case (#ok) {};
            case (#err(#Unauthorized(msg) or #TooManySubscribers(msg))) {
                throw Error.reject(msg);
            };
        };
    };

    /// Subscribes `caller` to active product create/update events, sent to its `onProductUpdated`.
    public shared ({ caller }) func subscribeToProductUpdated() : async () {
        pubSubService.logger.info("Subscribing caller to product updated events: " # Principal.toText(caller));
        await* requireSubscribed(pubSubService.subscribeToProductUpdated(caller));
    };

    /// Removes the caller's own subscription, so it needs no role.
    public shared ({ caller }) func unsubscribeFromProductUpdated() : async () {
        pubSubService.unsubscribeFromProductUpdated(caller);
        pubSubService.logger.info("Unsubscribed caller from product updated events: " # Principal.toText(caller));
    };

    /// Subscribes `caller` to product delete/archive notifications, sent to its `onProductDeleted`.
    public shared ({ caller }) func subscribeToProductDeleted() : async () {
        pubSubService.logger.info("Subscribing caller to product deleted events: " # Principal.toText(caller));
        await* requireSubscribed(pubSubService.subscribeToProductDeleted(caller));
    };

    /// Removes the caller's own subscription, so it needs no role.
    public shared ({ caller }) func unsubscribeFromProductDeleted() : async () {
        pubSubService.unsubscribeFromProductDeleted(caller);
        pubSubService.logger.info("Unsubscribed caller from product deleted events: " # Principal.toText(caller));
    };

    /// Subscribes `caller` to shop metadata and location change events, sent to its `onShopDetailsUpdated`.
    public shared ({ caller }) func subscribeToShopDetailsUpdated() : async () {
        pubSubService.logger.info("Subscribing caller to shop details updated events: " # Principal.toText(caller));
        await* requireSubscribed(pubSubService.subscribeToShopDetailsUpdated(caller));
    };

    /// Removes the caller's own subscription, so it needs no role.
    public shared ({ caller }) func unsubscribeFromShopDetailsUpdated() : async () {
        pubSubService.unsubscribeFromShopDetailsUpdated(caller);
        pubSubService.logger.info("Unsubscribed caller from shop details updated events: " # Principal.toText(caller));
    };

    /// Subscribes `caller` to order create/update events, which carry the buyer and the order
    /// contents, sent to its `onOrderUpdated`.
    public shared ({ caller }) func subscribeToOrderUpdated() : async () {
        pubSubService.logger.info("Subscribing caller to order updated events: " # Principal.toText(caller));
        await* requireSubscribed(pubSubService.subscribeToOrderUpdated(caller));
    };

    /// Removes the caller's own subscription, so it needs no role.
    public shared ({ caller }) func unsubscribeFromOrderUpdated() : async () {
        pubSubService.unsubscribeFromOrderUpdated(caller);
        pubSubService.logger.info("Unsubscribed caller from order updated events: " # Principal.toText(caller));
    };

    /// The events the caller is subscribed to, so core can tell when it has lost a subscription and
    /// subscribe again (BRE-195). No permission check: it shows only the caller's own subscriptions.
    public shared query ({ caller }) func getMyEventSubscriptions() : async [PubSubService.EventKind] {
        pubSubService.subscriptionsOf(caller);
    };

    type ListEventSubscribersResult = Result<PubSubService.Subscribers, { #Unauthorized : Text }>;

    /// Lists each event's subscribers. Owner or Admin.
    public shared query ({ caller }) func listEventSubscribers() : async ListEventSubscribersResult {
        if (not AuthService.hasPermission(authService, caller, ShopPermissions.eventsView)) {
            return #err(#Unauthorized("Only Owner or Admin can list event subscribers"));
        };
        #ok(pubSubService.listSubscribers());
    };

    type RemoveEventSubscriberResult = Result<Bool, { #Unauthorized : Text }>;

    /// Removes `principal`'s subscription to `event`; returns whether it had one. Owner or Admin.
    public shared ({ caller }) func removeEventSubscriber(
        event : PubSubService.EventKind,
        principal : Principal,
    ) : async RemoveEventSubscriberResult {
        if (not AuthService.hasPermission(authService, caller, ShopPermissions.eventsManage)) {
            return #err(#Unauthorized("Only Owner or Admin can remove event subscribers"));
        };
        let removed = pubSubService.removeSubscriber(event, principal);
        if (removed) {
            pubSubService.logger.info("Removed " # Principal.toText(principal) # " from " # debug_show (event) # " subscribers (by " # Principal.toText(caller) # ")");
        };
        #ok(removed);
    };
};
