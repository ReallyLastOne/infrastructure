ALTER TABLE auth.resources ADD COLUMN description VARCHAR(255);
UPDATE auth.resources SET description = 'Users' WHERE name = 'users';
UPDATE auth.resources SET description = 'Roles' WHERE name = 'roles';
UPDATE auth.resources SET description = 'User roles' WHERE name = 'user_roles';
ALTER TABLE auth.resources ALTER COLUMN description SET NOT NULL;

CREATE OR REPLACE VIEW auth.v_permission_list AS
SELECT p.permission_id,
       res.description || ' - ' || a.name || ' ' || s.name AS name
FROM auth.permissions p
         JOIN auth.resources res ON res.resource_id = p.resource_id
         JOIN auth.actions a ON a.action_id = p.action_id
         JOIN auth.scopes s ON s.scope_id = p.scope_id;

GRANT SELECT ON auth.v_permission_list TO auth;
