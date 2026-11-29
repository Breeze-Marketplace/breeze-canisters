import { expect; test; suite } "mo:test";

import Standards "../Standards";

suite(
    "Standards",
    func() {
        test(
            "a Breeze standard points to its doc in the public mirror",
            func() {
                expect.text(Standards.breeze("BRZ-SHOP-1").url).equal(
                    "https://github.com/Breeze-Marketplace/breeze-canisters/blob/main/docs/standards/BRZ-SHOP-1.md"
                );
            },
        );
        test(
            "a standard documented in another's doc keeps its own name",
            func() {
                let vaultDelivery = Standards.breezeDocumentedIn("BRZ-VAULT-DELIVERY-1", "BRZ-SHOP-DIGITAL-DELIVERY-1");
                expect.text(vaultDelivery.name).equal("BRZ-VAULT-DELIVERY-1");
                expect.text(vaultDelivery.url).equal(
                    "https://github.com/Breeze-Marketplace/breeze-canisters/blob/main/docs/standards/BRZ-SHOP-DIGITAL-DELIVERY-1.md"
                );
            },
        );
    },
);
