import { type Result } "mo:core/Result";

import AdminAPI "../api/admin";
import HistoryAPI "../api/history";
import Pagination "../../../lib/Pagination";
import PlatformPermissions "../../../lib/PlatformPermissions";

/// The marketplace's history (BRE-153; see `api/history`). Needs `History.View`: events name who acted.
mixin (adminApi : AdminAPI.API, history : HistoryAPI.State) {
    type HistoryEventPage = Pagination.Page<HistoryAPI.Event, Nat>;
    type ListHistoryResult = Result<HistoryEventPage, { #Unauthorized }>;

    /// Every event after sequence number `after`, oldest first, a page at a time. Needs `History.View`.
    public query ({ caller }) func listHistory(after : ?Nat, limit : ?Nat) : async ListHistoryResult {
        if (not AdminAPI.has(adminApi, caller, PlatformPermissions.historyView)) {
            return #err(#Unauthorized);
        };
        #ok(HistoryAPI.page(history, after, limit));
    };

    type GetShopHistoryResult = Result<HistoryEventPage, { #Unauthorized }>;

    /// Events about shop `shopId` (and its vault) after sequence number `after`, oldest first, a page
    /// at a time. Needs `History.View`.
    public query ({ caller }) func getShopHistory(shopId : Principal, after : ?Nat, limit : ?Nat) : async GetShopHistoryResult {
        if (not AdminAPI.has(adminApi, caller, PlatformPermissions.historyView)) {
            return #err(#Unauthorized);
        };
        #ok(HistoryAPI.pageShop(history, shopId, after, limit));
    };
};
