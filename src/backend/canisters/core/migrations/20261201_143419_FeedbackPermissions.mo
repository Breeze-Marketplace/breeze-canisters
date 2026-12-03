import Array "mo:core/Array";
import Map "mo:core/Map";
import Nat "mo:core/Nat";
import Text "mo:core/Text";

// Gives the "Admin" preset (role 1) the in-app feedback permissions (BRE-243), `Feedback.View` and
// `Feedback.Triage`, so admins keep holding every permission; a renamed or edited role 1 is left
// alone. The types are this version's (`lib/Permissions.mo`), copied here because a migration can't
// import them.
module {
    type TeamRole = { name : Text; permissions : [Text] };
    type Team = {
        roles : Map.Map<Nat, TeamRole>;
        members : Map.Map<Principal, [Nat]>;
        counter : { var nextRoleId : Nat };
    };

    let FEEDBACK_PERMISSIONS = ["Feedback.View", "Feedback.Triage"];
    let ADMIN_ROLE_ID = 1;

    public func migration(old : { team : Team }) : { team : Team } {
        switch (old.team.roles.get(ADMIN_ROLE_ID)) {
            case (?role) {
                if (role.name == "Admin") {
                    let missing = FEEDBACK_PERMISSIONS.filter(func(permission : Text) : Bool = not role.permissions.contains(permission));
                    if (missing.size() > 0) {
                        old.team.roles.add(ADMIN_ROLE_ID, { role with permissions = role.permissions.concat(missing) });
                    };
                };
            };
            case null {};
        };
        { team = old.team };
    };
};
