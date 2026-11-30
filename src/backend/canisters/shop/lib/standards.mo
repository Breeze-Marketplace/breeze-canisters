import Standards "../../../lib/Standards";

/// The standards the shop lists in `icrc10_supported_standards` (BRE-193). Each `MURMUR-*` name needs
/// `candid/standards/<name>.did`, which CI checks `candid/shop.did` against
/// (`scripts/ci/check-standards.sh`), and `docs/standards/<name>.md`.
module {
    public func supported() : [Standards.Standard] {
        [
            Standards.ICRC_10,
            Standards.murmur("MURMUR-SHOP-1"),
            Standards.murmur("MURMUR-SHOP-CHECKOUT-1"),
            Standards.murmur("MURMUR-SHOP-CARD-CHECKOUT-1"),
            Standards.murmur("MURMUR-SHOP-EVENTS-1"),
            Standards.murmur("MURMUR-SHOP-DIGITAL-DELIVERY-1"),
            Standards.murmur("MURMUR-SHOP-STOREFRONT-1"),
            Standards.murmur("MURMUR-SHOP-MUSIC-1"),
        ];
    };
};
