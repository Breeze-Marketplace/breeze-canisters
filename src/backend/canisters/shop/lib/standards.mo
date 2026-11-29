import Standards "../../../lib/Standards";

/// The standards the shop lists in `icrc10_supported_standards` (BRE-193). Each `BRZ-*` name needs
/// `candid/standards/<name>.did`, which CI checks `candid/shop.did` against
/// (`scripts/ci/check-standards.sh`), and `docs/standards/<name>.md`.
module {
    public func supported() : [Standards.Standard] {
        [
            Standards.ICRC_10,
            Standards.breeze("BRZ-SHOP-1"),
            Standards.breeze("BRZ-SHOP-CHECKOUT-1"),
            Standards.breeze("BRZ-SHOP-CARD-CHECKOUT-1"),
            Standards.breeze("BRZ-SHOP-EVENTS-1"),
            Standards.breeze("BRZ-SHOP-DIGITAL-DELIVERY-1"),
            Standards.breeze("BRZ-SHOP-STOREFRONT-1"),
            Standards.breeze("BRZ-SHOP-MUSIC-1"),
        ];
    };
};
