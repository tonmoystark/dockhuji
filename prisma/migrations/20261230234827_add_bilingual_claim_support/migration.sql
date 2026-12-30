CREATE TYPE "ClaimRequestStatus" AS ENUM ('PENDING', 'APPROVED', 'REJECTED');
CREATE TYPE "ClaimProofType" AS ENUM ('BMDC_REGISTRATION', 'CHAMBER_VISITING_CARD', 'PRESCRIPTION_PAD', 'GOVERNMENT_ID');

ALTER TYPE "AuditAction" ADD VALUE 'MANUAL_CLAIM_SUBMITTED';
ALTER TYPE "AuditAction" ADD VALUE 'MANUAL_CLAIM_APPROVED';
ALTER TYPE "AuditAction" ADD VALUE 'MANUAL_CLAIM_REJECTED';
ALTER TYPE "AuditEntityType" ADD VALUE 'CLAIM_REQUEST';

DROP INDEX IF EXISTS "DoctorProfile_status_fullName_idx";
DROP INDEX IF EXISTS "Location_country_city_name_key";
DROP INDEX IF EXISTS "Location_isActive_city_name_idx";
DROP INDEX IF EXISTS "Specialty_isActive_name_idx";
DROP INDEX IF EXISTS "Specialty_name_key";

ALTER TABLE "Specialty"
ADD COLUMN "nameEn" TEXT,
ADD COLUMN "nameBn" TEXT,
ADD COLUMN "descriptionEn" TEXT,
ADD COLUMN "descriptionBn" TEXT;

UPDATE "Specialty"
SET "nameEn" = "name",
    "nameBn" = "name",
    "descriptionEn" = "description",
    "descriptionBn" = "description";

ALTER TABLE "Specialty"
ALTER COLUMN "nameEn" SET NOT NULL,
ALTER COLUMN "nameBn" SET NOT NULL,
DROP COLUMN "name",
DROP COLUMN "description";

ALTER TABLE "Location"
ADD COLUMN "nameEn" TEXT,
ADD COLUMN "nameBn" TEXT,
ADD COLUMN "cityEn" TEXT,
ADD COLUMN "cityBn" TEXT,
ADD COLUMN "stateEn" TEXT,
ADD COLUMN "stateBn" TEXT;

UPDATE "Location"
SET "nameEn" = "name",
    "nameBn" = "name",
    "cityEn" = "city",
    "cityBn" = "city",
    "stateEn" = "state",
    "stateBn" = "state";

ALTER TABLE "Location"
ALTER COLUMN "nameEn" SET NOT NULL,
ALTER COLUMN "nameBn" SET NOT NULL,
ALTER COLUMN "cityEn" SET NOT NULL,
ALTER COLUMN "cityBn" SET NOT NULL,
DROP COLUMN "name",
DROP COLUMN "city",
DROP COLUMN "state";

ALTER TABLE "DoctorProfile"
ADD COLUMN "fullNameEn" TEXT,
ADD COLUMN "fullNameBn" TEXT,
ADD COLUMN "bioEn" TEXT,
ADD COLUMN "bioBn" TEXT;

UPDATE "DoctorProfile"
SET "fullNameEn" = "fullName",
    "fullNameBn" = "fullName",
    "bioEn" = "bio",
    "bioBn" = "bio";

ALTER TABLE "DoctorProfile"
ALTER COLUMN "fullNameEn" SET NOT NULL,
ALTER COLUMN "fullNameBn" SET NOT NULL,
DROP COLUMN "fullName",
DROP COLUMN "bio";

ALTER TABLE "Chamber"
ADD COLUMN "nameEn" TEXT,
ADD COLUMN "nameBn" TEXT,
ADD COLUMN "addressEn" TEXT,
ADD COLUMN "addressBn" TEXT,
ADD COLUMN "areaEn" TEXT,
ADD COLUMN "areaBn" TEXT;

