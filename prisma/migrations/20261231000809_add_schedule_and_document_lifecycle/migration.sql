CREATE TYPE "ScheduleRecurrence" AS ENUM ('WEEKLY', 'EVERY_OTHER_WEEK', 'FIRST_THIRD_WEEK', 'SECOND_FOURTH_WEEK');
CREATE TYPE "ScheduleNoticeType" AS ENUM ('TEMPORARY_CLOSURE', 'HOLIDAY', 'DOCTOR_LEAVE', 'RESCHEDULED');
CREATE TYPE "ScheduleNoticeStatus" AS ENUM ('ACTIVE', 'CANCELLED');
CREATE TYPE "DocumentLifecycleStatus" AS ENUM ('ACTIVE', 'SUPERSEDED', 'REJECTED', 'REVOKED', 'DELETED', 'QUARANTINED');

ALTER TABLE "ScheduleSlot"
ADD COLUMN "crossMidnight" BOOLEAN NOT NULL DEFAULT false,
ADD COLUMN "sessionLabelEn" TEXT,
ADD COLUMN "sessionLabelBn" TEXT,
ADD COLUMN "recurrence" "ScheduleRecurrence" NOT NULL DEFAULT 'WEEKLY',
ADD COLUMN "effectiveFrom" DATE,
ADD COLUMN "effectiveUntil" DATE;

CREATE INDEX "ScheduleSlot_chamberId_recurrence_effectiveFrom_effectiveUntil_idx"
ON "ScheduleSlot" ("chamberId", "recurrence", "effectiveFrom", "effectiveUntil");

CREATE TABLE "ScheduleNotice" (
    "id" TEXT NOT NULL,
    "chamberId" TEXT NOT NULL,
    "scheduleSlotId" TEXT,
    "type" "ScheduleNoticeType" NOT NULL,
    "status" "ScheduleNoticeStatus" NOT NULL DEFAULT 'ACTIVE',
    "startsAt" TIMESTAMP(3) NOT NULL,
    "endsAt" TIMESTAMP(3) NOT NULL,
    "noticeEn" TEXT NOT NULL,
    "noticeBn" TEXT NOT NULL,
    "createdById" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "ScheduleNotice_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "ScheduleNotice_chamberId_status_startsAt_endsAt_idx"
ON "ScheduleNotice" ("chamberId", "status", "startsAt", "endsAt");

CREATE INDEX "ScheduleNotice_scheduleSlotId_status_startsAt_endsAt_idx"
ON "ScheduleNotice" ("scheduleSlotId", "status", "startsAt", "endsAt");

ALTER TABLE "ScheduleNotice"
ADD CONSTRAINT "ScheduleNotice_chamberId_fkey"
FOREIGN KEY ("chamberId") REFERENCES "Chamber"("id") ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "ScheduleNotice"
ADD CONSTRAINT "ScheduleNotice_scheduleSlotId_fkey"
FOREIGN KEY ("scheduleSlotId") REFERENCES "ScheduleSlot"("id") ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "ScheduleNotice"
ADD CONSTRAINT "ScheduleNotice_createdById_fkey"
FOREIGN KEY ("createdById") REFERENCES "User"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

ALTER TABLE "VerificationRequest"
ADD COLUMN "specialtyProofPublicId" TEXT,
ADD COLUMN "governmentIdPublicId" TEXT,
ADD COLUMN "specialtyProofMimeType" TEXT,
ADD COLUMN "governmentIdMimeType" TEXT,
ADD COLUMN "specialtyProofSizeBytes" INTEGER,
ADD COLUMN "governmentIdSizeBytes" INTEGER,
ADD COLUMN "documentLifecycleStatus" "DocumentLifecycleStatus" NOT NULL DEFAULT 'ACTIVE',
ADD COLUMN "documentDeletedAt" TIMESTAMP(3);

ALTER TABLE "ClaimRequest"
ADD COLUMN "supportingDocumentPublicId" TEXT,
ADD COLUMN "governmentIdPublicId" TEXT,
ADD COLUMN "supportingDocumentMimeType" TEXT,
ADD COLUMN "governmentIdMimeType" TEXT,
ADD COLUMN "supportingDocumentSizeBytes" INTEGER,
ADD COLUMN "governmentIdSizeBytes" INTEGER,
ADD COLUMN "documentLifecycleStatus" "DocumentLifecycleStatus" NOT NULL DEFAULT 'ACTIVE',
ADD COLUMN "documentDeletedAt" TIMESTAMP(3);
