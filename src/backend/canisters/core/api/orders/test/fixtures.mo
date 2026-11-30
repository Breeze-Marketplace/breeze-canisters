import CoreSet "mo:core/Set";
import Map "mo:map/Map";
import Set "mo:map/Set";

import LoggerMock "../../../../../lib/test/mocks/Logger";
import ShopInterface "../../../../../interfaces/shop";
import OrderAPI "../lib";

module OrderFixtures {
    public type ShopRegistry = {
        getShopName : (Principal) -> Text;
        isRegisteredShop : (Principal) -> Bool;
    };

    /// `amount` US cents.
    public func usd(amount : Nat64) : ShopInterface.Money {
        {
            currency = { class_ = #FiatCurrency; symbol = "USD" };
            amount;
            metadata = { decimals = 2 };
        };
    };

    /// A registry where every shop is registered and named "Test Shop".
    public let everyShopRegistered : ShopRegistry = {
        getShopName = func(_ : Principal) : Text = "Test Shop";
        isRegisteredShop = func(_ : Principal) : Bool = true;
    };

    /// A registry holding only `registeredShops`, read live, each named "Hosted Shop".
    public func registryOf(registeredShops : Set.Set<Principal>) : ShopRegistry {
        {
            getShopName = func(_ : Principal) : Text = "Hosted Shop";
            isRegisteredShop = func(shopId : Principal) : Bool = Set.has(registeredShops, Set.phash, shopId);
        };
    };

    /// No orders yet, a silent logger and the given shop registry.
    public func dependencies(shopApi : ShopRegistry) : OrderAPI.Dependencies {
        {
            orders = Map.new<OrderAPI.OrderKey, OrderAPI.Order>();
            ordersByBuyer = Map.new<Principal, CoreSet.Set<OrderAPI.UserOrderCursor>>();
            unsubscribedShops = Set.new<Principal>();
            catchUp = OrderAPI.emptyCatchUpState();
            shopApi;
            logger = LoggerMock.silent();
        };
    };
};
