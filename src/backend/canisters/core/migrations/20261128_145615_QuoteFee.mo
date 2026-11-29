import Map "mo:map/Map";
import CoreMap "mo:core/Map";
import Set "mo:core/Set";

/// BRE-15: a refund keeps a quote fee. Adds `shopCreationState.quoteFeeUsdCents`, at $1 (the
/// `DEFAULT_QUOTE_FEE_USD_CENTS` of this version), and gives every existing quote `fee = 0`: they
/// were quoted with no fee, so their refunds stay whole. The types are this version's
/// (`api/shop_creation`), copied here because a migration can't import them.
///
/// The marketplace history gains `#shopCreationQuoteFeeSet`. Its events sit in a mutable map, whose
/// value type must match exactly, so every event is copied into a map of the wider type (`api/history`).
module {
    type WasmName = { #shop; #vault };
    type Outcome = { #ok; #err : Text };

    type OldEventKind = {
        #shopCreated : { owner : Principal; quoteId : Nat };
        #shopRegistered : { owner : Principal };
        #shopUnregistered;
        #shopSlugChanged : { slug : Text };
        #vaultLinked : { vault : ?Principal };
        #upgraded : {
            canister : Principal;
            name : WasmName;
            version : Nat;
            outcome : Outcome;
        };
        #snapshotRestored : { canister : Principal; outcome : Outcome };
        #canisterStarted : { canister : Principal; outcome : Outcome };
        #canaryEligibilitySet : { eligible : Bool };
        #rolloutApproved : { name : WasmName; version : Nat };
        #initialVersionSet : { name : WasmName; version : Nat };
        #wasmYanked : { name : WasmName; version : Nat };
        #wasmUnyanked : { name : WasmName; version : Nat };
        #releasePublished : { name : WasmName; version : Nat };
        #handoverStarted : { controller : Principal };
        #handoverConfirmed;
        #handoverCancelled;
        #handedBack;
        #roleCreated : { roleId : Nat; name : Text; permissions : [Text] };
        #roleUpdated : { roleId : Nat; name : Text; permissions : [Text] };
        #roleDeleted : { roleId : Nat };
        #roleAssigned : { principal : Principal; roleId : Nat };
        #roleUnassigned : { principal : Principal; roleId : Nat };
        #shopCreationPriceSet : { usdCents : Nat };
        #shopCallFeesEnforcedSet : { enforced : Bool };
        #stuckQuoteReleased : { quoteId : Nat };
    };

    type EventKind = OldEventKind or {
        #shopCreationQuoteFeeSet : { usdCents : Nat };
    };

    type OldEvent = {
        seq : Nat;
        shop : ?Principal;
        at : Int;
        by : Principal;
        kind : OldEventKind;
    };

    type Event = {
        seq : Nat;
        shop : ?Principal;
        at : Int;
        by : Principal;
        kind : EventKind;
    };

    type OldHistory = {
        events : CoreMap.Map<Nat, OldEvent>;
        bySubject : Set.Set<(?Principal, Nat)>;
        var nextSeq : Nat;
    };

    type History = {
        events : CoreMap.Map<Nat, Event>;
        bySubject : Set.Set<(?Principal, Nat)>;
        var nextSeq : Nat;
    };

    type QuoteId = Nat;

    type QuoteStatus = {
        #Pending;
        #Paid;
        #Creating;
        #Created : Principal;
        #Refunding;
        #Refunded;
    };

    type OldQuote = {
        id : QuoteId;
        owner : Principal;
        name : Text;
        normalizedName : Text;
        slug : Text;
        description : Text;
        currency : { #ICP; #ckUSDC };
        amount : Nat;
        createdAt : Int;
        expiresAt : Int;
        status : QuoteStatus;
        lastError : ?Text;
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

    type OldShopCreationState = {
        quotes : Map.Map<QuoteId, OldQuote>;
        quotesByOwner : Map.Map<Principal, [QuoteId]>;
        reservedNames : Map.Map<Text, QuoteId>;
        reservedSlugs : CoreMap.Map<Text, QuoteId>;
        var nextQuoteId : QuoteId;
        var priceUsdCents : Nat;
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

    type OldActor = {
        shopCreationState : OldShopCreationState;
        marketplaceHistory : OldHistory;
    };
    type NewActor = {
        shopCreationState : ShopCreationState;
        marketplaceHistory : History;
    };

    public func migration(old : OldActor) : NewActor {
        let previous = old.shopCreationState;
        let quotes = Map.map<QuoteId, OldQuote, Quote>(
            previous.quotes,
            Map.nhash,
            func(_, quote) { { quote with fee = 0 } },
        );
        let history = old.marketplaceHistory;
        let events = CoreMap.map<Nat, OldEvent, Event>(history.events, func(_, event) { event });
        {
            marketplaceHistory = {
                events;
                bySubject = history.bySubject;
                var nextSeq = history.nextSeq;
            };
            shopCreationState = {
                quotes;
                quotesByOwner = previous.quotesByOwner;
                reservedNames = previous.reservedNames;
                reservedSlugs = previous.reservedSlugs;
                var nextQuoteId = previous.nextQuoteId;
                var priceUsdCents = previous.priceUsdCents;
                var quoteFeeUsdCents = 100;
            };
        };
    };
};
