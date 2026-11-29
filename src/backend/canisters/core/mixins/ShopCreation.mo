import Nat "mo:core/Nat";
import Principal "mo:core/Principal";
import { type Result } "mo:core/Result";
import Time "mo:core/Time";
import Map "mo:map/Map";

import XRC "canister:xrc";

import ExchangeRates "../../../lib/ExchangeRates";
import Pagination "../../../lib/Pagination";
import AdminAPI "../api/admin";
import PlatformPermissions "../../../lib/PlatformPermissions";
import ShopAPI "../api/shop";
import ShopCreationAPI "../api/shop_creation";
import Slug "../api/shop/slug";
import Types "../types";
import AlertsAPI "../api/alerts";
import HistoryAPI "../api/history";

/// Paid shop creation: price, quotes, refunds and claiming a paid quote.
mixin (
    shopCreationApi : ShopCreationAPI.API,
    adminApi : AdminAPI.API,
    shopCreationState : ShopCreationAPI.State,
    exchangeRates : ExchangeRates.State,
    userRegistry : Map.Map<Principal, Types.UserRegistryItem>,
    createShopForQuote : (ShopCreationAPI.Quote) -> async Result<Principal, Text>,
    history : HistoryAPI.State,
    // Records a platform alert and pushes it to staff who asked (BRE-211).
    recordAlert : <system>(AlertsAPI.AlertKind) -> (),
) {
    /// The price and the quote fee in `currency`'s ledger units, both at the same exchange rate.
    func shopCreationPriceIn(currency : ShopCreationAPI.QuoteCurrency, maxRateAge : Time.Time) : async* Result<{ price : Nat; quoteFee : Nat }, Text> {
        let usdCents = shopCreationState.priceUsdCents;
        let quoteFeeUsdCents = ShopCreationAPI.quoteFeeUsdCents(shopCreationState);
        switch (currency) {
            case (#ckUSDC) {
                #ok({
                    price = ShopCreationAPI.usdCentsToCkusdc(usdCents);
                    quoteFee = ShopCreationAPI.usdCentsToCkusdc(quoteFeeUsdCents);
                });
            };
            case (#ICP) {
                if (usdCents == 0) { return #ok({ price = 0; quoteFee = 0 }) };
                switch (await* ExchangeRates.fetchWithin(exchangeRates, XRC, { class_ = #FiatCurrency; symbol = "USD" }, { class_ = #Cryptocurrency; symbol = "ICP" }, maxRateAge)) {
                    case (#ok(entry)) {
                        let { rate; metadata } = entry.xrcResponse;
                        #ok({
                            price = ShopCreationAPI.usdCentsToE8s(usdCents, rate, metadata.decimals);
                            quoteFee = ShopCreationAPI.usdCentsToE8s(quoteFeeUsdCents, rate, metadata.decimals);
                        });
                    };
                    case (#err(#InsufficientCycles)) {
                        #err("Insufficient cycles to fetch the ICP exchange rate");
                    };
                    case (#err(#XRCError(e))) {
                        #err("Failed to fetch the ICP exchange rate: " # debug_show (e));
                    };
                };
            };
        };
    };

    type GetShopCreationPriceResult = Result<Types.ShopCreationPrice, Text>;

    /// The current price of a hosted shop, in USD and in each accepted currency. Open to any caller
    /// with no limit of its own: the ICP price reads the fixed USD/ICP pair through the exchange-rate
    /// cache (BRE-63), so core makes at most one XRC call per 30 min, or one a minute while XRC
    /// fails, however often this is called (BRE-120).
    public shared func getShopCreationPrice() : async GetShopCreationPriceResult {
        let icpE8s = switch (await* shopCreationPriceIn(#ICP, ExchangeRates.CACHE_TTL)) {
            case (#ok({ price })) { price };
            case (#err(msg)) { return #err(msg) };
        };
        #ok({
            usdCents = shopCreationState.priceUsdCents;
            quoteFeeUsdCents = ShopCreationAPI.quoteFeeUsdCents(shopCreationState);
            icpE8s;
            ckusdc = ShopCreationAPI.usdCentsToCkusdc(shopCreationState.priceUsdCents);
        });
    };

    type SetShopCreationPriceResult = Result<(), { #Unauthorized }>;

    /// Sets the hosted shop price in US cents. 0 makes shop creation free. Controllers only.
    public shared ({ caller }) func setShopCreationPrice(usdCents : Nat) : async SetShopCreationPriceResult {
        if (not Principal.isController(caller)) {
            return #err(#Unauthorized);
        };
        shopCreationState.priceUsdCents := usdCents;
        ignore HistoryAPI.record(history, caller, null, #shopCreationPriceSet({ usdCents }));
        #ok;
    };

    type SetShopCreationQuoteFeeResult = Result<(), { #Unauthorized }>;

    /// Sets the quote fee in US cents: the part of the price a refund keeps, so that paying for a
    /// shop name and then taking the money back costs something (BRE-15). It is part of the price,
    /// not added to it, and is capped at the price. Applies to quotes made from now on. Controllers only.
    public shared ({ caller }) func setShopCreationQuoteFee(usdCents : Nat) : async SetShopCreationQuoteFeeResult {
        if (not Principal.isController(caller)) {
            return #err(#Unauthorized);
        };
        shopCreationState.quoteFeeUsdCents := usdCents;
        ignore HistoryAPI.record(history, caller, null, #shopCreationQuoteFeeSet({ usdCents }));
        #ok;
    };

    /// A free slug for a shop called `name`, for the create-shop form to suggest (BRE-71). Not
    /// reserved: `createShopQuote` reserves it.
    public query ({ caller }) func suggestShopSlug(name : Text) : async Text {
        Slug.unique(Slug.fromName(name), func s = not ShopCreationAPI.slugUnavailable(shopCreationApi, s, caller));
    };

    type CheckShopSlugResult = Result<(), Types.CheckShopSlugError>;

    /// Whether `slug` is valid and free for a new shop of the caller's.
    public query ({ caller }) func checkShopSlug(slug : Text) : async CheckShopSlugResult {
        switch (Slug.validate(slug)) {
            case (#err(msg)) { return #err(#InvalidSlug(msg)) };
            case (#ok) {};
        };
        if (ShopCreationAPI.slugUnavailable(shopCreationApi, slug, caller)) {
            return #err(#SlugTaken);
        };
        #ok;
    };

    type CreateShopQuoteResult = Result<ShopCreationAPI.QuoteView, Types.CreateShopQuoteError>;

    /// Quotes a hosted shop: locks the price in `currency` for 30 minutes for a shop name and URL slug
    /// (`req.slug`, or one made from the name) nobody else holds, and returns the account to pay. Pay
    /// the quoted amount there, then call `createShop` with the quote ID. The quote doesn't hold the
    /// name or slug until `createShop`: whoever claims a paid quote first gets them (BRE-15).
    public shared ({ caller }) func createShopQuote(req : Types.CreateShopQuoteRequest) : async CreateShopQuoteResult {
        if (caller.isAnonymous()) {
            return #err(#Unauthenticated);
        };

        if (not Map.has(userRegistry, Map.phash, caller)) {
            return #err(#Unauthorized);
        };

        let normalizedName = ShopAPI.normalizeShopName(req.name);
        // Check before the exchange-rate call, then again after it (createQuote) in case the name went meanwhile.
        if (ShopCreationAPI.nameUnavailable(shopCreationApi, normalizedName, caller)) {
            return #err(#ShopNameConflict);
        };
        let slug = switch (req.slug) {
            case (?s) {
                switch (Slug.validate(s)) {
                    case (#err(msg)) { return #err(#InvalidSlug(msg)) };
                    case (#ok) {};
                };
                if (ShopCreationAPI.slugUnavailable(shopCreationApi, s, caller)) {
                    return #err(#ShopSlugConflict);
                };
                s;
            };
            case null {
                Slug.unique(Slug.fromName(req.name), func s = not ShopCreationAPI.slugUnavailable(shopCreationApi, s, caller));
            };
        };

        let { price; quoteFee } = switch (await* shopCreationPriceIn(req.currency, ExchangeRates.QUOTE_MAX_AGE)) {
            case (#ok(amounts)) { amounts };
            case (#err(msg)) { return #err(#PriceUnavailable(msg)) };
        };

        ShopCreationAPI.createQuote(
            shopCreationApi,
            caller,
            {
                name = req.name;
                description = req.description;
                normalizedName;
                slug;
                currency = req.currency;
                amount = price;
                fee = quoteFee;
            },
        );
    };

    /// The caller's quote with ID `quoteId`, including its status and where to pay it.
    public query ({ caller }) func getShopCreationQuote(quoteId : ShopCreationAPI.QuoteId) : async ?ShopCreationAPI.QuoteView {
        ShopCreationAPI.getQuote(shopCreationApi, caller, quoteId);
    };

    type QuotePage = Pagination.Page<ShopCreationAPI.QuoteView, ShopCreationAPI.QuoteId>;

    /// The caller's shop creation quotes, newest first, a page at a time.
    public query ({ caller }) func listShopCreationQuotes(after : ?ShopCreationAPI.QuoteId, limit : ?Nat) : async QuotePage {
        Pagination.page(ShopCreationAPI.listQuotes(shopCreationApi, caller), func(q : ShopCreationAPI.QuoteView) : ShopCreationAPI.QuoteId = q.id, Pagination.descending(Nat.compare), after, limit);
    };

    type RefundShopCreationQuoteResult = Result<Nat, ShopCreationAPI.RefundError>;

    /// Refunds an unclaimed quote's deposit, less the ledger fee and the quote fee, and closes the
    /// quote. The quote fee is refunded too when someone else's shop or claimed quote took the name
    /// or slug, or core failed to create the shop (`#Paid`). Sends it to
    /// `to`, or to the caller's own account (`owner = caller`, no subaccount) when `to` is null:
    /// core never keeps a refund on the caller's behalf (BRE-83).
    public shared ({ caller }) func refundShopCreationQuote(quoteId : ShopCreationAPI.QuoteId, to : ?ShopCreationAPI.Account) : async RefundShopCreationQuoteResult {
        let destination = to ?? ({ owner = caller; subaccount = null });
        await ShopCreationAPI.refund(shopCreationApi, caller, quoteId, destination);
    };

    /// Creates the Shop canister for a paid quote (see `createShopQuote`) and registers it in the
    /// marketplace. If creation fails the quote stays paid: call again to retry, or refund it.
    public shared ({ caller }) func createShop(quoteId : ShopCreationAPI.QuoteId) : async Types.CreateShopResponse {
        if (caller.isAnonymous()) {
            return #err(#Unauthenticated);
        };
        let result = await ShopCreationAPI.claim(shopCreationApi, caller, quoteId, createShopForQuote);
        switch (result) {
            case (#err(#CreationFailed(error))) {
                recordAlert<system>(#shopCreationFailed({ quoteId; owner = caller; error = AlertsAPI.clip(error) }));
            };
            case _ {};
        };
        result;
    };

    type ListStuckShopCreationQuotesResult = Result<[ShopCreationAPI.QuoteView], { #Unauthorized }>;

    /// Quotes left `#Creating` or `#Refunding` by a claim or refund that no longer runs (BRE-68).
    /// Release each with `releaseStuckShopCreationQuote`. Needs `ShopCreation.Manage`.
    public query ({ caller }) func listStuckShopCreationQuotes() : async ListStuckShopCreationQuotesResult {
        if (not AdminAPI.has(adminApi, caller, PlatformPermissions.shopCreationManage)) {
            return #err(#Unauthorized);
        };
        #ok(ShopCreationAPI.listStuck(shopCreationApi));
    };

    type ReleaseStuckShopCreationQuoteResult = Result<ShopCreationAPI.QuoteStatus, ShopCreationAPI.ReleaseError or { #Unauthorized }>;

    /// Unlocks a stuck quote so its owner can claim or refund it again. Returns its new status:
    /// `#Created` if its shop is registered, otherwise `#Paid` if its deposit covers the price, or
    /// `#Pending`. Refuses a quote whose claim or refund is still running. Needs `ShopCreation.Manage`.
    public shared ({ caller }) func releaseStuckShopCreationQuote(quoteId : ShopCreationAPI.QuoteId) : async ReleaseStuckShopCreationQuoteResult {
        if (not AdminAPI.has(adminApi, caller, PlatformPermissions.shopCreationManage)) {
            return #err(#Unauthorized);
        };
        let result = await ShopCreationAPI.releaseStuck(shopCreationApi, quoteId);
        switch (result) {
            case (#ok(_)) ignore HistoryAPI.record(history, caller, null, #stuckQuoteReleased({ quoteId }));
            case (#err(_)) {};
        };
        result;
    };
};
