# Backend PRD — Doctor Directory Platform

**Version:** 1.2
**Status:** Final for DB design
**Stack:** Next.js (App Router) · TypeScript · PostgreSQL (Neon) · Prisma · TanStack Query · Zustand · shadcn/ui · Better Auth · Zod + React Hook Form
**Scope:** Backend behavior, data flows, authorization, security, and phased feature rollout. UI design is out of scope.

**Language support:** The application is bilingual. Public and authenticated UI, validation messages, emails, notifications, taxonomy labels, SEO metadata, and API error responses must support English and Bangla (`en` and `bn`).

---

## 1. Product Summary

A doctor directory where patients can search and view doctor profiles (specialty, chambers, schedule, consultation fee, credentials, contact). Doctors can self-register and maintain their own profile. Admins seed profiles and control verification. The core trust mechanism is **verification**: a profile is `UNVERIFIED` until an admin approves a doctor's verification request.

**Key product decisions locked in this version:**
- Unverified profiles **are publicly listed**, but clearly display an "Unverified" badge and a precaution message.
- A doctor can have **multiple chambers in Phase 1**.
- Contact fields are **opt-in per field** via a publish flag.
- Booking is **Phase 2**.
- The application supports English and Bangla (`en` and `bn`) across public/authenticated UI, API messages, emails, notifications, taxonomy, and SEO metadata.
- English and Bangla content is stored explicitly; the API must never derive Bangla text by machine transliteration at response time.
- The API and UI use `Accept-Language` or an explicit `lang`/`locale` parameter for localized responses. `en` is the fallback locale.
- Claim proof supports **email match as the fast path**, plus a **manual claim fallback** reviewed by an admin when the profile has no email or the email does not match.

---

## 2. Roles and Permissions

| Role | Description | Key Capabilities |
|---|---|---|
| **Guest** | Unauthenticated visitor | Search, filter, view profiles (verified and unverified, with badges), view published contact fields |
| **Patient** | Authenticated user (Phase 2+) | Everything Guest can do + save doctors, submit reviews (only after a completed booking), manage own bookings |
| **Doctor** | Authenticated user linked to a DoctorProfile | Create/claim own profile, edit own profile fields, manage chambers/schedule/fee, submit verification request, view own analytics (Phase 2+) |
| **Admin** | Platform operator | Create doctor profiles, approve/reject/revoke verification, edit any profile, manage taxonomy, moderate reviews (Phase 2+), view platform analytics |

**Authorization model:** Role is stored on the user record. A `DoctorProfile` has an owner (`userId`, nullable for admin-created unclaimed profiles). A Doctor can only mutate profiles they own. Admin bypasses ownership checks. All authorization is enforced server-side (Route Handlers / Server Actions), never in client components.

### 2.1 Localization and Content Rules

- Supported locales are `en` (English) and `bn` (Bangla).
- Persist localized user-facing content separately, for example `nameEn`/`nameBn`, `bioEn`/`bioBn`, `addressEn`/`addressBn`, and corresponding taxonomy fields.
- Required localized fields must be validated for the locale used to create or update the record. Do not silently publish a record with missing required localized content.
- Public API responses must include an explicit locale and localized fields. When a requested localized field is unavailable, use the configured fallback (`en`) and expose the fallback/locale metadata; do not silently return an empty string.
- Search and filtering must support English and Bangla input, using normalized database fields/indexes appropriate for both scripts.
- Validation messages, auth messages, API errors, emails, notifications, badge labels, precaution messages, and admin review messages must have both English and Bangla variants.
- SEO pages and metadata must provide English and Bangla variants with appropriate canonical and alternate/hreflang links.
- Numbers and dates shown to users must follow locale-aware formatting. Store times and dates in UTC/database types and format only at the presentation boundary.

---

## 3. Core Entities (conceptual — DB design follows)

