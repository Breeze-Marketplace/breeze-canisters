import Map "mo:map/Map";
import CoreMap "mo:core/Map";

/// Raises the hosted shop price from $10 to $25 and the quote fee from $1 to $5 where each is still
/// the old default, so new installs match mainnet (set by `setShopCreationPrice` and
/// `setShopCreationQuoteFee` on 2026-12-01). A value a controller has set is kept. The types are this version's (`api/shop_creation`), copied here because a migration
/// can't import them.
module {
    type QuoteId = Nat;

    type QuoteStatus = {
        #Pending;
        #Paid;
        #Creating;
        #Created : Principal;
        #Refunding;
        #Refunded;
    };

    type Quote = {
        id : QuoteId;
        owner : Principal;
        name : Text;
        normalizedName : Text;
        slug : Text;
        description : Text;
        currency : { #ICP; #ckUSDC };
        amount : Nat;
        fee : Nat;
        createdAt : Int;
        expiresAt : Int;
        status : QuoteStatus;
        lastError : ?Text;
    };

    type ShopCreationState = {
        quotes : Map.Map<QuoteId, Quote>;
        quotesByOwner : Map.Map<Principal, [QuoteId]>;
        reservedNames : Map.Map<Text, QuoteId>;
        reservedSlugs : CoreMap.Map<Text, QuoteId>;
        var nextQuoteId : QuoteId;
        var priceUsdCents : Nat;
        var quoteFeeUsdCents : Nat;
    };

    type OldActor = { shopCreationState : ShopCreationState };
    type NewActor = { shopCreationState : ShopCreationState };

    let previousDefaultPriceUsdCents = 1_000;
    let defaultPriceUsdCents = 2_500;
    let previousDefaultQuoteFeeUsdCents = 100;
    let defaultQuoteFeeUsdCents = 500;

    public func migration(old : OldActor) : NewActor {
        let state = old.shopCreationState;
        if (state.priceUsdCents == previousDefaultPriceUsdCents) {
            state.priceUsdCents := defaultPriceUsdCents;
        };
        if (state.quoteFeeUsdCents == previousDefaultQuoteFeeUsdCents) {
            state.quoteFeeUsdCents := defaultQuoteFeeUsdCents;
        };
        { shopCreationState = state };
    };
};
