import List "mo:core/List";
import { type Result } "mo:core/Result";

import ShopInterface "../../../../interfaces/shop";
import { type MarketplaceProductListing; type ProductIndexInterface } "../../api/shop/lib";

/// A product_index that records every call and answers with `implementation`.
/// Override one method with `ProductIndexMock.new({ ProductIndexMock.defaults with pruneShopProducts = ... })`.
module ProductIndexMock {
    public type SyncShopProductBatchCall = {
        shopId : Principal;
        products : [MarketplaceProductListing];
    };

    public type PruneShopProductsCall = {
        shopId : Principal;
        keep : [ShopInterface.ProductId];
    };

    public type SyncUpdatedProductCall = {
        shopId : Principal;
        product : MarketplaceProductListing;
    };

    public type SyncDeletedProductsCall = {
        shopId : Principal;
        productIds : [ShopInterface.ProductId];
    };

    public type RecordingProductIndex = {
        productIndex : ProductIndexInterface;
        syncShopProductBatchCalls : List.List<SyncShopProductBatchCall>;
        pruneShopProductsCalls : List.List<PruneShopProductsCall>;
        syncUpdatedProductCalls : List.List<SyncUpdatedProductCall>;
        syncDeletedProductsCalls : List.List<SyncDeletedProductsCall>;
    };

    /// Every call succeeds; a prune reports nothing removed.
    public let defaults : ProductIndexInterface = {
        syncShopProductBatch = func(_ : Principal, _ : [MarketplaceProductListing]) : async Result<(), Text> {
            #ok;
        };
        pruneShopProducts = func(_ : Principal, _ : [ShopInterface.ProductId]) : async Result<Nat, Text> {
            #ok(0);
        };
        syncUpdatedProduct = func(_ : Principal, _ : MarketplaceProductListing) : async Result<(), Text> {
            #ok;
        };
        syncDeletedProducts = func(_ : Principal, _ : [ShopInterface.ProductId]) : async Result<(), Text> {
            #ok;
        };
    };

    public func new(implementation : ProductIndexInterface) : RecordingProductIndex {
        let syncShopProductBatchCalls = List.empty<SyncShopProductBatchCall>();
        let pruneShopProductsCalls = List.empty<PruneShopProductsCall>();
        let syncUpdatedProductCalls = List.empty<SyncUpdatedProductCall>();
        let syncDeletedProductsCalls = List.empty<SyncDeletedProductsCall>();

        let productIndex : ProductIndexInterface = {
            syncShopProductBatch = func(shopId : Principal, products : [MarketplaceProductListing]) : async Result<(), Text> {
                List.add(syncShopProductBatchCalls, { shopId; products });
                await implementation.syncShopProductBatch(shopId, products);
            };
            pruneShopProducts = func(shopId : Principal, keep : [ShopInterface.ProductId]) : async Result<Nat, Text> {
                List.add(pruneShopProductsCalls, { shopId; keep });
                await implementation.pruneShopProducts(shopId, keep);
            };
            syncUpdatedProduct = func(shopId : Principal, product : MarketplaceProductListing) : async Result<(), Text> {
                List.add(syncUpdatedProductCalls, { shopId; product });
                await implementation.syncUpdatedProduct(shopId, product);
            };
            syncDeletedProducts = func(shopId : Principal, productIds : [ShopInterface.ProductId]) : async Result<(), Text> {
                List.add(syncDeletedProductsCalls, { shopId; productIds });
                await implementation.syncDeletedProducts(shopId, productIds);
            };
        };

        {
            productIndex;
            syncShopProductBatchCalls;
            pruneShopProductsCalls;
            syncUpdatedProductCalls;
            syncDeletedProductsCalls;
        };
    };
};