- **User** — auth identity, role, email, phone
- **DoctorProfile** — public-facing doctor data, verification status, owner link
- **Specialty** — taxonomy (Cardiology, Dermatology, …)
- **Chamber** — a doctor's practice location: address, city/area, schedule, fee, contact publish flags
- **ScheduleSlot** — day-of-week, start/end time, per chamber
- **VerificationRequest** — doctor-submitted request for admin approval, with status and audit trail
- **Booking** (Phase 2) — patient request for an appointment slot
- **Review** (Phase 2) — patient rating/comment tied to a completed booking
- **AuditLog** — who changed what and when

---

## 4. Verification Lifecycle

**States:** `UNVERIFIED` → `PENDING` → `VERIFIED` / `REJECTED`

**Rules:**
1. Any new profile — whether created by a doctor or by an admin — starts as `UNVERIFIED`.
2. A doctor (owner) can submit a **verification request** (`PENDING`). Only one open request per profile at a time.
3. A verification request must include: medical license number, registration authority, specialty proof (document URL), and optionally a government ID.
4. Admin approves → profile becomes `VERIFIED`, request becomes `APPROVED`, `verifiedAt` and `verifiedBy` recorded.
5. Admin rejects → profile returns to `UNVERIFIED`, request becomes `REJECTED` with a reason. Doctor can re-submit.
6. **Admin can directly verify** a profile they created (bypassing a request), but the action is still written to the audit log.
7. **Verification can be revoked** by an admin (e.g., license revoked). Profile returns to `UNVERIFIED`; audit log records the reason.
8. **Public display:** `VERIFIED` profiles show a verified badge. `UNVERIFIED` profiles are listed but carry a visible "Unverified" badge and a precaution message (e.g., "This profile has not been verified by our team. Please confirm credentials independently before booking.").
9. **Concurrency:** approval/rejection must use a conditional update (e.g., `updateMany` with `where: { status: 'PENDING' }`) so two admins cannot both process the same request. If affected rows = 0, return a `409 Conflict`.

**Transitions:**

| From | Action | Actor | To | Side effects |
|---|---|---|---|---|
| UNVERIFIED | submit request | Doctor (owner) | PENDING | Create VerificationRequest, audit log |
| PENDING | approve | Admin | VERIFIED | Update profile, close request, audit log |
| PENDING | reject | Admin | UNVERIFIED | Close request with reason, audit log |
| UNVERIFIED | direct verify | Admin | VERIFIED | Audit log |
| VERIFIED | revoke | Admin | UNVERIFIED | Audit log with reason |

---

## 5. Phase 1 — Beginning (MVP)

**Goal:** A trustworthy, searchable, SEO-friendly directory with self-registration, admin seeding, multi-chamber support, and verification. No bookings, no payments.

### 5.1 Features

**F1. Doctor self-registration and profile creation**
- Doctor signs up via Better Auth (email/password, email verification required) and selects or inherits a supported locale.
- On first login, the doctor creates a `DoctorProfile` in `UNVERIFIED` state.
- Fields: full name in English and Bangla, specialty (from bilingual taxonomy), bio in both languages, education, languages, and one or more chambers (address/city/area in English and Bangla where required, schedule, fee, per-field publish flags).
- Profile is publicly listed immediately with the "Unverified" badge and precaution message.

**F2. Admin-created doctor profiles**
- Admin can create a `DoctorProfile` on behalf of a doctor who has not registered.
- Created as `UNVERIFIED`, `ownerId = null` (unclaimed). Only admins can edit until claimed.
- Subject to the same verification rules.

**F3. Claim flow (email match fast path + manual claim fallback)**
- **Fast Path (Email Match):** If the unclaimed profile has an email on record and the authenticated, email-verified doctor matches it, send a verification link to that email. On confirmation, assign `ownerId` to the claiming user and write a claim audit entry.
- **Fallback Path (Manual Claim):** If the profile has no email on record or the email does not match, allow the authenticated, email-verified doctor to submit a manual claim request with supporting proof: BM&DC registration number, chamber visiting card/prescription pad image, or optional government ID URL, plus a note. An admin reviews the queue and approves or rejects it; rejection requires a reason.
- Claiming ownership (`ownerId`) and profile verification (`VERIFIED`) remain separate. Approving a manual claim assigns ownership only; the profile remains `UNVERIFIED` until its verification lifecycle is approved.

