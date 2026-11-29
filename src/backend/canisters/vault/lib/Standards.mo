import Standards "../../../lib/Standards";

/// The standards the vault lists in `icrc10_supported_standards` (BRE-193). Each `BRZ-*` name needs
/// `candid/standards/<name>.did`, which CI checks `candid/vault.did` against
/// (`scripts/ci/check-standards.sh`), and a doc. `BRZ-VAULT-DELIVERY-1` is a section of
/// `docs/standards/BRZ-SHOP-DIGITAL-DELIVERY-1.md`, which covers both sides of a delivery ticket.
module {
    public func supported() : [Standards.Standard] {
        [
            Standards.ICRC_10,
            Standards.breezeDocumentedIn("BRZ-VAULT-DELIVERY-1", "BRZ-SHOP-DIGITAL-DELIVERY-1"),
        ];
    };
};
