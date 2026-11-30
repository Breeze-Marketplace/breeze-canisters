import Standards "../../../lib/Standards";

/// The standards the vault lists in `icrc10_supported_standards` (BRE-193). Each `MURMUR-*` name needs
/// `candid/standards/<name>.did`, which CI checks `candid/vault.did` against
/// (`scripts/ci/check-standards.sh`), and a doc. `MURMUR-VAULT-DELIVERY-1` is a section of
/// `docs/standards/MURMUR-SHOP-DIGITAL-DELIVERY-1.md`, which covers both sides of a delivery ticket.
module {
    public func supported() : [Standards.Standard] {
        [
            Standards.ICRC_10,
            Standards.murmurDocumentedIn("MURMUR-VAULT-DELIVERY-1", "MURMUR-SHOP-DIGITAL-DELIVERY-1"),
        ];
    };
};