UPDATE "Chamber"
SET "nameEn" = "name",
    "nameBn" = "name",
    "addressEn" = "address",
    "addressBn" = "address",
    "areaEn" = "area",
    "areaBn" = "area";

ALTER TABLE "Chamber"
ALTER COLUMN "nameEn" SET NOT NULL,
ALTER COLUMN "nameBn" SET NOT NULL,
ALTER COLUMN "addressEn" SET NOT NULL,
ALTER COLUMN "addressBn" SET NOT NULL,
ALTER COLUMN "areaEn" SET NOT NULL,
ALTER COLUMN "areaBn" SET NOT NULL,
DROP COLUMN "name",
DROP COLUMN "address",
DROP COLUMN "area";

ALTER TABLE "User"
ADD COLUMN "locale" TEXT NOT NULL DEFAULT 'en';

CREATE TABLE "ClaimRequest" (
    "id" TEXT NOT NULL,
    "doctorProfileId" TEXT NOT NULL,
    "submittedById" TEXT NOT NULL,
    "reviewedById" TEXT,
    "status" "ClaimRequestStatus" NOT NULL DEFAULT 'PENDING',
    "proofType" "ClaimProofType" NOT NULL,
    "licenseNumber" TEXT NOT NULL,
    "supportingDocumentUrl" TEXT NOT NULL,
    "governmentIdUrl" TEXT,
    "note" TEXT,
    "rejectionReason" TEXT,
    "submittedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "reviewedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "ClaimRequest_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "Specialty_isActive_nameEn_idx" ON "Specialty"("isActive", "nameEn");
CREATE INDEX "Specialty_isActive_nameBn_idx" ON "Specialty"("isActive", "nameBn");
CREATE UNIQUE INDEX "Specialty_nameEn_key" ON "Specialty"("nameEn");
CREATE UNIQUE INDEX "Specialty_nameBn_key" ON "Specialty"("nameBn");

CREATE INDEX "Location_isActive_cityEn_nameEn_idx" ON "Location"("isActive", "cityEn", "nameEn");
CREATE INDEX "Location_isActive_cityBn_nameBn_idx" ON "Location"("isActive", "cityBn", "nameBn");
CREATE UNIQUE INDEX "Location_country_cityEn_nameEn_key" ON "Location"("country", "cityEn", "nameEn");
CREATE UNIQUE INDEX "Location_country_cityBn_nameBn_key" ON "Location"("country", "cityBn", "nameBn");

CREATE INDEX "DoctorProfile_status_fullNameEn_idx" ON "DoctorProfile"("status", "fullNameEn");
CREATE INDEX "DoctorProfile_status_fullNameBn_idx" ON "DoctorProfile"("status", "fullNameBn");

CREATE INDEX "ClaimRequest_doctorProfileId_status_submittedAt_idx" ON "ClaimRequest"("doctorProfileId", "status", "submittedAt");
CREATE INDEX "ClaimRequest_status_submittedAt_idx" ON "ClaimRequest"("status", "submittedAt");
CREATE INDEX "ClaimRequest_submittedById_idx" ON "ClaimRequest"("submittedById");

CREATE UNIQUE INDEX "ClaimRequest_one_pending_per_profile_submitter"
ON "ClaimRequest" ("doctorProfileId", "submittedById")
WHERE "status" = 'PENDING';

ALTER TABLE "ClaimRequest"
ADD CONSTRAINT "ClaimRequest_doctorProfileId_fkey"
FOREIGN KEY ("doctorProfileId") REFERENCES "DoctorProfile"("id") ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "ClaimRequest"
ADD CONSTRAINT "ClaimRequest_submittedById_fkey"
FOREIGN KEY ("submittedById") REFERENCES "User"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

ALTER TABLE "ClaimRequest"
ADD CONSTRAINT "ClaimRequest_reviewedById_fkey"
FOREIGN KEY ("reviewedById") REFERENCES "User"("id") ON DELETE SET NULL ON UPDATE CASCADE;