**F4. Verification request flow**
- Doctor (owner) submits a verification request from the dashboard.
- Admin review queue lists `PENDING` requests with submitted documents.
- Approve/reject with conditional updates and audit logging.

**F5. Search and filtering**
- Search by doctor name in English or Bangla (case-insensitive, prefix/substring).
- Filter by specialty, city/area, and optionally fee range.
- Server-side pagination. Default sort: verified first, then name.
- Public API returns only public-safe fields; never returns license numbers, admin notes, user emails, or unpublished contact fields.

**F6. SEO page generation**
- Server-rendered pages: doctor profile (`/[locale]/doctors/[slug]` or equivalent locale-aware route), specialty×location (`/[locale]/specialties/[specialty]/[city]`), sitemap.
- Generate English and Bangla metadata, canonical URLs, and alternate/hreflang links.
- Slugs generated from name + short unique suffix. Slug changes 301-redirect from the old slug.

**F7. Multi-chamber support**
- A doctor can create, edit, and delete multiple chambers in Phase 1.
- Each chamber has its own address, city/area, schedule slots, fee, and contact publish flags.
- Schedule recurrence and display rules are standardized to `Asia/Dhaka` (UTC+6, no DST).
- A chamber may have multiple sessions per day, including morning/evening split sessions.
- Cross-midnight sessions are supported with an explicit cross-midnight flag and validated next-day end handling.
- Alternating/biweekly recurrence is supported, including every 1st/3rd week, every 2nd/4th week, or `EVERY_OTHER_WEEK`.
- Temporary closures, holidays, and doctor leave/reschedule notices remain separate from recurring slots so recurring schedules can be preserved.
- Search results surface the doctor once, with the nearest/matching chamber highlighted.

**F8. Per-field contact publish flags**
- Contact fields (phone, WhatsApp, email, chamber phone) each carry an `isPublished` boolean.
- Default: `false`. Doctor opts in per field.
- Public API returns a contact field only if `isPublished = true`.

**F9. Taxonomy management (admin)**
- CRUD for specialties and cities/areas in English and Bangla. Doctors select from these; no free-text specialties.

### 5.2 Phase 1 API surface (indicative)

| Method | Path | Auth | Purpose |
|---|---|---|---|
| POST | `/api/auth/*` | — | Better Auth endpoints |
| GET | `/api/doctors` | public | Search/filter/paginate |
| GET | `/api/doctors/[slug]` | public | Public profile |
| POST | `/api/doctors` | doctor | Create own profile |
| PATCH | `/api/doctors/[id]` | owner/admin | Update profile |
| POST | `/api/doctors/[id]/chambers` | owner/admin | Add chamber |
| PATCH/DELETE | `/api/chambers/[id]` | owner/admin | Edit/delete chamber |
| POST | `/api/doctors/[id]/claim` | doctor | Email-match fast path or manual claim fallback |
| GET | `/api/admin/claim-requests` | admin | Manual claim review queue |
| POST | `/api/admin/claim-requests/[id]/approve` | admin | Approve manual claim and assign ownership |
| POST | `/api/admin/claim-requests/[id]/reject` | admin | Reject manual claim with reason |
| POST | `/api/doctors/[id]/verification-requests` | owner | Submit verification |
| GET | `/api/admin/verification-requests` | admin | Review queue |
| POST | `/api/admin/verification-requests/[id]/approve` | admin | Approve |
| POST | `/api/admin/verification-requests/[id]/reject` | admin | Reject |
| POST | `/api/admin/doctors` | admin | Create profile |
| GET/POST | `/api/admin/specialties`, `/api/admin/locations` | admin | Bilingual taxonomy |

