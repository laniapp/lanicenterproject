-- Public supplier join applications (customer app / site → admin review)
CREATE TABLE IF NOT EXISTS "supplier_applications" (
    "id" TEXT NOT NULL,
    "contactName" TEXT NOT NULL,
    "businessName" TEXT NOT NULL,
    "phone" TEXT NOT NULL,
    "email" TEXT,
    "city" TEXT,
    "categories" TEXT NOT NULL,
    "message" TEXT,
    "status" TEXT NOT NULL DEFAULT 'PENDING',
    "adminNote" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "supplier_applications_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "supplier_applications_status_createdAt_idx"
  ON "supplier_applications"("status", "createdAt");

CREATE INDEX IF NOT EXISTS "supplier_applications_phone_idx"
  ON "supplier_applications"("phone");
