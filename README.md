# Bookmarks

[![CI](https://github.com/Alexandru2984/ruby/actions/workflows/ci.yml/badge.svg)](https://github.com/Alexandru2984/ruby/actions/workflows/ci.yml)

A fast, self-hosted bookmark manager built with Ruby on Rails 8 and Hotwire.
Save a URL and the app does the rest: page title, description and favicon are
fetched in the background, everything is tagged, searchable and yours.

## Features

- **Accounts** — session-based authentication (Rails 8 authentication
  generator), sign-up, password reset by email, rate-limited auth endpoints.
- **Bookmarks** — per-user, validated and normalized URLs (`example.com`
  becomes `https://example.com`, non-HTTP schemes are rejected), duplicate
  protection per user backed by a unique index.
- **Automatic metadata** — a Solid Queue background job fills in the page
  title, description and favicon. Fetching is SSRF-hardened: private,
  loopback and link-local hosts are refused, redirects are re-validated hop
  by hop, and responses are time- and size-capped.
- **Tags** — comma-separated input, per-user namespace, one-click filtering,
  orphaned tags are pruned automatically.
- **Search & organization** — full-text-ish search across title/URL/
  description, favorites, soft archiving, visit tracking (click-throughs are
  counted atomically), four sort orders, pagination with Pagy.
- **Import & export** — import bookmarks HTML from Chrome/Firefox/Safari
  (tags, descriptions and original dates preserved, duplicates skipped);
  export everything as JSON, CSV or standard bookmarks HTML. Exports
  round-trip through the importer.
- **Reading workspace** — a read/unread queue, private notes (never included
  in public sharing or RSS), note/tag search, recent-visit sorting, bulk reading
  actions, and rediscovery of saved links. JSON/CSV export includes notes and
  reading state; browser-compatible HTML exports the public bookmark fields.
- **Two-step sign-in** — optional authenticator-app (TOTP) verification with a
  QR setup page, ten single-use recovery codes, replay protection, a shared
  failure budget with temporary lockout, and fresh-code confirmation for
  password changes and API key issuance. Enabling, disabling or replacing
  recovery codes revokes other sessions and API keys; password resets by email
  keep the second factor.
- **Account controls** — sessions expire after 30 days; view/revoke devices,
  sign out other sessions, and change passwords using the current password.
  Password changes and resets revoke API access and previous sessions.
- **Interaction** — full mobile navigation, persistent light/dark/system themes,
  compact view, select all, keyboard shortcuts (`/`, `N`, `?`), and accessible
  focus, reduced motion, labels and skip navigation.
- **UI** — server-rendered Hotwire UI with Turbo Streams (favorite toggle),
  Stimulus (clipboard copy, dismissible flash), Tailwind CSS with automatic
  dark mode, contextual empty states.
- **Bookmarklet** — a drag-to-toolbar "Save to Bookmarks" button (on the
  Settings page) that opens a prefilled save window from any page.
- **JSON API** — token-authenticated `/api/v1` for browser extensions and
  scripts: list/search/create/update/delete bookmarks, per-token rate limiting,
  separate named keys managed from Settings. Keys are hashed, displayed only
  once, read-only or read/write, individually revocable/rotatable, and optionally
  expire. Creation/rotation require current-password confirmation.
- **Dead link detection** — a recurring Solid Queue job checks every active
  bookmark daily (HEAD with GET fallback, SSRF-guarded) and flags broken
  ones with a badge and a dedicated filter.
- **Bulk actions** — select any number of bookmarks and favorite, archive,
  restore or delete them in one go.
- **Public sharing** — opt-in secret link (`/shared/:token`) exposing your
  favorites read-only, with an RSS feed for subscribers; rotate or disable
  the link at any time.
- **Stats** — a personal dashboard: totals, monthly activity chart, top
  tags and most-visited bookmarks.

## Stack

| Layer      | Choice                                                    |
| ---------- | --------------------------------------------------------- |
| Framework  | Ruby on Rails 8.1 (Ruby 3.3)                               |
| Database   | SQLite (WAL) — also backs cache, jobs and cable via Solid Cache/Queue/Cable |
| Frontend   | Hotwire (Turbo + Stimulus), Tailwind CSS 4, importmap — no Node build step |
| Web server | Puma (+ Thruster for HTTP caching/compression in containers) |
| Background | Solid Queue                                                |
| Testing    | Minitest: model, controller, job, service and system tests (Capybara + headless Chrome) |
| Quality    | RuboCop (rails-omakase), Brakeman, bundler-audit, importmap audit — all wired into GitHub Actions CI |

## Getting started

```bash
bin/setup            # installs gems, prepares the database, starts the app
```

or step by step:

```bash
bundle install
bin/rails db:prepare
bin/rails db:seed    # optional: demo user demo@example.com / password123
bin/dev              # server + Tailwind watcher (Procfile.dev)
```

## Tests & checks

```bash
bin/rails test          # unit + integration
bin/rails test:system   # browser tests (needs Chrome)
bin/rubocop             # style
bin/brakeman            # static security analysis
bin/bundler-audit       # known-vulnerable gems
bin/ci                  # local checks, isolated test DB and browser flows
```

## API

Create a key on the Settings page, choose the minimum permissions your client
needs, and copy it immediately (it cannot be displayed again). Choose **Read and
write** for the create/update/delete examples below; read-only keys return 403
for those operations. Then:

```bash
# List (supports q, tag, filter=unread|read|favorites|broken|archived|all, sort, page)
curl -H "Authorization: Bearer $TOKEN" https://your-host/api/v1/bookmarks

# Save (title/description/favicon are fetched in the background if omitted)
curl -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
     -d '{"bookmark":{"url":"example.com/article","tag_list":"reading, later"}}' \
     https://your-host/api/v1/bookmarks

# Update (notes remain private; read is a boolean)
curl -X PATCH -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
     -d '{"bookmark":{"notes":"My takeaways","read":true}}' \
     https://your-host/api/v1/bookmarks/1

# Delete
curl -X DELETE -H "Authorization: Bearer $TOKEN" https://your-host/api/v1/bookmarks/1
```

Responses are JSON; errors come back as `{ "error": … }` or
`{ "errors": [...] }` with conventional status codes (401/404/422/429).

## Configuration

All optional, via environment variables:

| Variable | Purpose |
| -------- | ------- |
| `APP_HOST` | Canonical public host, mailer links and default allowed Host (default `ruby.micutu.com`) |
| `APP_HOSTS` | Optional comma-separated additional allowed Hosts behind your trusted HTTPS proxy |
| `SMTP_HOST` / `SMTP_PORT` / `SMTP_USERNAME` / `SMTP_PASSWORD` | Outgoing email; without `SMTP_HOST`, password reset mails are not delivered |
| `MAILER_FROM` | From address for outgoing email |
| `DISABLE_SIGNUPS` | Set to any value to close registration (existing users unaffected) |
| `MAX_BOOKMARKS_PER_USER` | Per-account bookmark cap (default 10000); imports stop at the cap |
| `SMTP_TLS` | `starttls` (default on 587, required, never downgraded), `tls` (default on 465) or `none` for a local relay |
| `SOLID_QUEUE_IN_PUMA` | Run background jobs inside Puma (single-server setups) |

## Architecture notes

- `app/services/url_metadata.rb` — defensive HTTP client + HTML metadata
  parser used by `FetchBookmarkMetadataJob`. Never overwrites user-provided
  fields; retries transient network failures, gives up on permanent ones.
- `app/services/bookmark_import.rb` / `bookmark_export.rb` — the
  NETSCAPE-Bookmark-file-1 format in both directions; import is capped at
  1000 links and 5 MB per file and rate limited.
- `Bookmark#register_visit!` — visit counting is a single SQL `UPDATE … SET
  visits_count = visits_count + 1`, so concurrent clicks don't lose counts
  and `updated_at` stays meaningful.
- Tag names are normalized (`" Ruby  On Rails "` → `"ruby on rails"`) and
  unique per user; join rows carry a composite unique index.
- All bookmark queries go through `Current.user`, enforced by controller
  scoping and covered by cross-tenant tests (404 on other users' records).

## Deployment

The app is 12-factor-ish and containerizable (`Dockerfile` + Kamal config in
`config/deploy.yml`), but any way of running Puma works. A minimal systemd
setup:

```ini
[Service]
WorkingDirectory=/path/to/app
Environment=RAILS_ENV=production
Environment=SOLID_QUEUE_IN_PUMA=true   # run jobs inside Puma (single-server setup)
ExecStart=/path/to/app/bin/rails server
Restart=always
```

On each deploy:

```bash
bundle install
bin/rails db:migrate
bin/rails assets:precompile
systemctl restart <your-service>
```

`SOLID_QUEUE_IN_PUMA=true` makes Puma supervise Solid Queue (see
`config/puma.rb`), which is the simplest way to get background jobs —
metadata fetching — running on a single server. Split out `bin/jobs` onto a
dedicated process/host when load grows.

## Product audit and release

The [product plan](docs/PRODUCT_PLAN.md), [security audit](docs/SECURITY_AUDIT.md)
and [release notes](docs/RELEASE.md) describe delivered changes, remaining risks
and operational checks. The public product page is `/about`;
only this page appears in `/sitemap.xml`. Private libraries, sharing tokens,
settings and API responses carry noindex and no-store headers.

Production assumes an HTTPS-terminating reverse proxy and enables secure
cookies and Host validation. Restrict direct Puma access to loopback. The
application CSP permits nonce-bearing scripts and uses local monograms so
opening a library does not send favicon requests to bookmarked sites.

The supported build target is Ruby 3.3.13, including the Docker image. Updating
`.ruby-version` does not update an already installed VPS interpreter; validate
its distribution security patches or upgrade it separately.

Browser tests use separate test asset URLs and credentials, even if this
checkout also contains compiled production assets. Use `CHROME_NO_SANDBOX=1`
only on a host where Chromium cannot use its sandbox. `bin/ci` sets `RAILS_ENV`
to `test`; it never prepares the production database. GitHub Actions also
checks production asset compilation without production secrets. Local results
do not imply a remote CI run; no workflow runs until the commits are pushed.

### API key upgrade

Existing bearer values continue to work after their conversion to hashes. The
live legacy column is cleared and hidden from the User model. Migrated keys
retain read/write access and no expiration, matching their previous behavior.
New accounts have no API keys until the owner explicitly creates one.

New keys default to read-only access and 90-day expiration. Settings show only
the final four characters, permissions, expiry and approximate last use (writes
at most once per 15 minutes). Read keys can read private notes; protect them as
credentials. Read-only writes return 403, expired/revoked keys return 401, and
rate limits are shared across the account's keys. Password changes/resets revoke
all keys. Rotation keeps a key's existing permissions and expiry.

The one-time reveal is returned directly to the browser, never placed in flash,
a session cookie or a server cache. The reveal page has no analytics and its
CSP allows only same-origin scripts/connections. API management is a browser
session feature; it is not exposed to bearer-only API clients.

The migration intentionally cannot reconstruct plaintext credentials on
rollback. Read [the credential release procedure](docs/API_CREDENTIALS.md)
before deployment. Older backups may still contain legacy plaintext and must
remain restricted under the operator's retention policy.