### 5.3 Phase 1 non-goals
No bookings, no reviews, no payments, no doctor analytics beyond a view counter.

---

## 6. Phase 2 — Middle

**Goal:** Two-sided marketplace behavior. Doctors actively maintain profiles; patients book.

### 6.1 New features

**F10. Doctor dashboard**
- Profile completeness indicator.
- View count, phone-click count, booking count (aggregated, no raw PII).
- Edit chambers/schedule/fee, verification status and request history.

**F11. Booking / appointment requests**
- Patient submits a booking request for a specific chamber + slot (date + time).
- Doctor/admin confirms or declines.
- States: `REQUESTED → CONFIRMED → COMPLETED` / `DECLINED` / `CANCELLED` / `NO_SHOW`.
- Double-booking prevention: unique constraint on (chamberId, slotId, date) for active bookings, enforced at DB level.
- Email notifications on state changes.

**F12. Reviews (controlled)**
- Only patients with a `COMPLETED` booking for that doctor can submit a review.
- One review per booking. Admin can hide (not delete) with reason.
- Aggregate rating denormalized onto the doctor profile, updated transactionally.

**F13. Featured listing (first revenue hook)**
- Admin marks a profile `FEATURED` for a period (`featuredUntil`). Ranking boosts featured profiles and respects expiry.

**F14. Analytics events**
- Record profile views, phone clicks, booking funnel events as lightweight event rows — needed to justify paid tiers later.

### 6.2 Phase 2 non-goals
No self-serve payments, no subscriptions, no ad serving.

---

## 7. Phase 3 — Advanced

**Goal:** Monetization infrastructure and multi-dimensional expansion.

### 7.1 New features

**F15. Paid tiers / subscriptions for doctors**
- Plans (Basic / Featured / Premium) with entitlements: featured placement, advanced analytics, priority support, more chambers.
- Subscription state machine (`ACTIVE`, `PAST_DUE`, `CANCELLED`) driven by payment provider webhooks.
- Entitlement checks enforced server-side on every premium request.
- **Billing webhooks must be idempotent** (dedupe by provider event ID) and must never trust client-reported payment status.

**F16. Advertising slots**
- Admin-managed placements on specialty search pages; impression/click tracking; scheduling windows.
- Ads clearly labeled and never presented as organic results.

**F17. Symptom-based search and smarter matching**
- Symptom → specialty mapping table (curated, not ML initially).
- "Near me" via geospatial query (PostGIS on Neon, or lat/lng bounding-box first).
- Composite filters: specialty + area + fee range + availability day.

**F18. Patient accounts (full)**
- Booking history, saved doctors, review history, notification preferences.

**F19. Data/partnership monetization**
- Aggregated, de-identified analytics exports for partners. Never expose PII; requires consent tracking and legal review.

**F20. Multi-vertical expansion**
- Data model supports adding Dental, Mental Health, Nutrition as verticals without schema rewrites (e.g., `specialty.vertical`).

---

## 8. Cross-Cutting Backend Requirements

### 8.1 Validation
- All mutations validated with Zod schemas at the server boundary (Route Handlers / Server Actions). Client-side validation is UX convenience only.
- All schedule times and recurrence rules are standardized to `Asia/Dhaka` (UTC+6, no DST).
- Schedule overlap checks must account for split sessions, cross-midnight sessions, recurrence metadata, effective dates, closures, holidays, leave, and reschedule notices.
- Phase 1 validates and displays schedule edge cases. Phase 2 booking availability must reuse the same effective-schedule rules and exclude closures, leave, rescheduled, and cross-midnight unavailable periods.
- Shared Zod schemas between client and server.
- Reject unknown fields (strict schemas) to prevent mass-assignment.

