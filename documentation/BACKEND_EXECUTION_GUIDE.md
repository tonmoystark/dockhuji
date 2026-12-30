# Backend Execution & Implementation Guide

**Project:** Doctor Directory Platform  
**Prerequisite Status:** Prisma schema and PostgreSQL database configured; Better Auth configured  
**Target Architecture:** Next.js App Router Route Handlers (`app/api/**`) + TanStack Query + Better Auth + Prisma + Zod

---

## 1. Golden Rule of Build Order

Never begin with public pages or route handlers. Build from the inside out so authentication, authorization, validation, database writes, auditing, and responses are shared.

1. **Layer 1:** Core server utilities (`lib/*`)
2. **Layer 2:** Shared Zod schemas (`lib/validations/*`)
3. **Layer 3:** Prisma seed and taxonomy data
4. **Layer 4:** Route handlers in dependency order
5. **Layer 5:** Public/private DTOs, API fetchers, and TanStack Query hooks
6. **Layer 6:** Pages, SEO, sitemap, and UI

Do not mark a module complete until its authorization, validation, public-data exposure, audit, rate-limit, test, and error cases pass.

---

## 2. Phase 1 — Core Directory MVP

### 2.1 Core Infrastructure (`lib/`)

Create these files before adding route handlers:

- [ ] **`lib/api-response.ts`**
  - Standard success response.
  - Standard error response:
    `{ error: { code, message, details? } }`
  - Support `400`, `401`, `403`, `404`, `409`, `429`, and `500`.
- [ ] **`lib/env.ts`**
  - Validate `DATABASE_URL`, `BETTER_AUTH_SECRET`, `BETTER_AUTH_URL`, email configuration, and Google OAuth variables.
  - Fail fast on missing server variables.
- [ ] **`lib/auth-guard.ts`**
  - Resolve Better Auth session.
  - Return authenticated user and role.
  - Require email verification for profile mutations.
  - Reusable owner-or-admin and admin-only guards.
- [ ] **`lib/authorize.ts`**
  - Centralize authentication and role checks.
  - Derive ownership from the session and database.
  - Never trust client IDs for ownership.
- [ ] **`lib/audit.ts`**
  - Accept a Prisma transaction client.
  - Append actor, action, entity type, entity ID, before/after summary, IP, and timestamp.
- [ ] **`lib/prisma-errors.ts`**
  - Map Prisma errors to API errors.
  - Map `P2002` to `409 Conflict`.
- [ ] **`lib/rate-limit.ts`**
  - Use a shared serverless-safe store.
  - Support IP and authenticated-user keys.
  - Add `Retry-After` for `429`.
- [ ] **`lib/public-dto.ts`**
  - Explicit public field projections.
  - Never pass Prisma models directly to public responses.
- [ ] **`lib/slug.ts`**
  - Generate unique URL-safe slugs.
  - Preserve old slugs and support `301` redirects.

### 2.2 Shared Validation Layer (`lib/validations/`)

- [ ] **`doctor-profile.schema.ts`**
  - Create/update profile.
  - Strict unknown-field rejection.
  - Validate name, bio, education, languages, specialty, contact values, URLs, and publish flags.
- [ ] **`chamber.schema.ts`**
  - Create/update chamber.
  - Validate location, address, area, fee range, phone, and publish flag.
- [ ] **`schedule-slot.schema.ts`**
  - Validate weekday, start time, end time, and active state.
  - Require end time to be after start time.
- [ ] **`claim.schema.ts`**
  - Validate claim request and token values.
- [ ] **`verification-request.schema.ts`**
  - Validate license number, registration authority, specialty proof URL, and optional government ID URL.
- [ ] **`verification-review.schema.ts`**
  - Validate approve/reject requests.
  - Require a rejection reason on reject.
- [ ] **`specialty.schema.ts`**
  - Create/update specialty.
- [ ] **`location.schema.ts`**
  - Create/update location.
- [ ] **`doctor-search.schema.ts`**
  - Validate search, specialty, city/area, fee range, sort, and pagination.

Run all schemas at server boundaries. Client validation is optional UX only.

### 2.3 Better Auth

- [ ] Enable email/password authentication.
- [ ] Enable email verification.
- [ ] Enable Google OAuth.
- [ ] Enable password reset.
- [ ] Configure allowed origins and callbacks.
- [ ] Set secure cookies:
  - `HttpOnly`
  - `Secure`
  - `SameSite=Lax` or `Strict`
- [ ] Prevent clients from setting role values.
- [ ] Rotate or invalidate sessions after role or email changes.
- [ ] Apply auth endpoint rate limits.
- [ ] Test email/password and Google account behavior.

Use the existing Prisma adapter and Prisma client.

### 2.4 Seed Initial Data (`prisma/seed.ts`)

