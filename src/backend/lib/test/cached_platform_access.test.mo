import { suite; test } "mo:test/async";

import Array "mo:core/Array";
import Map "mo:core/Map";
import Principal "mo:core/Principal";

import CachedPlatformAccess "../CachedPlatformAccess";

let staff = Principal.fromText("rrkah-fqaaa-aaaaa-aaaaq-cai");
let other = Principal.fromText("ryjl3-tyaaa-aaaaa-aaaba-cai");
let MINUTE : Int = 60_000_000_000;

func counter() : { var calls : Nat } = { var calls = 0 };

func asker(count : { var calls : Nat }) : CachedPlatformAccess.AskCoreFor {
    func(p : Principal, _ : Text) : async* Bool {
        count.calls += 1;
        p == staff;
    };
};

await suite(
    "check",
    func() : async () {
        await test(
            "lets controllers in without asking core",
            func() : async () {
                let calls = counter();
                let state = CachedPlatformAccess.empty();
                assert (await* CachedPlatformAccess.check(state, other, true, "Cycles.View", ?asker(calls), 0)) == #allowed;
                assert calls.calls == 0;
            },
        );
        await test(
            "refuses the anonymous principal without asking core",
            func() : async () {
                let calls = counter();
                let state = CachedPlatformAccess.empty();
                assert (await* CachedPlatformAccess.check(state, Principal.anonymous(), false, "Cycles.View", ?asker(calls), 0)) == #denied;
                assert calls.calls == 0;
            },
        );
        await test(
            "caches core's answer, both ways, for five minutes",
            func() : async () {
                let calls = counter();
                let state = CachedPlatformAccess.empty();
                assert (await* CachedPlatformAccess.check(state, staff, false, "Cycles.View", ?asker(calls), 0)) == #allowed;
                assert (await* CachedPlatformAccess.check(state, other, false, "Cycles.View", ?asker(calls), 0)) == #denied;
                assert (await* CachedPlatformAccess.check(state, staff, false, "Cycles.View", ?asker(calls), MINUTE)) == #allowed;
                assert (await* CachedPlatformAccess.check(state, other, false, "Cycles.View", ?asker(calls), MINUTE)) == #denied;
                assert calls.calls == 2;
                ignore await* CachedPlatformAccess.check(state, other, false, "Cycles.View", ?asker(calls), 6 * MINUTE);
                assert calls.calls == 3;
            },
        );
        await test(
            "stops asking core once the minute's budget is spent",
            func() : async () {
                let calls = counter();
                let state = CachedPlatformAccess.empty();
                var i = 0;
                while (i < CachedPlatformAccess.LOOKUPS_PER_MINUTE) {
                    // A fresh cache each time, so every check asks core.
                    state.cache.clear();
                    ignore await* CachedPlatformAccess.check(state, other, false, "Cycles.View", ?asker(calls), 0);
                    i += 1;
                };
                state.cache.clear();
                assert (await* CachedPlatformAccess.check(state, staff, false, "Cycles.View", ?asker(calls), 0)) == #busy;
                assert calls.calls == CachedPlatformAccess.LOOKUPS_PER_MINUTE;
                assert (await* CachedPlatformAccess.check(state, staff, false, "Cycles.View", ?asker(calls), MINUTE)) == #allowed;
            },
        );
        await test(
            "refuses while too many lookups are in flight",
            func() : async () {
                let calls = counter();
                let state = CachedPlatformAccess.empty();
                state.inFlight := CachedPlatformAccess.MAX_IN_FLIGHT;
                assert (await* CachedPlatformAccess.check(state, staff, false, "Cycles.View", ?asker(calls), 0)) == #busy;
                assert calls.calls == 0;
            },
        );
        await test(
            "caches each permission separately",
            func() : async () {
                var asked : [Text] = [];
                func onlyView(_ : Principal, permission : Text) : async* Bool {
                    asked := asked.concat([permission]);
                    permission == "Feedback.View";
                };
                let state = CachedPlatformAccess.empty();
                assert (await* CachedPlatformAccess.check(state, staff, false, "Feedback.View", ?onlyView, 0)) == #allowed;
                assert (await* CachedPlatformAccess.check(state, staff, false, "Feedback.Triage", ?onlyView, 0)) == #denied;
                assert (await* CachedPlatformAccess.check(state, staff, false, "Feedback.View", ?onlyView, MINUTE)) == #allowed;
                assert asked == ["Feedback.View", "Feedback.Triage"];
            },
        );
    },
);
