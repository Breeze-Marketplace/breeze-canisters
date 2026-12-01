import { expect; suite; test } "mo:test";
import CoreMap "mo:core/Map";
import Principal "mo:core/Principal";
import Runtime "mo:core/Runtime";
import Map "mo:map/Map";

import Migration "../migrations/20261201_115558_ShopPrice";

type Quote = {
    id : Nat;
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
    status : {
        #Pending;
        #Paid;
        #Creating;
        #Created : Principal;
        #Refunding;
        #Refunded;
    };
    lastError : ?Text;
};

let merchant = Principal.fromText("rdmx6-jaaaa-aaaaa-aaadq-cai");

// Quotes made at the old $10 / $1 defaults, in ICP and ckUSDC, and one made before the quote fee.
let existingQuotes : [(Nat, { #ICP; #ckUSDC }, Nat, Nat)] = [
    (0, #ICP, 2_500_000_000, 250_000_000),
    (1, #ckUSDC, 10_000_000, 1_000_000),
    (2, #ckUSDC, 10_000_000, 0),
];

func stateWith(priceUsdCents : Nat, quoteFeeUsdCents : Nat) : {
    shopCreationState : {
        quotes : Map.Map<Nat, Quote>;
        quotesByOwner : Map.Map<Principal, [Nat]>;
        reservedNames : Map.Map<Text, Nat>;
        reservedSlugs : CoreMap.Map<Text, Nat>;
        var nextQuoteId : Nat;
        var priceUsdCents : Nat;
        var quoteFeeUsdCents : Nat;
    };
} {
    let quotes = Map.new<Nat, Quote>();
    for ((id, currency, amount, fee) in existingQuotes.values()) {
        Map.set(
            quotes,
            Map.nhash,
            id,
            {
                id;
                owner = merchant;
                name = "Shop " # debug_show id;
                normalizedName = "shop " # debug_show id;
                slug = "shop-" # debug_show id;
                description = "";
                currency;
                amount;
                fee;
                createdAt = 0;
                expiresAt = 1_000;
                status = #Pending;
                lastError = null;
            },
        );
    };
    {
        shopCreationState = {
            quotes;
            quotesByOwner = Map.new();
            reservedNames = Map.new();
            reservedSlugs = CoreMap.empty();
            var nextQuoteId = existingQuotes.size();
            var priceUsdCents;
            var quoteFeeUsdCents;
        };
    };
};

func expectPricing(priceUsdCents : Nat, quoteFeeUsdCents : Nat, expectedPrice : Nat, expectedFee : Nat) {
    let upgraded = Migration.migration(stateWith(priceUsdCents, quoteFeeUsdCents)).shopCreationState;
    expect.nat(upgraded.priceUsdCents).equal(expectedPrice);
    expect.nat(upgraded.quoteFeeUsdCents).equal(expectedFee);
    expectQuotesUnchanged(upgraded.quotes);
    expect.nat(upgraded.nextQuoteId).equal(existingQuotes.size());
};

func expectQuotesUnchanged(quotes : Map.Map<Nat, Quote>) {
    expect.nat(Map.size(quotes)).equal(existingQuotes.size());
    for ((id, _, amount, fee) in existingQuotes.values()) {
        let ?quote = Map.get(quotes, Map.nhash, id) else Runtime.trap("quote " # debug_show id # " missing");
        expect.nat(quote.amount).equal(amount);
        expect.nat(quote.fee).equal(fee);
    };
};

suite(
    "Shop price migration (BRE-241)",
    func() {
        test(
            "raises the old $10 / $1 defaults to $25 / $5",
            func() { expectPricing(1_000, 100, 2_500, 500) },
        );

        test(
            "keeps a custom price and still raises a default fee",
            func() { expectPricing(1_500, 100, 1_500, 500) },
        );

        test(
            "keeps a custom fee and still raises a default price",
            func() { expectPricing(1_000, 300, 2_500, 300) },
        );

        test(
            "keeps a custom price and fee",
            func() { expectPricing(4_000, 0, 4_000, 0) },
        );

        test(
            "leaves the already-current $25 / $5 alone",
            func() { expectPricing(2_500, 500, 2_500, 500) },
        );
    },
);
