import { expect } "mo:test";
import { suite; test } "mo:test/async";

import Blob "mo:core/Blob";
import Error "mo:core/Error";
import List "mo:core/List";
import Nat "mo:core/Nat";
import Principal "mo:core/Principal";
import { type Result } "mo:core/Result";
import Runtime "mo:core/Runtime";
import Time "mo:core/Time";
import Map "mo:map/Map";

import MockLogger "../../../../../lib/Logger/mock";
import TimeUtil "../../../../../lib/Time";

import ShopCreationAPI "../lib";
import { mockLedgers; type MockLedgerState } "../mock";

let core = Principal.fromText("uxrrr-q7777-77774-qaaaq-cai");
let alice = Principal.fromText("vg3po-ix777-77774-qaafa-cai");
let bob = Principal.fromText("ryjl3-tyaaa-aaaaa-aaaba-cai");
let shopId = Principal.fromText("uf6dk-hyaaa-aaaaq-qaaaq-cai");
let logger = MockLogger.bind(MockLogger.new(core));

let FEE = 10_000;
let PRICE = 5_000_000;
let QUOTE_FEE = 200_000;

type Setup = {
    api : ShopCreationAPI.API;
    ledger : MockLedgerState;
    clock : { var now : Time.Time };
};

func setup(balance : Nat, takenNames : [Text]) : Setup {
    let mocked = mockLedgers(balance, FEE);
    let clock = { var now : Time.Time = 1_000_000_000_000 };
    let api = ShopCreationAPI.API({
        state = ShopCreationAPI.newState();
        self = core;
        ledgers = mocked.ledgers;
        shopNameTaken = func(name : Text) : Bool {
            for (taken in takenNames.vals()) { if (taken == name) return true };
            false;
        };
        shopSlugTaken = func(_ : Text) : Bool { false };
        shopSlugOwnedBy = func(_ : Text, _ : Principal) : Bool { false };
        findShop = func(_ : Text, _ : Principal) : ?Principal { null };
        now = func() : Time.Time { clock.now };
        logger;
    });
    { api; ledger = mocked.state; clock };
};

/// Like `setup`, with a ledger whose `balanceOf` first runs `duringBalanceCheck`, so a test can act
/// while a claim waits for the deposit balance.
func setupWithBalanceProbe(balance : Nat) : Setup and {
    probe : { var duringBalanceCheck : () -> async () };
} {
    let mocked = mockLedgers(balance, FEE);
    let clock = { var now : Time.Time = 1_000_000_000_000 };
    let probe = {
        var duringBalanceCheck : () -> async () = func() : async () {};
    };
    let api = ShopCreationAPI.API({
        state = ShopCreationAPI.newState();
        self = core;
        ledgers = {
            mocked.ledgers with balanceOf = func(currency : ShopCreationAPI.QuoteCurrency, account : ShopCreationAPI.Account) : async Nat {
                let runProbe = probe.duringBalanceCheck;
                probe.duringBalanceCheck := func() : async () {};
                await runProbe();
                await mocked.ledgers.balanceOf(currency, account);
            }
        };
        shopNameTaken = func(_ : Text) : Bool { false };
        shopSlugTaken = func(_ : Text) : Bool { false };
        shopSlugOwnedBy = func(_ : Text, _ : Principal) : Bool { false };
        findShop = func(_ : Text, _ : Principal) : ?Principal { null };
        now = func() : Time.Time { clock.now };
        logger;
    });
    { api; ledger = mocked.state; clock; probe };
};

