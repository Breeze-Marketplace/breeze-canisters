import { expect; test; suite } "mo:test";

import Standards "../Standards";

suite(
    "Standards",
    func() {
        test(
            "a Murmur standard points to its doc in the public mirror",
            func() {
                expect.text(Standards.murmur("MURMUR-SHOP-1").url).equal(
                    "https://github.com/Breeze-Marketplace/breeze-canisters/blob/main/docs/standards/MURMUR-SHOP-1.md"
                );
            },
        );
        test(
            "a standard documented in another's doc keeps its own name",
            func() {
                let vaultDelivery = Standards.murmurDocumentedIn("MURMUR-VAULT-DELIVERY-1", "MURMUR-SHOP-DIGITAL-DELIVERY-1");
                expect.text(vaultDelivery.name).equal("MURMUR-VAULT-DELIVERY-1");
                expect.text(vaultDelivery.url).equal(
                    "https://github.com/Breeze-Marketplace/breeze-canisters/blob/main/docs/standards/MURMUR-SHOP-DIGITAL-DELIVERY-1.md"
                );
            },
        );
    },
);
