# Product and security plan

Audit date: 2026-11-17. Product: self-hosted, multi-user bookmark manager,
Rails 8.1.4, Hotwire, Tailwind 4, SQLite and Solid Queue.

## Working rules

- Local commits after each completed stage, using the repository owner's
  existing Git identity. No generated contributor/co-author attribution.
- No push. Never run tests, seeds or destructive migrations on production.
- The production systemd service uses this checkout, but bind-mounts separate
  storage under `/var/lib/bookmarks`. Code commits do not deploy cached Ruby
  classes. Deployment needs migrations, compiled assets and a service restart.
- Do not change shared Nginx/Cloudflare configuration for unrelated sites.

## Delivery stages

1. **Audit and reliable verification:** document findings, isolate test
   credentials, establish a passing baseline.
2. **Security foundation:** bound outbound HTTP at the network read, disable
   implicit HTTP proxies, constrain remote ports/addresses, protect credentials,
   enforce HTTPS/host checks, add a nonce CSP, prevent private-page caching and
   referrer leakage, harden password reset and CSV exports.
3. **Account security:** expiring sessions, view/revoke individual sessions,
   sign out other devices, authenticated password change with current-password
   verification and revocation of sessions/API access after password reset.
4. **Reading workspace:** read/unread queue, private notes, search including
   notes/tags, bulk reading actions, rediscover saved links, recent-visit sorting,
   update API, preserved filters and robust pagination.
5. **Mobile and interaction:** usable navigation at narrow widths, clear visual
   hierarchy, theme selection, keyboard shortcuts, select all, correct selection
   after Turbo replacement, accessible focus/labels, touch targets, empty states.
6. **SEO and CI last:** private content excluded from indexing, useful page
   metadata, constrained CI permissions/concurrency, browser checks and assets
   built before system tests; document checks and release procedure.

Each stage must pass relevant regression checks before its commit. Features
that introduce public exposure must have cross-account and privacy tests.

## Evidence and initial findings

| Priority | Finding | Evidence / impact | Planned action |
| --- | --- | --- | --- |
| High | Unbounded remote response bodies | `UrlMetadata#perform_get` buffers the full body before `byteslice`; link checker GET also downloads everything. A malicious bookmarked site can exhaust the 1 GB service budget. | Stream and cap bytes before buffering; deadline for the whole operation. |
| High | Transport security disabled at application level | `force_ssl` and `assume_ssl` commented out; public HTTPS response on 2026-11-17 sets `_bookmarks_session` without `Secure`. | HTTPS proxy mode, secure auth cookies, host allowlist. |
| High | Blank password reset and incomplete credential revocation | Reset permits empty attributes with `allow_nil` password validation, then clears sessions; existing API token remains usable after real reset. | Require a nonblank password; transactional password/session/API revocation. |
| Medium | Sessions never expire on the server | Signed permanent session cookie; DB lookup only by ID. | Enforce absolute lifetime and offer device revocation. |
| Medium | Private pages and shared links lack explicit cache/referrer policy | Default `private, must-revalidate` permits browser storage; settings contain API and sharing tokens; third-party analytics run on reset/share pages. | `private, no-store`, no-referrer, noindex, suppress analytics on secret-bearing pages. |
| Medium | Outbound transport uses ambient proxy settings and arbitrary ports | Default `Net::HTTP.new` can honor proxy environment variables, weakening address pinning; public hosts can expose non-web services. | Explicit no-proxy, web ports only, reject userinfo, block special IPv6 ranges. |
| Medium | CSV formula injection | User/remote titles, descriptions and tags are emitted without spreadsheet escaping. | Neutralize formula prefixes and test adversarial payloads. |
| Medium | CSP is supplied only by shared Nginx configuration | Public CSP allows inline scripts and denies external favicons; application CSP commented out; inline event handlers present. | Nonce CSP in Rails; replace handlers with Stimulus; use local monograms for privacy and CSP compatibility. |
| Medium | Resource and input limits incomplete | Unlimited bulk ID list; no write throttle on bookmark creation; malformed/out-of-range pagination can produce errors. | Bound input, account-based throttles, graceful pagination errors. |
| Medium | Runtime patch level behind supported security releases | VPS Ruby 3.3.8; official Ruby release list includes 3.3.13 with security fixes. Gem audit alone does not assess the interpreter; the installed Ubuntu package has distribution backports, which must be considered before inferring exposure from its version. | Separate runtime upgrade/restart with rollback and smoke checks. |
| Operational | Test suite attempts to read root-owned production key | Initial `bin/rails test` fails with EACCES from `config/master.key`. | Use separate test credential paths, no production secrets. |
| Operational | Shared proxy and tunnel trust not fully verified | Nginx forwards `$proxy_add_x_forwarded_for`; tunnel config is not readable as the checkout owner. | Review the exact ingress/trusted-proxy chain before changing IP trust; do not assume headers prove client identity. |
| Product | Navigation hides Stats/Import on mobile | `hidden sm:inline` without alternative mobile menu; crowded header/actions. | Mobile menu with full navigation, responsive card actions. |
| Product | Organization is limited | Favorites/archive exist; no reading state, private notes, rediscovery or account device controls. | Stages 3–5. |

