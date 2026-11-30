/// ICRC-10 records for the standards a canister supports (BRE-193). Murmur's own standards are
/// named `MURMUR-<KIND>-<FEATURE>-<n>`: each has a Candid file in `candid/standards/` and a doc in
/// `docs/standards/`. `url` points to where the public mirror will publish the doc; the standards
/// are drafts and not published yet.
module {
    public type Standard = { name : Text; url : Text };

    public let ICRC_10 : Standard = {
        name = "ICRC-10";
        url = "https://github.com/dfinity/ICRC/blob/main/ICRCs/ICRC-10/ICRC-10.md";
    };

    let MURMUR_STANDARDS_DOCS = "https://github.com/Breeze-Marketplace/breeze-canisters/blob/main/docs/standards/";

    /// A Murmur standard, with the URL of its doc in the public mirror.
    public func murmur(name : Text) : Standard {
        murmurDocumentedIn(name, name);
    };

    /// A Murmur standard described in another standard's doc, in a section named after it.
    public func murmurDocumentedIn(name : Text, docStandard : Text) : Standard {
        { name; url = MURMUR_STANDARDS_DOCS # docStandard # ".md" };
    };
};
