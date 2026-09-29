CREATE TABLE auth.modules
(
    module_id BIGINT PRIMARY KEY,
    name      VARCHAR(255) NOT NULL
);
CREATE UNIQUE INDEX idx_modules_name ON auth.modules (LOWER(name));
INSERT INTO auth.modules (module_id, name)
VALUES (1, 'auth'),
       (2, 'stock-market');


CREATE TABLE auth.resources
(
    resource_id  BIGINT PRIMARY KEY,
    name         VARCHAR(255) NOT NULL,
    owner_module_id BIGINT REFERENCES auth.modules (module_id)
);
CREATE UNIQUE INDEX idx_resources_name_owner_module ON auth.resources (owner_module_id, LOWER(name));
INSERT INTO auth.resources (resource_id, name, owner_module_id)
VALUES (1, 'users', 1),
       (2, 'roles', 1),
       (3, 'user_roles', 1);


CREATE TABLE auth.actions
(
    action_id BIGINT PRIMARY KEY,
    name      VARCHAR(255) NOT NULL
);
CREATE UNIQUE INDEX idx_actions_name ON auth.actions (LOWER(name));
INSERT INTO auth.actions (action_id, name)
VALUES (1, 'read'),
       (2, 'modify');


CREATE TABLE auth.scopes
(
    scope_id BIGINT PRIMARY KEY,
    name     VARCHAR(255) NOT NULL
);
CREATE UNIQUE INDEX idx_scopes_name ON auth.scopes (LOWER(name));
INSERT INTO auth.scopes (scope_id, name)
VALUES (1, 'all'),
       (2, 'own');


CREATE TABLE auth.permissions
(
    permission_id BIGINT PRIMARY KEY,
    resource_id   BIGINT NOT NULL REFERENCES auth.resources (resource_id),
    action_id     BIGINT NOT NULL REFERENCES auth.actions (action_id),
    scope_id      BIGINT NOT NULL REFERENCES auth.scopes (scope_id)
);
CREATE INDEX idx_permissions_action_id ON auth.permissions (action_id);
CREATE INDEX idx_permissions_scope_id ON auth.permissions (scope_id);
CREATE UNIQUE INDEX idx_permissions_resource_action_scope ON auth.permissions (resource_id, action_id, scope_id);
INSERT INTO auth.permissions (permission_id, resource_id, action_id, scope_id)
VALUES (1, 1, 1, 1),
       (2, 1, 2, 1),
       (3, 2, 1, 1),
       (4, 2, 2, 1),
       (5, 3, 1, 1),
       (6, 3, 2, 1);


CREATE TABLE auth.roles
(
    role_id     BIGINT PRIMARY KEY,
    name        VARCHAR(255) NOT NULL,
    system      BOOLEAN      NOT NULL,
    created_by  VARCHAR(255) NOT NULL,
    created_at  TIMESTAMPTZ  NOT NULL   DEFAULT NOW(),
    modified_by VARCHAR(255),
    modified_at TIMESTAMPTZ,
    deleted     BOOLEAN      NOT NULL   DEFAULT FALSE,
    version     BIGINT       NOT NULL   DEFAULT 0
);
CREATE SEQUENCE auth.role_id_seq OWNED BY auth.roles.role_id;
ALTER TABLE auth.roles ALTER COLUMN role_id SET DEFAULT nextval('auth.role_id_seq');
CREATE INDEX idx_roles_not_deleted ON auth.roles (role_id) WHERE deleted = false;
CREATE UNIQUE INDEX idx_roles_name_unique_active ON auth.roles (LOWER(name)) WHERE deleted = FALSE;
INSERT INTO auth.roles (name, system, created_by)
VALUES ('auth_admin', true, 'MIGRATION'),
       ('stock_market_admin', true, 'MIGRATION'),
       ('super_admin', true, 'MIGRATION');


CREATE TABLE auth.users
(
    user_id     UUID PRIMARY KEY,
    username    VARCHAR(50)  NOT NULL,
    email       VARCHAR(100) NOT NULL,
    created_by  VARCHAR(255) NOT NULL,
    created_at  TIMESTAMPTZ  NOT NULL   DEFAULT NOW(),
    modified_by VARCHAR(255),
    modified_at TIMESTAMPTZ,
    deleted     BOOLEAN      NOT NULL   DEFAULT FALSE,
    version     BIGINT       NOT NULL   DEFAULT 0
);
CREATE INDEX idx_users_not_deleted ON auth.users (user_id) WHERE deleted = false;