### 8.2 Authorization
- Every mutation checks: authenticated? role allowed? owner-or-admin? Implement in a single reusable `authorize()` helper, not ad hoc per route.
- Never rely on client-supplied IDs for ownership; always derive ownership from the session.
- Admin-only routes must verify role server-side on every request; never gate by hiding UI.

### 8.3 Prisma / Neon operational rules
- Use the `-pooler` connection string in serverless (Vercel) environments.
- Set sensible `connect_timeout` / `pool_timeout`.
- Migrations run in CI via `prisma migrate deploy`, never on request.
- Use transactions for multi-write operations (verification approval, booking creation, rating aggregation).

### 8.4 Error contract
- Consistent JSON error shape: `{ error: { code, message, details? } }`.
- HTTP codes: 400 validation, 401 unauthenticated, 403 unauthorized, 404 not found, 409 conflict (verification race, double booking), 429 rate limited.
- Never leak stack traces or internal IDs in production responses.

### 8.5 Audit logging
- Append-only `AuditLog` for: verification state changes, admin profile edits, claim events, review moderation, subscription changes.
- Fields: actorId, action, entityType, entityId, before/after diff summary, timestamp, IP (if available).

### 8.6 SEO and caching
- Public doctor and specialty×location pages server-rendered and cacheable; tag-based revalidation on profile update.
- Public API responses deterministic and paginated; no `SELECT *` into public DTOs.

---

## 9. Security Requirements

This section is mandatory across all phases unless noted.

### 9.1 Rate limiting
- Apply rate limiting at the edge (middleware or a dedicated limiter) and/or at the Route Handler level.
- Limits (adjust per environment; these are starting points):
  - **Auth endpoints** (login, signup, password reset, email verification): 5–10 requests per IP per minute; exponential backoff on repeated failures.
  - **Public search API**: 60 requests per IP per minute.
  - **Public profile GET**: 120 requests per IP per minute.
  - **Authenticated mutations** (profile edit, chamber CRUD): 30 requests per user per minute.
  - **Verification request submission**: 3 requests per user per hour.
  - **Claim attempts**: 5 per user per hour; on failure, require a cooldown.
  - **Booking submission** (Phase 2): 10 per user per hour.
- Return `429 Too Many Requests` with a `Retry-After` header.
- Key by IP + user ID where authenticated; by IP alone otherwise. Trust proxy headers only from known proxies.
- Store counters in **Upstash Redis**, not in-memory or in a Neon-backed table. Use atomic Redis operations and route-specific keys.
- Redis outage behavior:
 - Auth, claim, and verification mutations fail closed with `503 Service Unavailable` and a retryable error.
 - Reads degrade explicitly: public search/profile reads may allow a documented best-effort read, but must apply application-level request budgets and emit alerts. Never silently fall back to unlimited reads.
- Every limit must emit metrics and alert on repeated Redis failures.

### 9.2 Authentication and session security
- Email verification required before any profile mutation.
- Passwords hashed by Better Auth (never store plaintext; never log passwords).
- Session cookies: `HttpOnly`, `Secure`, `SameSite=Lax` (or `Strict` where possible).
- CSRF protection on state-changing routes (Better Auth handles this for its own routes; for custom mutations, verify Origin/Referer or use a CSRF token).
- Session expiry and rotation on privilege change (e.g., role change, email change).
- Logout invalidates server-side session.

### 9.3 Input handling and injection prevention
- All inputs validated with Zod strict schemas.
- Prisma parameterized queries only; never raw SQL string concatenation.
- Sanitize/escape any user-provided HTML (bio, review text) before render; store raw, render escaped. If rich text is allowed later, use an allowlist sanitizer.
- Verification and claim documents are stored in **Cloudinary**. Server-side upload validation is mandatory:
  - Allowed MIME types: JPEG, PNG, WebP, and PDF.
  - Enforce a 10 MB maximum for JPEG, PNG, and WebP images and a 20 MB maximum for PDFs, before upload and at the provider boundary.
  - Sanitize filenames and never trust client filenames or extensions.
  - Reject unsafe/spoofed files by validating detected MIME/signature, dimensions/pages where applicable, and provider validation results.
