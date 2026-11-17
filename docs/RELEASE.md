# VPS release notes

This checkout is used directly by `bookmarks.service`. Its source is read-only
inside the service; persistent storage is bind-mounted from
`/var/lib/bookmarks/storage`, runtime files from `/run/bookmarks`, and the
production key from `/etc/bookmarks/master.key`. Running development/test
commands outside that namespace does not access the live database.

## Verified release procedure

1. Run `CHROME_NO_SANDBOX=1 PARALLEL_WORKERS=2 bin/ci` on this VPS; omit
   `CHROME_NO_SANDBOX` on systems with a working Chromium sandbox. Verify the
   updated advisory database, style/security scans and both test suites.
2. Compile assets as the checkout owner using
   `RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bin/rails assets:precompile`.
   Do not clobber old digests while an existing process/browser still uses them.
3. Back up **all four live SQLite databases** with SQLite's online backup API,
   then run `PRAGMA quick_check` on the copies. Preserve the vhost and release
   source ID. Do not copy only the main DB file while WAL writes are active.
4. Copy the database backups into a separate directory owned by bookmarksapp,
   add `.release-check` **only to that copy**, and run the migration and
   `bin/rails runner --skip-executor script/production_smoke.rb` through a
   transient systemd unit with `BOOKMARKS_ISOLATED_SMOKE=1`. Bind that copy to
   the checkout's storage path and a separate runtime directory to tmp; inherit
   the production environment file/key. Do not mount live storage for the smoke
   script. No worker runs in the smoke unit; queued sample jobs stay in the copy.
5. Commit the verified source locally. No push is part of this procedure.
6. Apply the additive migration against live storage in the same systemd mount
   layout, then restart bookmarks.service. Check local health immediately.
7. Install `deploy/nginx/ruby-bookmarks-privacy.conf` into `/etc/nginx/conf.d/`
   and the project vhost into `/etc/nginx/sites-available/ruby.micutu.com`.
   Pre-create its access log with mode 0640 and the normal Nginx ownership.
   Run `nginx -t` before reload. Restore the saved vhost/remove the new dedicated
   config if validation fails; do not reload invalid configuration. Shared
   security headers and other sites are not edited.
8. Verify public `/up`, `/session/new`, `/about`, `/robots.txt`, `/sitemap.xml`,
   secure cookies, a single nonce CSP, no-referrer and no-store. Confirm the
   worker/supervisor processes remain active. Check logs for startup failures.
   Remove the isolated check copy after the successful release; retain the
   root-only backup according to the operator's retention policy.

The release backup is under
`/var/backups/bookmarks/release-20261117-01` (root-only). It includes verified
copies of the four pre-migration databases and the prior project vhost. The
pre-work source baseline is `59da158`; the two local security commits already
present at task start were retained.

## Rollback

Prefer rolling back application source and rebuilding its assets while leaving
live data intact: this migration only adds nullable columns and an index, so
the previous application can tolerate the additional schema. Restart and smoke
check the restored release. Restore the saved vhost and validate Nginx before
reload if reverting ingress changes.

Restoring a database backup discards writes made since it was taken. Stop all
writers and obtain an explicit decision about those writes before any database
restore. Never reset or seed production as part of a code rollback.

The checked-in Ruby/Docker target is 3.3.13; the installed shared Ubuntu
interpreter remains 3.3.8-2ubuntu3.1 with distribution security backports. The
application explicitly uses Resolv 0.3.2. CI on GitHub has not run for these
local commits because they have not been pushed.

## Activation result

Activated on 2026-11-17 at approximately 05:55 Europe/Bucharest. The additive
migration completed successfully and both bookmarks.service and Nginx are
active. Local/public health and header checks passed. The supervisor and
worker processes are running. The isolated database copy has been removed.

Validation: local CI passed 177 unit/integration tests (630 assertions), four
browser scenarios (51 assertions), style and security scans. Production-mode
smoke and production assets passed. The application changes are in local Git
commits using the owner's existing author/committer identity; no co-author
trailers or remote push were added.

## API credential activation — 2026-11-17, 07:05 Europe/Bucharest

The isolated source branch was merged by fast-forward with the old service
stopped. All four databases were consistently backed up and integrity-checked
before the one-way credential migration, then the new service was started.
Existing credential digests matched the final pre-migration backup; legacy
plaintext fields are empty and foreign keys valid. Public checks and background
workers are healthy. No Nginx changes were needed for this release.

Backup: `/var/backups/bookmarks/release-20261117-api-final` (root-only).
The previous source is `936d47b`. Local CI: 198 tests / 769 assertions and five
browser scenarios / 61 assertions, all passing, plus security/style scans.
See [API_CREDENTIALS.md](API_CREDENTIALS.md) before rollback: an earlier
plaintext-only authenticator cannot authenticate the migrated digests.
The rehearsal storage copy was removed. No push was performed.

## Scheduled encrypted off-host backups

`bookmarks-backup.timer` runs daily at 03:40 (±20 min, catches up after
downtime). The root-owned copy `/usr/local/sbin/bookmarks-backup` of
`script/backup_bookmarks.py` performs, under a hardened oneshot unit:

1. Online SQLite backups of all four databases, `PRAGMA integrity_check` and
   `foreign_key_check` on every copy.
2. A Git bundle of the production checkout (refuses uncommitted changes) plus
   the recovery files: master key, environment file, encrypted credentials,
   service unit and the project's two Nginx files.
3. Upload through the `gdrive-vps-crypt` rclone remote (content and names
   encrypted; the script refuses a destination without that encryption), then
   **download it again, compare SHA-256 and restore it into a scratch
   directory** with a strict tar member allowlist, re-checking every database.
4. Retention: the newest 30 archives remotely and locally
   (`/var/backups/bookmarks/scheduled`, root-only). Only archives matching the
   task's own name pattern are ever pruned.

Status: `sudo cat /var/lib/bookmarks-backup/status.json` and
`journalctl -u bookmarks-backup`. Because the archive includes the master key,
anyone holding both the Drive account and the rclone crypt passwords can read
the data; keep a copy of the crypt passwords outside this VPS, otherwise the
off-host copy cannot be decrypted after a total VPS loss.

Update the installed copy after changing the script:
`sudo install -o root -g root -m 0755 script/backup_bookmarks.py /usr/local/sbin/bookmarks-backup`.

### Restore drill

```bash
sudo mkdir -m 0700 /root/restore && cd /root/restore
sudo runuser -u micu -- rclone cat gdrive-vps-crypt:bookmarks/ruby.micutu.com/<archive> > archive.tar.gz
sudo tar -xzf archive.tar.gz && sudo sha256sum -c <(python3 -c 'import json;m=json.load(open("manifest.json"));[print(v+"  "+k) for k,v in m["sha256"].items()]')
```

Stop `bookmarks.service` before replacing files in `/var/lib/bookmarks/storage`,
keep the replaced databases until the restored service is verified, and restore
ownership `bookmarksapp:bookmarksapp` with mode 0600.

First verified run: 2026-11-18 01:26 EET, 4 databases, upload → download →
restore proof passed.
