# Security audit — 2026-11-17

Scope: repository, locked dependencies, Rails application behavior, readable VPS
service/proxy configuration, isolated production-mode checks and public HTTP
smoke checks. This is not a guarantee that no vulnerabilities remain. No attack
traffic, live-account test mutations or outbound emails were used.

## Corrected findings

- **Outbound request memory/SSRF:** response bodies are streamed, capped before
  buffering, and covered by an overall deadline. Redirect/error/link-check
  bodies are not downloaded. DNS is bounded; connections pin a validated IP
  and ignore proxy environment variables. Private/special IPv4/IPv6 addresses,
  credentials in fetched URLs and non-web ports are rejected on every hop.
- **Transport and ingress:** production assumes the trusted TLS proxy, forces
  HTTPS, validates allowed Hosts and sets Secure authentication cookies. Only
  X-Forwarded headers determine the client address; the project vhost replaces
  client-supplied chains and clears Forwarded. Puma remains bound to loopback.
- **Browser protection:** nonce CSP disallows inline script handlers, objects,
  frames and arbitrary form destinations. Local monograms avoid remote favicon
  requests. Private responses use no-store, no-referrer and noindex. Analytics
  is absent from settings, reset and secret-share pages. Turbo snapshots are
  disabled for private-page history caching.
- **Accounts:** blank reset submissions do not alter credentials or sessions.
  Valid reset/password changes revoke API credentials and prior sessions.
  Sessions expire server-side after 30 days; device revocation is owner-scoped.
  Password changes require the current password. Login/logout rotate session
  state and return destinations use internal paths.
- **Data boundaries:** bookmark/API/device mutations remain account-scoped;
  private notes are excluded from public HTML/RSS. API responses are no-store.
  Bulk selection is bounded; browser creation and authenticated API usage are
  account-limited. Invalid pagination yields a client error. Browser mutations
  still require CSRF tokens.
- **Exports:** CSV neutralizes formula-leading text; HTML escapes user input.
  Notes/reading state are exported only through owner-authenticated JSON/CSV.
- **Logs:** bookmark payloads, private notes, URLs, searches and credentials are
  filtered. Normal request/instrumentation secret paths are masked; redirect destinations are hidden
  without changing response URLs. The dedicated Nginx access format excludes
  query strings/referrers and masks reset/share paths. Existing historical and
  operational error logs/exception messages still require restricted access and retention.
- **Verification/CI:** test credentials, databases and asset paths are isolated
  from production. Workflow credentials are read-only and not persisted;
  actions are pinned to immutable SHAs. CI includes updated advisory checks,
  Brakeman, lint, unit/integration tests, browser tests and an asset build.

## Dependency advisory correction

The initial local Ruby advisory database was stale. Refreshing it revealed
**60 unique package/advisory matches in 15 gems**, including optional Rails
components that this application does not use. This count describes vulnerable
versions, not 60 confirmed exploitable paths in this application. All flagged
gems were upgraded without suppressing advisories.

| Gem or component | Previous | Patched locked version |
| --- | --- | --- |
| actionmailbox, actionpack, actionview, activestorage, activesupport | 8.1.4 | 8.1.4.1 |
| addressable | 2.9.0 | 2.9.2 |
| crass | 1.0.7 | 1.0.8 |
| loofah | 2.25.2 | 2.25.3 |
| msgpack | 1.8.3 | 1.8.7 |
| net-ssh | 7.3.3 | 7.3.10 |
| nokogiri | 1.19.4 | 1.19.7 |
| puma | 8.0.2 | 8.0.4 |
| rack | 3.2.6 | 3.2.8 |
| rails-html-sanitizer | 1.7.1 | 1.7.2 |
| sqlite3 | 2.9.6 | 2.10.2 |

The rest of Rails is aligned to 8.1.4.1. Separately, the application now loads
explicitly locked **Resolv 0.3.2**, replacing the host's default Resolv 0.3.1.
The final updated dependency scan has **zero advisory matches**. Brakeman has
zero warnings/errors and one pre-existing, documented intentional redirect
suppression: visiting an owned bookmark redirects to its validated HTTP URL.

