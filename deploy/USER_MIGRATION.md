# Legacy accounts

Imported accounts keep their IDs, permissions, facility memberships and legacy password hashes. Never run sample seeds against imported data.

## Before opening the site

1. Back up the database and the old app's secrets.
2. Set `PUBLIC_SITE_URL`, `ADMIN_EMAIL` and SMTP (verification and recovery need mail).
3. SHA256 accounts (previous Rails version): keep the same `secret_key_base` or set `LEGACY_SECRET_KEY_BASE`.
4. SHA1 accounts (original app): set `LEGACY_SHA1_PEPPER` only if the old install changed it from `change-me`.
5. Test sign-in and password recovery with a test account.

## Behavior

- First successful login verifies the legacy hash, stores bcrypt and clears the old hash fields. After that only bcrypt is used.
- Old short passwords keep working; new ones need 12+ characters (max 72 bytes).
- Deleted and unverified accounts cannot log in; accounts with unknown or missing hashes must reset their password.
- Recovery links expire after 30 minutes, verification links after 24 hours; old legacy links are retired.
- Password changes sign out other sessions.

## Monitoring

`bin/rails passwords:migration_status` prints aggregate counts only. Remove the legacy secrets once no legacy accounts remain. The `password_digest` migration cannot be rolled back (it would discard upgraded passwords).
