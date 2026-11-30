import { type BoundLogger; type Field } "../../Logger/lib";

module LoggerMock {
    /// A logger that discards every entry, keeping test output clean.
    public func silent() : BoundLogger {
        {
            info = func(_ : Text) {};
            warning = func(_ : Text) {};
            error = func(_ : Text) {};
            infoWith = func(_ : Text, _ : [Field]) {};
            warningWith = func(_ : Text, _ : [Field]) {};
            errorWith = func(_ : Text, _ : [Field]) {};
        };
    };
};