The VPS uses Ubuntu package `ruby3.3 3.3.8-2ubuntu3.1`, the configured APT
candidate. Ubuntu backports security fixes, so its upstream version alone is
not proof of exposure. The build/CI/container target is Ruby 3.3.13. A shared
VPS interpreter upgrade was not performed; further interpreter/backport review
remains separate from the corrected Resolv dependency.

## Remaining work and limits

1. **Credential storage — resolved in the follow-up release:** API credentials
   are now hashed, named, scoped, individually rotatable/revocable and optionally
   expiring, with one-time display and password-confirmed issuance. Legacy
   bearer values were preserved through digest migration. See
   [API_CREDENTIALS.md](API_CREDENTIALS.md); older backups remain restricted.
2. **Account assurance:** add passkeys/MFA, optional verified email and step-up
   authentication for credential/sharing administration. SMTP delivery was not
   tested against a real recipient.
3. **Operations:** the release backup uses SQLite's online backup API and
   integrity checks. The production-mode smoke uses a separate copy of all four
   databases; it refuses live storage without a dedicated marker. Off-host
   backup delivery, scheduled restoration drills and alerting remain follow-up.
4. **Ingress:** the project's Nginx vhost is checked locally. Cloudflare account
   permissions, WAF rules and the complete externally managed tunnel routing
   were not independently verified. Shared-host loopback trust is also a
   broader VPS concern.
5. **Capacity:** no production load test was run. Large exports and substring
   search still need streaming/indexing work and measured limits. Add library
   quotas/job budgets before opening high-volume public registration.
6. **Legacy data:** no bulk cleanup of user records or historical logs was
   performed. New constraints do not prove all legacy records are sanitized.

No production secrets were printed or committed. A targeted scan found no
private-key/GitHub-token/AWS-key/literal-master-key patterns in tracked files;
no history entries for `.env`, `.env.production` or `config/master.key` were
found. This is a targeted check, not a full forensic secret scan of every
historical blob.

## Primary references

