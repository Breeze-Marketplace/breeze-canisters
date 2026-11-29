import Map "mo:map/Map";

// The shop now calls fixed methods (`onProductUpdated`, …) on each subscriber's own canister instead
// of a function reference the subscriber passed (BRE-233), so a subscriber can't send the shop's
// events to another canister. The stored function references are dropped with every subscription:
// core subscribes again through its daily subscription check (BRE-195), or at once with "Check all
// shops now" on /admin/shops.
module {
    type Currency = {
        class_ : { #Cryptocurrency; #FiatCurrency };
        symbol : Text;
    };
    type Money = {
        amount : Nat64;
        currency : Currency;
        metadata : { decimals : Nat32 };
    };

    type LineItemSnapshot = {
        listedPrices : [Money];
        options : [(Text, Text)];
        productId : Nat32;
        quantity : Nat32;
        sku : ?Text;
        title : Text;
        unitPrice : Money;
        variantId : Nat32;
    };
    type Totals = {
        discounts : Money;
        shipping : Money;
        subtotal : Money;
        tax : Money;
        total : Money;
    };
    type OrderStatus = {
        #awaitingPayment;
        #canceled;
        #created;
        #fulfilled;
        #paid;
        #partiallyFulfilled;
        #processing;
        #refunded;
    };
    type OrderUpdatedEventListener = shared {
        data : {
            buyer : Principal;
            createdAt : Int;
            items : [LineItemSnapshot];
            logEvent : ?{ at : Int; seq : Nat };
            orderId : Nat32;
            status : OrderStatus;
            totals : Totals;
        };
    } -> async ();

    type ProductDeletedEventListener = shared { data : { productId : Nat32 } } -> async ();

    type ProductUpdatedVariant = {
        attributes : [{ key : Text; value : Text }];
        imageUrls : [Text];
        name : Text;
        priceCatalog : [Money];
        release : ?{
            artist : Text;
            genre : ?Text;
            kind : { #Album; #EP; #Single };
        };
        sku : Text;
        status : { #Active; #Archived; #Draft; #Inactive };
        variantId : Nat32;
    };
    type ProductUpdatedEventListener = shared {
        data : {
            category : ?Text;
            description : Text;
            productId : Nat32;
            productType : { #Digital; #Physical; #Service };
            tags : [Text];
            title : Text;
            variants : [ProductUpdatedVariant];
        };
    } -> async ();

    type Address = {
        city : Text;
        country : Text;
        line1 : Text;
        line2 : ?Text;
        postalCode : Text;
        region : Text;
    };
    type ShopDetailsUpdatedEventListener = shared {
        data : {
            bannerImageUrl : ?Text;
            description : Text;
            locationPublic : Bool;
            logoUrl : Text;
            name : Text;
            physicalLocation : ?{ #FullAddress : Address; #PostalCode : Text };
            presentation : ?{ #artist; #storefront };
        };
    } -> async ();

    type OldActor = {
        productUpdatedSubscribers : Map.Map<Principal, ProductUpdatedEventListener>;
        productDeletedSubscribers : Map.Map<Principal, ProductDeletedEventListener>;
        shopDetailsUpdatedSubscribers : Map.Map<Principal, ShopDetailsUpdatedEventListener>;
        orderUpdatedSubscribers : Map.Map<Principal, OrderUpdatedEventListener>;
    };
    type NewActor = {
        productUpdatedSubscribers : Map.Map<Principal, ()>;
        productDeletedSubscribers : Map.Map<Principal, ()>;
        shopDetailsUpdatedSubscribers : Map.Map<Principal, ()>;
        orderUpdatedSubscribers : Map.Map<Principal, ()>;
    };

    public func migration(_old : OldActor) : NewActor {
        {
            productUpdatedSubscribers = Map.new<Principal, ()>();
            productDeletedSubscribers = Map.new<Principal, ()>();
            shopDetailsUpdatedSubscribers = Map.new<Principal, ()>();
            orderUpdatedSubscribers = Map.new<Principal, ()>();
        };
    };
};