CREATE TABLE auth.user_roles
(
    user_role_id BIGINT PRIMARY KEY,
    user_id      UUID         NOT NULL REFERENCES auth.users (user_id),
    role_id      BIGINT       NOT NULL REFERENCES auth.roles (role_id),
    created_by   VARCHAR(255) NOT NULL,
    created_at   TIMESTAMPTZ  NOT NULL  DEFAULT NOW(),
    modified_by  VARCHAR(255),
    modified_at  TIMESTAMPTZ,
    deleted      BOOLEAN      NOT NULL  DEFAULT FALSE,
    version      BIGINT       NOT NULL  DEFAULT 0
);
CREATE SEQUENCE auth.user_role_id_seq OWNED BY auth.user_roles.user_role_id;
ALTER TABLE auth.user_roles ALTER COLUMN user_role_id SET DEFAULT nextval('auth.user_role_id_seq');
CREATE UNIQUE INDEX idx_user_roles_user_id_role_id_unique_active ON auth.user_roles (user_id, role_id) WHERE deleted = FALSE;


CREATE TABLE auth.role_permissions
(
    role_permission_id BIGINT PRIMARY KEY,
    role_id            BIGINT       NOT NULL REFERENCES auth.roles (role_id),
    permission_id      BIGINT       NOT NULL REFERENCES auth.permissions (permission_id),
    created_by         VARCHAR(255) NOT NULL,
    created_at         TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    modified_by        VARCHAR(255),
    modified_at        TIMESTAMPTZ,
    deleted            BOOLEAN      NOT NULL DEFAULT false,
    version            BIGINT       NOT NULL DEFAULT 0
);
CREATE SEQUENCE auth.role_permission_id_seq OWNED BY auth.role_permissions.role_permission_id;
ALTER TABLE auth.role_permissions ALTER COLUMN role_permission_id SET DEFAULT nextval('auth.role_permission_id_seq');
CREATE UNIQUE INDEX idx_role_permissions_role_id_permission_id_active ON auth.role_permissions (role_id, permission_id) WHERE deleted = FALSE;
INSERT INTO auth.role_permissions (role_id, permission_id, created_by) VALUES
            (1, 1, 'MIGRATION'),
            (1, 2, 'MIGRATION'),
            (1, 3, 'MIGRATION'),
            (1, 4, 'MIGRATION'),
            (1, 5, 'MIGRATION'),
            (1, 6, 'MIGRATION'),
            (3, 1, 'MIGRATION'),
            (3, 2, 'MIGRATION'),
            (3, 3, 'MIGRATION'),
            (3, 4, 'MIGRATION'),
            (3, 5, 'MIGRATION'),
            (3, 6, 'MIGRATION');

GRANT SELECT, INSERT, UPDATE, DELETE
ON auth.resources,
    auth.actions,
    auth.scopes,
    auth.permissions,
    auth.roles,
    auth.users,
    auth.user_roles,
    auth.role_permissions TO auth;

GRANT USAGE, SELECT
ON auth.role_id_seq,
    auth.user_role_id_seq,
    auth.role_permission_id_seq TO auth;

CREATE OR REPLACE VIEW auth.v_users AS
SELECT user_id::text, username, email, deleted
FROM auth.users;

CREATE OR REPLACE VIEW auth.v_user_permissions AS
SELECT DISTINCT u.user_id::text || ':' || p.permission_id::text AS user_permission_id, u.user_id::text AS user_id, res.name || ':' || a.name || ':' || s.name AS permission
FROM auth.users u
         JOIN auth.user_roles ur ON ur.user_id = u.user_id
         JOIN auth.roles r ON r.role_id = ur.role_id
         JOIN auth.role_permissions rp ON rp.role_id = r.role_id
         JOIN auth.permissions p ON p.permission_id = rp.permission_id
         JOIN auth.resources res ON res.resource_id = p.resource_id
         JOIN auth.actions a ON a.action_id = p.action_id
         JOIN auth.scopes s ON s.scope_id = p.scope_id
WHERE u.deleted = false
  AND r.deleted = false;


GRANT SELECT ON auth.v_user_permissions TO auth, stock_market;

create or replace view auth.v_user_list as
select
    user_id::text as user_id,
    username,
    email,
    false as can_edit_user_roles,
    false as can_edit
from auth.users u
where u.deleted = false;


create or replace view auth.v_role_list as
select
    r.role_id,
    r.system,
    r.name,
    not system as can_edit,
    case
        when not system and not exists (select 1
                                        from auth.user_roles ur
                                        where ur.role_id = r.role_id
                                          and ur.deleted = false) then true
        else false
        end    as can_delete
from auth.roles r
where r.deleted = false;