/// Like `setup`, with one registered shop whose name and slug a test can hand to a user after a
/// quote for them was made, as a shop owner renaming their shop or changing its slug would.
func setupWithShopRegistry(balance : Nat) : Setup and {
    registry : {
        var nameOwner : ?(Text, Principal);
        var slugOwner : ?(Text, Principal);
    };
} {
    let mocked = mockLedgers(balance, FEE);
    let clock = { var now : Time.Time = 1_000_000_000_000 };
    let registry : {
        var nameOwner : ?(Text, Principal);
        var slugOwner : ?(Text, Principal);
    } = {
        var nameOwner = null;
        var slugOwner = null;
    };
    let api = ShopCreationAPI.API({
        state = ShopCreationAPI.newState();
        self = core;
        ledgers = mocked.ledgers;
        shopNameTaken = func(name : Text) : Bool {
            switch (registry.nameOwner) {
                case (?(taken, _)) { taken == name };
                case (null) { false };
            };
        };
        shopSlugTaken = func(slug : Text) : Bool {
            switch (registry.slugOwner) {
                case (?(taken, _)) { taken == slug };
                case (null) { false };
            };
        };
        shopSlugOwnedBy = func(slug : Text, owner : Principal) : Bool {
            registry.slugOwner == ?(slug, owner);
        };
        findShop = func(name : Text, owner : Principal) : ?Principal {
            if (registry.nameOwner == ?(name, owner)) { ?shopId } else { null };
        };
        now = func() : Time.Time { clock.now };
        logger;
    });
    { api; ledger = mocked.state; clock; registry };
};

func request(name : Text, amount : Nat) : ShopCreationAPI.CreateQuoteRequest {
    {
        name;
        description = "";
        normalizedName = name;
        slug = name;
        currency = #ICP;
        amount;
        fee = Nat.min(QUOTE_FEE, amount);
    };
};

