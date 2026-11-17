# API credential release

This release replaces the per-user plaintext API token with separate named
credentials. Only a SHA-256 digest of each random bearer value and its final
four characters are stored. New credentials contain 32 random bytes generated
by SecureRandom; the digest is a lookup for a high-entropy secret, not a
password hash. User passwords continue to use bcrypt.

## Behavior

- Existing bearer values are hashed unchanged, preserving client access.
  Their previous read/write access and lack of expiration are preserved.
- New credentials are opt-in, default to read-only and 90-day expiration, and
  may use 30/90/365-day expiry or explicitly no expiry. At most 20 unexpired
  credentials may exist per account; expired rows remain individually revocable.
- The complete value appears only in the successful POST response. It never
  enters flash, session/cookies, server caches or later settings responses.
  Token issue/rotation forms use ordinary browser submission for this one-time
  response. The reveal page excludes analytics and restricts scripts/connects
  to the application origin.
- Creating/rotating requires current-password confirmation inside the account
  transaction and verifies that the browser session still exists. Keys are
  owner-scoped and protected by CSRF. All account keys share the API rate limit.
- Read-only credentials cannot POST/PATCH/DELETE. Expired/revoked credentials
  fail with 401. Password changes/resets revoke every account credential.
- Rotation invalidates the old value and retains permissions/expiry. Revoke
  one key to disconnect one integration, or revoke all for incident response.
- Last authenticated use is recorded at most once per fifteen minutes to limit
  database writes. It is approximate activity, not a complete request log.
- The old `users.api_token` column is cleared and ignored by the application.
  It remains structurally present until a later cleanup; it must stay null.

## Migration and rollback

The migration copies hashes before clearing legacy values in the same SQLite
transaction. It uses secure_delete for the update. It cannot reconstruct old
plaintext on rollback and intentionally raises IrreversibleMigration for down.
Old backups/WAL/filesystem remnants are not a promise of secure erasure; keep
backups restricted and apply the operator's retention policy.

Prepare the source in the isolated worktree, run the full CI/browser suite,
then back up all four live SQLite databases with the online backup API and
check their integrity. Rehearse migration plus production smoke on a separate
copy. Compare pre-migration SHA-256 values with the migrated credential rows;
never print credentials.

For activation, briefly stop bookmarks.service before merging verified source
and migrating live storage. This prevents the old plaintext-only process from
handling a partially upgraded account. Start the new service immediately after
migration; compile/copy assets before the stop and retain older asset digests.
Do not deploy by changing views beneath the live, older controller classes.

A pre-migration failure can restart the old source. After successful hashing,
keep a release that understands digests and forward-fix application problems;
a source downgrade to the old plaintext-only authenticator would disable API
clients. Do not restore a database backup over newer user writes without an
explicit decision about data loss.

See [the product roadmap](PRODUCT_PLAN.md) for MFA and other remaining work.
References: [OWASP REST security](https://cheatsheetseries.owasp.org/cheatsheets/REST_Security_Cheat_Sheet.html)
and [cryptographic storage](https://cheatsheetseries.owasp.org/cheatsheets/Cryptographic_Storage_Cheat_Sheet.html).