- [Rails security guide](https://guides.rubyonrails.org/security.html)
- [Rails RemoteIp advisory](https://github.com/rails/rails/security/advisories/GHSA-2gff-2mmg-m73p)
- [Rack multipart memory advisory](https://github.com/rack/rack/security/advisories/GHSA-5v64-555j-wjxm)
- [Ruby 3.3.13 / Resolv security fixes](https://www.ruby-lang.org/en/news/2026/10/23/ruby-3-3-13-released/)
- [Ubuntu Ruby security backports](https://ubuntu.com/security/notices/USN-8478-1)
- [GitHub Actions security guidance](https://docs.github.com/en/enterprise-cloud%40latest/actions/reference/security/secure-use)

## Verified release result

- Local `bin/ci`: **177 tests / 630 assertions**, plus **4 browser scenarios /
  51 assertions**, all passing. Browser coverage includes 320, 390, 768 and
  1440 px, navigation, theme persistence, compact view, selection after Turbo
  updates and keyboard interaction.
- Production asset compilation succeeded without reading production secrets.
- All four SQLite backups passed integrity checks; migrations and a complete
  authenticated smoke passed on an isolated production-mode database copy.
- The live additive migration completed, bookmarks.service restarted, and
  Nginx accepted/reloaded the dedicated vhost configuration.
- Local and public HTTPS checks passed for health, login, about, robots,
  sitemap and unauthorized API access. Public login responses have Secure
  cookies, exactly one nonce CSP, no-store, no-referrer and noindex.
- The Solid Queue supervisor/worker processes are present after restart.
  The isolated check copy was removed; the root-only release backup remains.
- No push was performed. Remote GitHub CI has not been run for these commits.

## Credential follow-up verification

The 07:05 release on 2026-11-17 resolved plaintext credential storage in the
active database. The old column remains null and is ignored by User. New
accounts do not receive automatic keys. Read-only credentials are checked
before API mutation actions; all credentials share the account rate limit.
The one-time reveal page has no analytics and restricts scripts/connects to
self. Password resets/changes revoke all keys, not just one legacy value.

Local CI passed 198 unit/integration/migration tests and five browser scenarios.
The migration was rehearsed against a separate production database copy and
verified against a fresh pre-stop backup after live activation. Rollback cannot
reconstruct plaintext and must retain digest-aware authentication. Narrow
header overflow was also corrected with stricter 320–1440 px browser checks.
MFA/passkeys, off-host backup/restore drills and the other limits above remain
follow-up work; this release does not claim to complete those controls.

## Follow-up hardening — 2026-11-18

| Finding | Risk | Fix |
| --- | --- | --- |
| No per-account bookmark cap while sign-up is open | Five 1000-link imports per minute let one account queue unbounded metadata fetches and daily link checks against third-party hosts. | `MAX_BOOKMARKS_PER_USER` (default 10000) enforced on create, API and import. |
| Daily link checks fan out per bookmark | The same URL saved by many accounts, or many URLs on one host, produced a burst of requests to one site at 04:30. | One check per distinct URL; requests to the same host are spaced 10 s apart; results apply to every active bookmark with that URL. |
| Opportunistic SMTP STARTTLS | `enable_starttls_auto` silently continues in plaintext if an attacker strips STARTTLS, exposing the SMTP password. | STARTTLS is required on 587, implicit TLS on 465; verified the provider offers TLS 1.3 with a valid certificate. |
| Duplicate, conflicting HSTS headers | Rails (2 years) and Nginx (1 year) both sent `Strict-Transport-Security`; only the first is honored and the policy was ambiguous. | The project vhost hides the upstream header and sends one policy. |
| Imported `ADD_DATE` accepted any value | A crafted file could pin entries to the top of "Newest" indefinitely. | Dates outside 1990..now are ignored; millisecond/microsecond stamps are converted. |
| Expired sessions were never deleted | Rows for sessions past their 30-day lifetime (with IP/user agent) accumulated forever. | Daily recurring cleanup. |
| Development read the production key mount | `bin/rails` in development failed (empty placeholder) or could read the real key. | Separate development credentials, as already done for tests. |

Accepted risk: registration reveals whether an email address already has an
account ("has already been taken"). Avoiding this needs email-verified
sign-up; keep `DISABLE_SIGNUPS` set if the instance is private.

### Incident: browser form posts rejected (2026-11-18, ~01:30–02:05 EET)

`Referrer-Policy: no-referrer` makes browsers serialize the `Origin` of native
form submissions as `null`, and Rails' origin-based CSRF check rejects them.
Turbo's `fetch` submissions were unaffected, which hid the problem until the
two-step release disabled Turbo on authentication and settings pages: from
then on real browsers could not sign in. Tests run with CSRF disabled and the
smoke script sends no `Origin`, so neither caught it; a headless Chrome probe
against production did. Fix: `Referrer-Policy: same-origin` in Rails and the
vhost (no referrer is still sent to other sites), a browser test with CSRF
protection enabled, and a release check that rejects `no-referrer`.

## Attack-surface review — 2026-11-18 (second round)

| Finding | Risk | Fix |
| --- | --- | --- |
| Unused frameworks left public endpoints | `require "rails/all"` mounted Active Storage direct uploads and disk service, Action Mailbox ingresses and the conductor (403 in production) although the app has no attachment or inbound-mail tables. Each is code reachable from the internet with no product value. | Only the frameworks in use are loaded; the routes no longer exist (404 verified in production). The unused image-processing gems were removed. |
| `/cable` websocket endpoint mounted with a weaker sign-in check | The connection accepted any session id, including expired sessions and password-only sessions still waiting for a second factor. No channel exists, so nothing could be read, but it held long-lived connections for no purpose. | `/cable` is not mounted; the connection now applies the same expiry and two-step rules as browser sign-in (tested). |
| Import preview as a new write-capable path | Previewing a file must not save, lock the database or enqueue outbound requests. | The preview is a read-only dry run (validation only, no transaction), rate-limited separately, CSRF-protected with the page token, and checked by the release smoke. |
| Undo button driven by flash | A flash that carried a path could become an open redirect or arbitrary action. | The flash names one of two allowed reversals and a numeric id; the controller still scopes the record to its owner. |