func quoteId(api : ShopCreationAPI.API, caller : Principal, req : ShopCreationAPI.CreateQuoteRequest) : Nat {
    switch (ShopCreationAPI.createQuote(api, caller, req)) {
        case (#ok(view)) { view.id };
        case (#err(e)) { Runtime.trap("createQuote failed: " # debug_show (e)) };
    };
};

func createsShop(_ : ShopCreationAPI.Quote) : async Result<Principal, Text> {
    #ok(shopId);
};

func failsToCreate(_ : ShopCreationAPI.Quote) : async Result<Principal, Text> {
    #err("out of cycles");
};

func status(api : ShopCreationAPI.API, caller : Principal, id : Nat) : ShopCreationAPI.QuoteStatus {
    switch (ShopCreationAPI.getQuote(api, caller, id)) {
        case (?view) { view.status };
        case (null) { Runtime.trap("quote not found") };
    };
};

suite(
    "ShopCreationAPI",
    func() : async () {
        await test(
            "usdCentsToE8s rounds up",
            func() : async () {
                // 0.25 ICP per USD with 9 rate decimals: $10 -> 2.5 ICP.
                expect.nat(ShopCreationAPI.usdCentsToE8s(1_000, 250_000_000, 9)).equal(250_000_000);
                // 1/3 ICP per USD: $1 -> 0.33333334 ICP.
                expect.nat(ShopCreationAPI.usdCentsToE8s(100, 333_333_333, 9)).equal(33_333_334);
                expect.nat(ShopCreationAPI.usdCentsToCkusdc(1_000)).equal(10_000_000);
            },
        );

        await test(
            "deposit subaccounts are distinct and tagged",
            func() : async () {
                let a = Blob.toArray(ShopCreationAPI.depositSubaccount(1));
                let b = Blob.toArray(ShopCreationAPI.depositSubaccount(256));
                expect.nat(a.size()).equal(32);
                expect.nat8(a[0]).equal(0x53);
                expect.nat8(a[9]).equal(1);
                expect.nat8(b[8]).equal(1);
                expect.nat8(b[9]).equal(0);
            },
        );

        await suite(
            "createQuote",
            func() : async () {
                await test(
                    "rejects a name a shop already uses",
                    func() : async () {
                        let { api } = setup(0, ["taken"]);
                        expect.bool(ShopCreationAPI.createQuote(api, alice, request("taken", PRICE)) == #err(#ShopNameConflict)).isTrue();
                    },
                );

                await test(
                    "an unpaid quote doesn't hold its name (BRE-15)",
                    func() : async () {
                        let { api } = setup(0, []);
                        ignore quoteId(api, alice, request("shop", PRICE));
                        expect.bool(ShopCreationAPI.nameUnavailable(api, "shop", bob)).isFalse();
                        ignore quoteId(api, bob, request("shop", PRICE));
                    },
                );

                await test(
                    "a claimed quote holds its name and slug against other users",
                    func() : async () {
                        let { api } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        ignore await ShopCreationAPI.claim(api, alice, id, failsToCreate);
                        expect.bool(ShopCreationAPI.createQuote(api, bob, request("shop", PRICE)) == #err(#ShopNameConflict)).isTrue();
                        expect.bool(ShopCreationAPI.slugReserved(api.state, "shop")).isTrue();
                        // The same user may quote the name again (e.g. in another currency).
                        ignore quoteId(api, alice, request("shop", PRICE));
                    },
                );

                await test(
                    "a free quote holds its name straight away",
                    func() : async () {
                        let { api } = setup(0, []);
                        ignore quoteId(api, alice, request("free", 0));
                        expect.bool(ShopCreationAPI.nameUnavailable(api, "free", bob)).isTrue();
                    },
                );

                await test(
                    "caps the quote fee at the price",
                    func() : async () {
                        let { api } = setup(0, []);
                        let #ok(view) = ShopCreationAPI.createQuote(api, alice, { request("cheap", 50) with fee = 100 }) else Runtime.trap("createQuote failed");
                        expect.nat(view.fee).equal(50);
                    },
                );

                await test(
                    "caps open unpaid quotes per user",
                    func() : async () {
                        let { api } = setup(0, []);
                        ignore quoteId(api, alice, request("a", PRICE));
                        ignore quoteId(api, alice, request("b", PRICE));
                        ignore quoteId(api, alice, request("c", PRICE));
                        expect.bool(ShopCreationAPI.createQuote(api, alice, request("d", PRICE)) == #err(#TooManyOpenQuotes)).isTrue();
                    },
                );

                await test(
                    "a free quote starts out paid",
                    func() : async () {
                        let { api } = setup(0, []);
                        let id = quoteId(api, alice, request("free", 0));
                        expect.bool(status(api, alice, id) == #Paid).isTrue();
                    },
                );

                await test(
                    "quotes are private to their owner",
                    func() : async () {
                        let { api } = setup(0, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        expect.bool(ShopCreationAPI.getQuote(api, bob, id) == null).isTrue();
                        expect.nat(ShopCreationAPI.listQuotes(api, bob).size()).equal(0);
                        expect.nat(ShopCreationAPI.listQuotes(api, alice).size()).equal(1);
                    },
                );
            },
        );

        await suite(
            "claim",
            func() : async () {
                await test(
                    "refuses an underpaid quote and keeps it pending",
                    func() : async () {
                        let { api } = setup(PRICE - 1, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        let res = await ShopCreationAPI.claim(api, alice, id, createsShop);
                        expect.bool(res == #err(#NotPaid({ required = PRICE; received = PRICE - 1 }))).isTrue();
                        expect.bool(status(api, alice, id) == #Pending).isTrue();
                    },
                );

                await test(
                    "creates the shop, sweeps the deposit to core and is idempotent",
                    func() : async () {
                        let { api; ledger } = setup(PRICE + 500, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        expect.bool((await ShopCreationAPI.claim(api, alice, id, createsShop)) == #ok(shopId)).isTrue();
                        expect.bool(status(api, alice, id) == #Created(shopId)).isTrue();

                        expect.nat(List.size(ledger.transfers)).equal(1);
                        let ?sweep = List.get(ledger.transfers, 0) else Runtime.trap("no sweep");
                        expect.nat(sweep.amount).equal(PRICE + 500 - FEE);
                        expect.principal(sweep.to.owner).equal(core);
                        expect.bool(sweep.to.subaccount == null).isTrue();

                        // A second claim returns the same shop without creating another one.
                        expect.bool((await ShopCreationAPI.claim(api, alice, id, failsToCreate)) == #ok(shopId)).isTrue();
                        // The name now belongs to the shop registry, not the quote.
                        expect.bool(ShopCreationAPI.nameUnavailable(api, "shop", bob)).isFalse();
                    },
                );

                await test(
                    "a failed creation leaves the quote paid and retryable without paying again",
                    func() : async () {
                        let { api; ledger } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        expect.bool((await ShopCreationAPI.claim(api, alice, id, failsToCreate)) == #err(#CreationFailed("out of cycles"))).isTrue();
                        expect.bool(status(api, alice, id) == #Paid).isTrue();
                        // The name stays reserved for alice.
                        expect.bool(ShopCreationAPI.nameUnavailable(api, "shop", bob)).isTrue();

                        ledger.balance := 0; // a paid quote doesn't look at the balance again
                        expect.bool((await ShopCreationAPI.claim(api, alice, id, createsShop)) == #ok(shopId)).isTrue();
                    },
                );

                await test(
                    "a rejected call during creation also leaves the quote paid",
                    func() : async () {
                        let { api } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        let res = await ShopCreationAPI.claim(
                            api,
                            alice,
                            id,
                            func(_ : ShopCreationAPI.Quote) : async Result<Principal, Text> {
                                throw Error.reject("install_code failed");
                            },
                        );
                        switch (res) {
                            case (#err(#CreationFailed(_))) {};
                            case (_) {
                                Runtime.trap("expected #CreationFailed, got " # debug_show (res));
                            };
                        };
                        expect.bool(status(api, alice, id) == #Paid).isTrue();
                    },
                );

                await test(
                    "rejects a concurrent claim while one is running",
                    func() : async () {
                        let { api } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        var nested : ?Result<Principal, ShopCreationAPI.ClaimError> = null;
                        let res = await ShopCreationAPI.claim(
                            api,
                            alice,
                            id,
                            func(_ : ShopCreationAPI.Quote) : async Result<Principal, Text> {
                                nested := ?(await ShopCreationAPI.claim(api, alice, id, createsShop));
                                #ok(shopId);
                            },
                        );
                        expect.bool(res == #ok(shopId)).isTrue();
                        expect.bool(nested == ?#err(#InProgress)).isTrue();
                    },
                );

                await test(
                    "only the owner can claim",
                    func() : async () {
                        let { api } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        expect.bool((await ShopCreationAPI.claim(api, bob, id, createsShop)) == #err(#NotFound)).isTrue();
                    },
                );

                await test(
                    "honors a late payment within the grace period, not after",
                    func() : async () {
                        let { api; clock } = setup(PRICE, []);
                        let late = quoteId(api, alice, request("late", PRICE));
                        let tooLate = quoteId(api, alice, request("toolate", PRICE));

                        clock.now += TimeUtil.fromHours(ShopCreationAPI.CLAIM_GRACE_HOURS);
                        expect.bool((await ShopCreationAPI.claim(api, alice, late, createsShop)) == #ok(shopId)).isTrue();

                        clock.now += TimeUtil.fromMinutes(ShopCreationAPI.QUOTE_TTL_MINUTES + 1);
                        expect.bool((await ShopCreationAPI.claim(api, alice, tooLate, createsShop)) == #err(#Expired)).isTrue();
                    },
                );

                await test(
                    "fails when someone else claimed the name first",
                    func() : async () {
                        let { api } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        let bobsQuote = quoteId(api, bob, request("shop", PRICE));
                        ignore await ShopCreationAPI.claim(api, bob, bobsQuote, failsToCreate);
                        expect.bool((await ShopCreationAPI.claim(api, alice, id, createsShop)) == #err(#ShopNameConflict)).isTrue();
                    },
                );

                await test(
                    "an unfunded claim holds nothing while it checks the deposit",
                    func() : async () {
                        let { api; probe } = setupWithBalanceProbe(PRICE - 1);
                        let alicesQuote = quoteId(api, alice, request("shop", PRICE));
                        let bobsQuote = quoteId(api, bob, request("shop", PRICE));
                        var heldForBob = true;
                        var feeAliceKeeps = 0;
                        probe.duringBalanceCheck := func() : async () {
                            heldForBob := ShopCreationAPI.nameUnavailable(api, "shop", alice) or ShopCreationAPI.slugUnavailable(api, "shop", alice);
                            switch (Map.get(api.state.quotes, Map.nhash, alicesQuote)) {
                                case (?quote) {
                                    feeAliceKeeps := ShopCreationAPI.feeKeptOnRefund(api, quote);
                                };
                                case (null) {};
                            };
                        };
                        expect.bool((await ShopCreationAPI.claim(api, bob, bobsQuote, createsShop)) == #err(#NotPaid({ required = PRICE; received = PRICE - 1 }))).isTrue();
                        expect.bool(heldForBob).isFalse();
                        expect.nat(feeAliceKeeps).equal(QUOTE_FEE);
                    },
                );

                await test(
                    "a refund doesn't hand the name to a quote whose claim is still checking its deposit",
                    func() : async () {
                        let { api; ledger; probe } = setupWithBalanceProbe(PRICE);
                        let paid = quoteId(api, alice, request("shop", PRICE));
                        let unpaid = quoteId(api, alice, request("shop", PRICE));
                        let bobsQuote = quoteId(api, bob, request("shop", PRICE));
                        ignore await ShopCreationAPI.claim(api, alice, paid, failsToCreate);
                        ledger.balance := PRICE - 1;
                        var heldForAlice = true;
                        var feeBobKeeps = 0;
                        probe.duringBalanceCheck := func() : async () {
                            ignore await ShopCreationAPI.refund(api, alice, paid, { owner = alice; subaccount = null });
                            heldForAlice := ShopCreationAPI.nameUnavailable(api, "shop", bob) or ShopCreationAPI.slugUnavailable(api, "shop", bob);
                            switch (Map.get(api.state.quotes, Map.nhash, bobsQuote)) {
                                case (?quote) {
                                    feeBobKeeps := ShopCreationAPI.feeKeptOnRefund(api, quote);
                                };
                                case (null) {};
                            };
                        };
                        ignore await ShopCreationAPI.claim(api, alice, unpaid, createsShop);
                        expect.bool(status(api, alice, paid) == #Refunded).isTrue();
                        expect.bool(heldForAlice).isFalse();
                        expect.nat(feeBobKeeps).equal(QUOTE_FEE);
                    },
                );

                await test(
                    "a refund doesn't hand the name to an unpaid quote that is being refunded",
                    func() : async () {
                        let { api; probe } = setupWithBalanceProbe(PRICE);
                        let paid = quoteId(api, alice, request("shop", PRICE));
                        let unpaid = quoteId(api, alice, request("shop", PRICE));
                        let bobsQuote = quoteId(api, bob, request("shop", PRICE));
                        ignore await ShopCreationAPI.claim(api, alice, paid, failsToCreate);
                        let refundTo = { owner = alice; subaccount = null };
                        var heldForAlice = true;
                        var feeBobKeeps = 0;
                        probe.duringBalanceCheck := func() : async () {
                            ignore await ShopCreationAPI.refund(api, alice, paid, refundTo);
                            heldForAlice := ShopCreationAPI.nameUnavailable(api, "shop", bob) or ShopCreationAPI.slugUnavailable(api, "shop", bob);
                            switch (Map.get(api.state.quotes, Map.nhash, bobsQuote)) {
                                case (?quote) {
                                    feeBobKeeps := ShopCreationAPI.feeKeptOnRefund(api, quote);
                                };
                                case (null) {};
                            };
                        };
                        ignore await ShopCreationAPI.refund(api, alice, unpaid, refundTo);
                        expect.bool(status(api, alice, paid) == #Refunded).isTrue();
                        expect.bool(heldForAlice).isFalse();
                        expect.nat(feeBobKeeps).equal(QUOTE_FEE);
                    },
                );

                await test(
                    "a second quote's failed claim leaves the first one holding the name",
                    func() : async () {
                        let { api; ledger } = setup(PRICE, []);
                        let first = quoteId(api, alice, request("shop", PRICE));
                        let second = quoteId(api, alice, request("shop", PRICE));
                        ignore await ShopCreationAPI.claim(api, alice, first, failsToCreate);
                        ledger.balance := PRICE - 1;
                        ignore await ShopCreationAPI.claim(api, alice, second, createsShop);
                        expect.bool(ShopCreationAPI.nameUnavailable(api, "shop", bob)).isTrue();
                        expect.bool(ShopCreationAPI.slugUnavailable(api, "shop", bob)).isTrue();
                    },
                );

                await test(
                    "refunding one of two claimed quotes leaves the other holding the name",
                    func() : async () {
                        let { api } = setup(PRICE, []);
                        let first = quoteId(api, alice, request("shop", PRICE));
                        let second = quoteId(api, alice, request("shop", PRICE));
                        ignore await ShopCreationAPI.claim(api, alice, first, failsToCreate);
                        ignore await ShopCreationAPI.claim(api, alice, second, failsToCreate);
                        expect.bool(status(api, alice, second) == #Paid).isTrue();
                        ignore await ShopCreationAPI.refund(api, alice, first, { owner = alice; subaccount = null });
                        expect.bool(status(api, alice, first) == #Refunded).isTrue();
                        expect.bool(ShopCreationAPI.nameUnavailable(api, "shop", bob)).isTrue();
                        expect.bool(ShopCreationAPI.slugUnavailable(api, "shop", bob)).isTrue();
                    },
                );
            },
        );

        await suite(
            "refund",
            func() : async () {
                let refundTo = { owner = alice; subaccount = null };

                await test(
                    "keeps the quote fee, moves it to core and returns the rest (BRE-15)",
                    func() : async () {
                        let { api; ledger } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #ok(PRICE - QUOTE_FEE - FEE)).isTrue();
                        expect.bool(status(api, alice, id) == #Refunded).isTrue();
                        expect.nat(List.size(ledger.transfers)).equal(2);
                        let ?sent = List.get(ledger.transfers, 0) else Runtime.trap("no refund");
                        expect.principal(sent.to.owner).equal(alice);
                        let ?kept = List.get(ledger.transfers, 1) else Runtime.trap("no sweep");
                        expect.principal(kept.to.owner).equal(core);
                        expect.bool(kept.to.subaccount == null).isTrue();
                        expect.nat(kept.amount).equal(QUOTE_FEE - FEE);
                        expect.nat(ledger.balance).equal(0);
                        expect.bool((await ShopCreationAPI.claim(api, alice, id, createsShop)) == #err(#Refunded)).isTrue();
                    },
                );

                await test(
                    "a created shop costs the quoted price, the fee included",
                    func() : async () {
                        let { api; ledger } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        expect.bool((await ShopCreationAPI.claim(api, alice, id, createsShop)) == #ok(shopId)).isTrue();
                        let ?sweep = List.get(ledger.transfers, 0) else Runtime.trap("no sweep");
                        expect.nat(sweep.amount + sweep.fee).equal(PRICE);
                    },
                );

                await test(
                    "refunds the fee too when core failed to create the shop",
                    func() : async () {
                        let { api } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        ignore await ShopCreationAPI.claim(api, alice, id, failsToCreate);
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #ok(PRICE - FEE)).isTrue();
                        // The name is free again.
                        expect.bool(ShopCreationAPI.nameUnavailable(api, "shop", bob)).isFalse();
                    },
                );

                await test(
                    "refunds the fee too when someone else claimed the name first",
                    func() : async () {
                        let { api; ledger } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        let bobsQuote = quoteId(api, bob, request("shop", PRICE));
                        ignore await ShopCreationAPI.claim(api, bob, bobsQuote, failsToCreate);
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #ok(PRICE - FEE)).isTrue();
                        expect.nat(List.size(ledger.transfers)).equal(1);
                    },
                );

                await test(
                    "waives the fee when someone else claims the name while the refund reads the ledger",
                    func() : async () {
                        let { api; probe } = setupWithBalanceProbe(PRICE);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        let bobsQuote = quoteId(api, bob, request("shop", PRICE));
                        probe.duringBalanceCheck := func() : async () {
                            ignore await ShopCreationAPI.claim(api, bob, bobsQuote, failsToCreate);
                        };
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #ok(PRICE - FEE)).isTrue();
                    },
                );

                await test(
                    "keeps the fee when the merchant's own shop takes the quote's name",
                    func() : async () {
                        let { api; registry } = setupWithShopRegistry(PRICE);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        registry.nameOwner := ?("shop", alice);
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #ok(PRICE - QUOTE_FEE - FEE)).isTrue();
                    },
                );

                await test(
                    "keeps the fee when the merchant's own shop takes the quote's slug",
                    func() : async () {
                        let { api; registry } = setupWithShopRegistry(PRICE);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        registry.slugOwner := ?("shop", alice);
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #ok(PRICE - QUOTE_FEE - FEE)).isTrue();
                    },
                );

                await test(
                    "waives the fee when another user's shop takes the quote's name or slug",
                    func() : async () {
                        let byName = setupWithShopRegistry(PRICE);
                        let nameQuote = quoteId(byName.api, alice, request("shop", PRICE));
                        byName.registry.nameOwner := ?("shop", bob);
                        expect.bool((await ShopCreationAPI.refund(byName.api, alice, nameQuote, refundTo)) == #ok(PRICE - FEE)).isTrue();

                        let bySlug = setupWithShopRegistry(PRICE);
                        let slugQuote = quoteId(bySlug.api, alice, request("shop", PRICE));
                        bySlug.registry.slugOwner := ?("shop", bob);
                        expect.bool((await ShopCreationAPI.refund(bySlug.api, alice, slugQuote, refundTo)) == #ok(PRICE - FEE)).isTrue();
                    },
                );

                await test(
                    "a deposit the fee covers has nothing to refund",
                    func() : async () {
                        let { api; ledger } = setup(QUOTE_FEE + FEE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #err(#NothingToRefund)).isTrue();
                        expect.bool(status(api, alice, id) == #Pending).isTrue();
                        expect.nat(List.size(ledger.transfers)).equal(0);
                    },
                );

                await test(
                    "a quote made before the quote fee is refunded whole",
                    func() : async () {
                        let { api } = setup(PRICE, []);
                        let id = quoteId(api, alice, { request("shop", PRICE) with fee = 0 });
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #ok(PRICE - FEE)).isTrue();
                    },
                );

                await test(
                    "refuses an empty deposit and a claimed quote",
                    func() : async () {
                        let { api; ledger } = setup(0, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #err(#NothingToRefund)).isTrue();
                        expect.bool(status(api, alice, id) == #Pending).isTrue();

                        ledger.balance := PRICE;
                        ignore await ShopCreationAPI.claim(api, alice, id, createsShop);
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #err(#AlreadyClaimed)).isTrue();
                    },
                );

                await test(
                    "keeps the quote open when the transfer fails",
                    func() : async () {
                        let { api; ledger } = setup(PRICE, []);
                        let id = quoteId(api, alice, request("shop", PRICE));
                        ledger.failTransfers := true;
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #err(#LedgerError("transfer rejected"))).isTrue();
                        expect.bool(status(api, alice, id) == #Pending).isTrue();
                    },
                );
            },
        );

        await suite(
            "in ckUSDC",
            func() : async () {
                let CKUSDC_PRICE = ShopCreationAPI.usdCentsToCkusdc(1_000);
                func ckusdcRequest(name : Text) : ShopCreationAPI.CreateQuoteRequest {
                    { request(name, CKUSDC_PRICE) with currency = #ckUSDC };
                };
                func ckusdcSetup(balance : Nat) : Setup {
                    let configured = setup(balance, []);
                    configured.ledger.depositCurrency := #ckUSDC;
                    configured;
                };

                await test(
                    "a quote has an ICRC-1 deposit account and no ICP account ID",
                    func() : async () {
                        let { api } = ckusdcSetup(0);
                        let #ok(view) = ShopCreationAPI.createQuote(api, alice, ckusdcRequest("shop")) else Runtime.trap("createQuote failed");
                        expect.bool(view.currency == #ckUSDC).isTrue();
                        expect.nat(view.amount).equal(CKUSDC_PRICE);
                        expect.principal(view.depositAccount.owner).equal(core);
                        expect.bool(view.depositAccountId == null).isTrue();
                    },
                );

                await test(
                    "claim checks the ckUSDC deposit and sweeps it on the ckUSDC ledger",
                    func() : async () {
                        let { api; ledger } = ckusdcSetup(CKUSDC_PRICE - 1);
                        let id = quoteId(api, alice, ckusdcRequest("shop"));
                        let underpaid = await ShopCreationAPI.claim(api, alice, id, createsShop);
                        expect.bool(underpaid == #err(#NotPaid({ required = CKUSDC_PRICE; received = CKUSDC_PRICE - 1 }))).isTrue();

                        ledger.balance := CKUSDC_PRICE;
                        expect.bool((await ShopCreationAPI.claim(api, alice, id, createsShop)) == #ok(shopId)).isTrue();
                        let ?sweep = List.get(ledger.transfers, 0) else Runtime.trap("no sweep");
                        expect.bool(sweep.currency == #ckUSDC).isTrue();
                        expect.nat(sweep.amount).equal(CKUSDC_PRICE - FEE);
                        expect.principal(sweep.to.owner).equal(core);
                    },
                );

                await test(
                    "refund returns the ckUSDC deposit less the quote fee and the ckUSDC fee",
                    func() : async () {
                        let { api; ledger } = ckusdcSetup(CKUSDC_PRICE);
                        let id = quoteId(api, alice, ckusdcRequest("shop"));
                        let refundTo = { owner = alice; subaccount = null };
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, refundTo)) == #ok(CKUSDC_PRICE - QUOTE_FEE - FEE)).isTrue();
                        expect.bool(status(api, alice, id) == #Refunded).isTrue();
                        let ?sent = List.get(ledger.transfers, 0) else Runtime.trap("no refund");
                        expect.bool(sent.currency == #ckUSDC).isTrue();
                        expect.principal(sent.to.owner).equal(alice);
                        expect.nat(ledger.balance).equal(0);
                    },
                );

                await test(
                    "ICP sent to a ckUSDC quote doesn't pay it",
                    func() : async () {
                        let { api; ledger } = setup(CKUSDC_PRICE, []);
                        let id = quoteId(api, alice, ckusdcRequest("shop"));
                        let res = await ShopCreationAPI.claim(api, alice, id, createsShop);
                        expect.bool(res == #err(#NotPaid({ required = CKUSDC_PRICE; received = 0 }))).isTrue();
                        expect.bool((await ShopCreationAPI.refund(api, alice, id, { owner = alice; subaccount = null })) == #err(#NothingToRefund)).isTrue();
                        expect.nat(List.size(ledger.transfers)).equal(0);
                    },
                );
            },
        );

        await test(
            "a deposit is settled once the shop exists, after a refund, or when an unpaid quote's grace period is over (BRE-101)",
            func() : async () {
                let quote : ShopCreationAPI.Quote = {
                    id = 0;
                    owner = alice;
                    name = "shop";
                    description = "";
                    normalizedName = "shop";
                    slug = "shop";
                    currency = #ICP;
                    amount = PRICE;
                    fee = QUOTE_FEE;
                    createdAt = 0;
                    expiresAt = 1_000;
                    status = #Pending;
                    lastError = null;
                };
                let graceOver = 1_000 + TimeUtil.fromHours(ShopCreationAPI.CLAIM_GRACE_HOURS) + 1;
                expect.bool(ShopCreationAPI.depositSettled(quote, 1_001)).isFalse();
                expect.bool(ShopCreationAPI.depositSettled(quote, graceOver)).isTrue();
                expect.bool(ShopCreationAPI.depositSettled({ quote with status = #Paid }, graceOver)).isFalse();
                expect.bool(ShopCreationAPI.depositSettled({ quote with status = #Refunding }, graceOver)).isFalse();
                expect.bool(ShopCreationAPI.depositSettled({ quote with status = #Refunded }, 0)).isTrue();
                expect.bool(ShopCreationAPI.depositSettled({ quote with status = #Created(shopId) }, 0)).isTrue();
            },
        );
    },
);