- Sensitive verification/claim documents must not use unauthenticated public URLs. Deliver them to authorized admins or claim reviewers only through authenticated/private access or short-lived signed delivery.
- Never expose raw document URLs or admin notes in public DTOs.
- Retention and cleanup:
  - Retain rejected/superseded/revoked documents only for the documented legal/security retention period.
  - Delete or quarantine superseded documents when a request is replaced or revoked.
  - Deletion and quarantine actions must be idempotent and written to an audit/cleanup log.
  - Scheduled cleanup must verify Cloudinary deletion and never leave orphaned private assets.
- URL fields (website, social links) validated to `http(s)` schemes only.

### 9.4 Access control and data exposure
- Public DTOs explicitly whitelist fields. Never return: license numbers, admin notes, user emails, unpublished contact fields, internal IDs where slugs suffice.
- IDOR protection: every `[id]` route verifies ownership or admin role before acting.
- Admin routes separated under `/api/admin/*` and gated by role check middleware.
- Unverified profiles are listed but carry the badge and precaution message — never silently presented as verified.

### 9.5 Secrets and configuration
- No secrets in the repository. Use environment variables; validate required env vars at boot and fail fast.
- Separate credentials per environment (dev/staging/prod).
- Rotate database and auth secrets on personnel change.

### 9.6 Logging and monitoring
- Structured logs with request ID; never log PII, tokens, or passwords.
- Alert on spikes in 401/403/429/5xx.
- Audit log is append-only and queryable by admins.

### 9.7 Abuse prevention
- Honeypot or CAPTCHA on public registration and claim forms if abuse appears.
- Block disposable email domains on doctor registration if abuse appears.
- Soft-delete and moderation tools for spam profiles.
- Email sending rate-limited per recipient to prevent abuse of verification/claim emails.

### 9.8 Dependency and platform hygiene
- Lockfile committed; dependency scanning in CI.
- Security headers: `Content-Security-Policy`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, `Strict-Transport-Security`, `X-Frame-Options` (or frame-ancestors in CSP).
- HTTPS only; HSTS enabled.
- Keep Neon IP allowlist / network restrictions configured where possible.

### 9.9 Backup and recovery
- Neon point-in-time recovery enabled; documented restore runbook.
- Periodic export of critical tables (profiles, verification requests, audit log).

---

## 10. Definition of Done (phase gates)

**Phase 1 is done when:**
- A doctor can register, create a profile with multiple chambers, submit a verification request, and an admin can approve it.
- An admin can create an unverified profile; a doctor can claim it via email match or submit it for manual claim approval, and an admin can approve or reject the manual claim.
- English and Bangla locale switching works across public/authenticated UI, API messages, emails, notifications, taxonomy, validation messages, and SEO metadata.
- Public and admin APIs return localized content using `en` fallback and expose missing-fallback metadata without returning empty localized strings.
- English and Bangla search, taxonomy, profile content, and SEO alternate/hreflang pages are tested.
- Guests can search/filter and view profiles with correct verified/unverified badges and the precaution message.
- Per-field contact publish flags are enforced in public API responses.
- Verification race conditions return 409.
- Rate limiting is active on auth, search, claim, and mutation endpoints.
- Public API never returns PII beyond opted-in contact fields.

**Phase 2 is done when:**
- Booking lifecycle works end-to-end with double-booking prevention and email notifications.
- Reviews are restricted to completed bookings and moderated.
- Featured listing affects ranking and respects expiry.
- Doctor dashboard shows aggregated metrics.

**Phase 3 is done when:**
- Subscription entitlements are enforced server-side and billing webhooks are idempotent.
- Ads are labeled and tracked.
- Symptom search, geo search, full patient accounts are live.
- Any partner data export is de-identified and consent-gated.

---