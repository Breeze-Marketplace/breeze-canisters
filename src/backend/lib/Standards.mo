/// ICRC-10 records for the standards a canister supports (BRE-193). Breeze's own standards are
/// named `BRZ-<KIND>-<FEATURE>-<n>`: each has a Candid file in `candid/standards/` and a doc in
/// `docs/standards/`. `url` points to where the public mirror will publish the doc; the standards
/// are drafts and not published yet.
module {
    public type Standard = { name : Text; url : Text };

    public let ICRC_10 : Standard = {
        name = "ICRC-10";
        url = "https://github.com/dfinity/ICRC/blob/main/ICRCs/ICRC-10/ICRC-10.md";
    };

    let BREEZE_STANDARDS_DOCS = "https://github.com/Breeze-Marketplace/breeze-canisters/blob/main/docs/standards/";

    /// A Breeze standard, with the URL of its doc in the public mirror.
    public func breeze(name : Text) : Standard {
        breezeDocumentedIn(name, name);
    };

    /// A Breeze standard described in another standard's doc, in a section named after it.
    public func breezeDocumentedIn(name : Text, docStandard : Text) : Standard {
        { name; url = BREEZE_STANDARDS_DOCS # docStandard # ".md" };
    };
};