Existing strengths: owner-scoped controllers and API; HTTP-only URL validation;
unique per-user URL/tag indexes; CSRF for browser mutations; auth/import rate
limits; DNS pinning and per-hop redirect validation; escaped server-rendered
HTML; opt-in revocable sharing; isolated production service with loopback bind,
read-only source, no capabilities and bounded memory/tasks.

Initial scanners using the then-local advisory database: Brakeman 8.1.0 reports zero warnings with one existing,
documented intentional bookmark redirect suppression. Bundler Audit reports no
known vulnerabilities. These checks do not prove absence of logic flaws.

## Later roadmap

Ranked follow-up work after the foundation, with its own acceptance criteria:

- Collections and saved searches: private ownership, tag intersection, counts,
  bulk moves; optionally explicit collection sharing independent of favorites.
- Browser extension and mobile share target: scoped/revocable API credentials,
  duplicate preview, one-tap save, no offline caching of private data by default.
- Tag management: rename/merge, usage counts, bulk tag operations, suggestions.
- Reading goals and weekly digest: opt-in reminders, delivery preferences,
  unsubscribe, working SMTP and queue monitoring before enabling email.
- Import preview and JSON restore: bounded parsing, progress, dry run,
  rollback/error report and full fidelity of private notes and reading state.
- Link repair center: manual recheck with cooldown, HTTP status history,
  metadata refresh, redirect suggestions that never overwrite URLs silently.
- Optional full-text index when measured library size justifies it; do not
  claim the current LIKE search scales without load measurements.
- Passkeys/MFA and scoped hashed API tokens with a migration/rotation plan.
- Automated consistent SQLite backups, off-host encrypted copies, retention,
  restoration drill and verified queue/mail/uptime monitoring.
- Public opt-in profile/collection landing pages, canonical URLs, social cards,
  sitemap containing only explicitly public pages, privacy-preserving analytics.

## Sources and audit boundary

- Rails security guide: https://guides.rubyonrails.org/security.html
- Ruby security releases: https://www.ruby-lang.org/en/downloads/releases/
- Ruby 3.3.13: https://www.ruby-lang.org/en/news/2026/10/23/ruby-3-3-13-released/

Code, repository configuration, readable service/vhost files and a non-mutating
public HTTP response were inspected. No live user data was read, no attacks
were sent to production, and Cloudflare account controls, SMTP delivery,
backup restoration and the unreadable tunnel configuration remain unverified.

## Delivery update

The initial local dependency advisory database was stale. Updating it found
60 unique package/advisory matches across 15 locked gems (many optional Rails
components are not enabled here). All flagged dependencies were upgraded;
see [SECURITY_AUDIT.md](SECURITY_AUDIT.md) for the final versions and limits.
This supersedes the initial dependency scan, not the code findings above.

Ubuntu's installed Ruby package is `3.3.8-2ubuntu3.1`, the current candidate in
the configured repositories, with security backports documented in USN-8478-1.
The application now explicitly depends on patched Resolv 0.3.2, rather than
the host's Resolv 0.3.1. Upstream runtime/build target is Ruby 3.3.13; changing
the shared VPS interpreter is outside this application release.

Stages 1–6 are implemented. The broader roadmap is follow-up work, not a claim
that every proposed feature or operational control is already delivered.

## API credential follow-up

The follow-up release adds hashed, individually named API credentials with
read-only/read-write permissions, expiry, per-key rotation/revocation,
account-wide revocation, last-use metadata and password-confirmed issuance.
Legacy bearer values are migrated unchanged; new accounts opt in to API access.
See [API_CREDENTIALS.md](API_CREDENTIALS.md) for compatibility, rollout and
irreversible-migration details. MFA/passkeys and off-host backups remain open.

Strict viewport tests also exposed narrow-header overflow that mobile viewport
expansion had masked. The compact menu now fits 320 px and full navigation
waits until the larger breakpoint. Non-production browser runs omit analytics.

## Second product round — 2026-11-18

Delivered from the later roadmap and released as `20261118-144816`:

- **Import preview and JSON restore:** choosing a file shows a dry run (new,
  already saved, invalid, over limit, what will be restored, a sample). JSON
  exports now round-trip notes, reading state, favorites, archive, visits,
  collections and pending reminders. One run saves at most 500 bookmarks
  (measured about 6 s on this host without YJIT); importing the same file
  again continues, because duplicates are skipped.
- **Tag suggestions:** a combobox for the tag being typed plus one-tap chips
  for the ten most used tags.
- **Snooze:** tomorrow, in 3 days, next week or next month. Snoozed links
  leave the default and To read views, appear under Snoozed, and come back in
  a "Back from snooze" panel until read or dismissed. The API still lists
  them, with `snoozed_until`.
- **Undo** for archiving and snoozing, from the confirmation message.

Still open: email digests (need verified SMTP delivery and preferences),
passkeys, a full-text index once library sizes justify it, and a background
import for very large files (the current limit keeps requests short instead).