- [ ] Seed an initial admin.
- [ ] Seed baseline specialties.
- [ ] Seed baseline locations.
- [ ] Make seed operations idempotent.
- [ ] Add a seed command to `package.json`.
- [ ] Document how to promote or seed a local test admin.

### 2.5 Taxonomy Modules

#### Module A — Specialties

- [ ] `GET /api/admin/specialties`
- [ ] `POST /api/admin/specialties`
- [ ] `PATCH /api/admin/specialties/[id]`
- [ ] `DELETE /api/admin/specialties/[id]`

Required behavior:

- Unique name and slug.
- Admin-only access.
- Prefer deactivation if profiles reference a specialty.
- Audit create/update/delete/deactivation.

#### Module B — Locations

- [ ] `GET /api/admin/locations`
- [ ] `POST /api/admin/locations`
- [ ] `PATCH /api/admin/locations/[id]`
- [ ] `DELETE /api/admin/locations/[id]`

Required behavior:

- Unique location slug.
- Unique country/city/name combination.
- Admin-only access.
- Prefer deactivation if chambers reference a location.
- Audit changes.

### 2.6 Doctor Profile Modules

#### Module C — Doctor Profiles

- [ ] `POST /api/doctors`
- [ ] `GET /api/doctors/[slug]`
- [ ] `PATCH /api/doctors/[id]`
- [ ] `POST /api/admin/doctors`

Required behavior:

- Doctor-created profiles start `UNVERIFIED`.
- Admin-created profiles start `UNVERIFIED` and may have `ownerId = null`.
- Public contact fields default to unpublished.
- Public responses use explicit DTOs.
- Only owner or admin can update.
- Email-verified doctors only can mutate profiles.
- Profile changes create audit entries.

Public API must never expose:

- License number.
- Government ID URL.
- Admin notes.
- User email.
- Unpublished phone, WhatsApp, or email.
- Internal owner IDs when a slug is sufficient.

#### Module D — Slugs and Redirects

- [ ] Generate name + short unique suffix.
- [ ] Enforce unique slugs.
- [ ] Store old slugs in `DoctorProfileSlug`.
- [ ] Redirect old slugs with `301`.
- [ ] Never recycle old slugs.
- [ ] Include canonical URLs in public pages.

### 2.7 Chamber and Schedule Modules

#### Module E — Chambers

- [ ] `POST /api/doctors/[id]/chambers`
- [ ] `PATCH /api/chambers/[id]`
- [ ] `DELETE /api/chambers/[id]`

Required behavior:

- Doctors can manage multiple chambers.
- Ownership is checked through the doctor profile.
- Chamber phone is public only when `isPhonePublished = true`.
- Fee range is valid.
- Delete or deactivate without orphaning schedule data.
- Audit every mutation.

#### Module F — Schedule Slots

- [ ] `POST /api/chambers/[id]/schedule-slots`
- [ ] `PATCH /api/schedule-slots/[id]`
- [ ] `DELETE /api/schedule-slots/[id]`

Required behavior:

- Validate weekday and time range.
- Reject duplicate chamber/day/time combinations.
- Reject invalid times.
- Owner/admin authorization.
- Audit every mutation.

### 2.8 Claim Flow

#### Module G — Profile Claims

- [ ] `POST /api/doctors/[id]/claim`

Required behavior:

- Authenticated and email-verified doctor only.
- Profile must be unclaimed.
- Registered email must match the profile email.
- Claim proof is sent to the profile email.
- Ownership changes only after successful email verification.
- Concurrent claims cannot assign multiple owners.
- Failure cooldown and claim rate limits apply.
- Successful claim writes an audit log.

Return `409` for a concurrent ownership conflict.

### 2.9 Verification Workflow

#### Module H — Verification Requests

- [ ] `POST /api/doctors/[id]/verification-requests`
- [ ] `GET /api/admin/verification-requests`
- [ ] `POST /api/admin/verification-requests/[id]/approve`
- [ ] `POST /api/admin/verification-requests/[id]/reject`

Submission requirements:

- License number.
- Registration authority.
- Specialty proof URL.
- Optional government ID URL.
- Owner and email verification.
- No existing `PENDING` request.
- Create a new row for every submission.

Approval requirements:

- Atomic conditional update.
- Set profile `VERIFIED`.
- Set `verifiedAt`.
- Set `verifiedById`.
- Set request `APPROVED`.
- Set reviewer and review time.
- Write audit log.

Rejection requirements:

- Set profile `UNVERIFIED`.
- Set request `REJECTED`.
- Store rejection reason.
- Set reviewer and review time.
- Write audit log.

Concurrency requirements:

- Use conditional `PENDING` updates.
- If no row is updated, return `409`.
- Database partial unique index permits only one active pending request.

Historical requirement:

- Never overwrite or reuse rejected requests.
- Doctors may submit new requests after rejection.
- Keep prior documents, reasons, and timestamps.

#### Module I — Direct Verify and Revoke

- [ ] Add admin direct-verify route.
- [ ] Add admin revoke route.
- [ ] Record admin actor and time.
- [ ] Store revocation reason in audit log.
- [ ] Audit direct verification.

### 2.10 Search, Filtering, Pagination, and Caching

#### Module J — Public Doctor Search

- [ ] `GET /api/doctors`

Support:

- Case-insensitive name search.
- Specialty filter.
- City/area filter.
- Optional fee range.
- Server-side pagination.
- Verified-first, then name.

Query requirements:

- Explicit public DTO selection.
- No `SELECT *`.
- Indexed filtering.
- No N+1 queries.
- Deterministic tie-breakers.

Caching requirements:

- Tag doctor, specialty, and location responses.
- Revalidate affected tags after mutations.
- Set appropriate public cache headers.

### 2.11 SEO and Public Pages

- [ ] `/doctors/[slug]`
- [ ] `/specialties/[specialty]/[city]`
- [ ] Sitemap.
- [ ] Canonical URLs.
- [ ] Structured metadata.
- [ ] Old-slug `301` redirects.
- [ ] Verified/unverified badge and unverified precaution text.

Public pages must contain only public DTO fields.

### 2.12 Security, Rate Limits, and Monitoring

- [ ] Auth: 5–10 requests/IP/minute.
- [ ] Public search: 60 requests/IP/minute.
- [ ] Public profile: 120 requests/IP/minute.
- [ ] Authenticated mutation: 30 requests/user/minute.
- [ ] Verification submission: 3 requests/user/hour.
- [ ] Claim: 5 requests/user/hour.
- [ ] Return `429` with `Retry-After`.
- [ ] Apply strict Zod validation.
- [ ] Reject unknown fields.
- [ ] Validate URL schemes.
- [ ] Validate document MIME type and size.
- [ ] Store documents outside the public web root.
- [ ] Serve documents using signed URLs.
- [ ] Add CSP, nosniff, referrer, HSTS, and frame protection.
- [ ] Use request IDs in structured logs.
- [ ] Never log passwords, tokens, authorization headers, or PII.
- [ ] Alert on spikes in `401`, `403`, `429`, and `5xx`.

### 2.13 Audit Logging

Append audit entries for:

- Profile create/update/delete.
- Claim.
- Verification submit/approve/reject.
- Direct verification.
- Verification revocation.
- Admin profile edits.
- Taxonomy changes.

Audit fields:

- Actor ID.
- Action.
- Entity type and ID.
- Before/after summary.
- Timestamp.
- IP address where available.

Audit logs must be append-only and admin-queryable.

### 2.14 Phase 1 Testing

- [ ] Unit tests for auth/authorization helpers.
- [ ] Unit tests for Zod schemas.
- [ ] Better Auth email/password tests.
- [ ] Better Auth Google OAuth tests.
- [ ] Owner/admin authorization tests.
- [ ] Profile create/update tests.
- [ ] Chamber/schedule tests.
- [ ] Claim tests.
- [ ] Verification submit/resubmit tests.
- [ ] Verification approve/reject concurrency tests.
- [ ] Public DTO exposure tests.
- [ ] Search/filter/pagination tests.
- [ ] Slug redirect tests.
- [ ] Rate-limit tests.
- [ ] Audit tests.

### 2.15 Phase 1 Production Gate

Phase 1 is complete only when:

- [ ] Doctor registration and email verification work.
- [ ] Google sign-in works.
- [ ] Doctor can create a profile and multiple chambers.
- [ ] Admin can create an unclaimed profile.
- [ ] Doctor can claim an unclaimed profile by verified email.
- [ ] Verification approval, rejection, resubmission, direct verification, and revocation work.
- [ ] Verification races return `409`.
- [ ] Public search/filter/pagination works.
- [ ] Public API never exposes private fields.
- [ ] Public SEO pages, sitemap, and redirects work.
- [ ] Audit logs and rate limits work.
- [ ] CI migrations, lint, type-check, tests, build, and staging checks pass.
- [ ] Neon backup/PITR and restore procedure are documented.

---

## 3. Phase 2 — Marketplace Behavior

Start only after the Phase 1 production gate passes. Keep Phase 2 schema items commented until this phase begins.

### 3.1 Database

- [ ] Uncomment and review `BookingStatus`.
- [ ] Uncomment and review `Booking`, `Review`, and `AnalyticsEvent`.
- [ ] Add patient, chamber, slot, profile, and review relations.
- [ ] Add required indexes.
- [ ] Add double-booking unique constraint for active bookings.
- [ ] Create and test migration.

### 3.2 Booking Lifecycle

Implement states:

- `REQUESTED`
- `CONFIRMED`
- `DECLINED`
- `COMPLETED`
- `CANCELLED`
- `NO_SHOW`

Required behavior:

- Patient submits a chamber/slot/date request.
- Doctor/admin confirms or declines.
- Valid transition checks.
- Atomic state updates.
- Email notifications.
- Audit logs.
- Concurrent active double booking returns `409`.

### 3.3 Reviews

- [ ] Only completed-booking patients can review.
- [ ] One review per booking.
- [ ] Validate rating/comment.
- [ ] Admin can hide with reason.
- [ ] Update aggregate rating transactionally.
- [ ] Never physically delete hidden reviews.

### 3.4 Featured Listings

- [ ] Admin can feature a profile.
- [ ] Store `featuredUntil`.
- [ ] Ranking respects expiry.
- [ ] Expired featured profiles receive no boost.
- [ ] Audit featured changes.

### 3.5 Analytics

Record lightweight events for:

- Profile views.
- Phone clicks.
- Booking funnel events.

Return only aggregates to doctors. Never expose raw PII.

### 3.6 Doctor Dashboard

- [ ] Profile completeness.
- [ ] View count.
- [ ] Phone-click count.
- [ ] Booking count.
- [ ] Verification status/history.
- [ ] Chamber/schedule/fee management.

### 3.7 Phase 2 Testing and Gate

- [ ] Booking lifecycle tests.
- [ ] Invalid transition tests.
- [ ] Double-booking concurrency tests.
- [ ] Review eligibility tests.
- [ ] Review moderation tests.
- [ ] Featured expiry tests.
- [ ] Analytics PII tests.
- [ ] Load and migration tests.

Phase 2 is complete only when booking, review, featured, analytics, and dashboard requirements pass.

---

## 4. Phase 3 — Monetization and Advanced Expansion

Start only after the Phase 2 production gate passes. Keep Phase 3 schema items commented until this phase begins.

### 4.1 Subscriptions and Billing

- [ ] Uncomment and review subscription plans, subscriptions, and billing webhook events.
- [ ] Add provider identifiers and entitlements.
- [ ] Implement `ACTIVE`, `PAST_DUE`, and `CANCELLED`.
- [ ] Process provider webhooks idempotently.
- [ ] Dedupe by provider event ID.
- [ ] Never trust client payment status.
- [ ] Enforce entitlements server-side.
- [ ] Audit subscription changes.

### 4.2 Advertising

- [ ] Admin-managed placements.
- [ ] Specialty-page scheduling windows.
- [ ] Impression/click tracking.
- [ ] Clear organic/paid labeling.
- [ ] Ads never appear as organic results.

### 4.3 Symptom and Geo Search

- [ ] Curated symptom-to-specialty mapping.
- [ ] Near-me or bounding-box search.
- [ ] Composite specialty/area/fee/day filters.
- [ ] Appropriate geospatial/composite indexes.

### 4.4 Full Patient Accounts

- [ ] Booking history.
- [ ] Saved doctors.
- [ ] Review history.
- [ ] Notification preferences.
- [ ] Consent records where required.

### 4.5 Partner Analytics

- [ ] Aggregated and de-identified exports.
- [ ] Consent tracking.
- [ ] Legal review gate.
- [ ] PII exclusion.
- [ ] Partner access controls.
- [ ] Audit partner exports.

### 4.6 Multi-Vertical Expansion

- [ ] Add specialty vertical support.
- [ ] Support Dental, Mental Health, Nutrition, and future verticals.
- [ ] Avoid schema rewrites for additional verticals.

### 4.7 Phase 3 Testing and Gate

- [ ] Webhook replay tests.
- [ ] Entitlement tests.
- [ ] Advertising labeling tests.
- [ ] Symptom/geo search tests.
- [ ] Patient account tests.
- [ ] Partner export privacy tests.
- [ ] Security, privacy, load, migration, and rollback tests.

---

## 5. Cross-Phase Release Checklist

Before every production release:

- [ ] Migration tested in staging.
- [ ] Rollback or forward-fix plan exists.
- [ ] `prisma validate` passes.
- [ ] `prisma generate` succeeds.
- [ ] `prisma migrate deploy` succeeds.
- [ ] Lint passes.
- [ ] Type-check passes.
- [ ] Tests pass.
- [ ] Production build passes.
- [ ] Public DTO exposure tests pass.
- [ ] Authorization tests pass.
- [ ] Security headers pass.
- [ ] Rate-limit tests pass.
- [ ] Audit tests pass.
- [ ] Structured logs contain no PII or secrets.
- [ ] Error monitoring is configured.
- [ ] Database PITR and restore procedure are documented.
- [ ] Environment variables are validated.
- [ ] Secrets are not committed.
- [ ] Production smoke test passes.
