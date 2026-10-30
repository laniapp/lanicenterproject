-- Shopping preferences for the buyer assistant. Deleted with the buyer.
CREATE TABLE "buyer_ai_memory" (
    "buyerId" TEXT NOT NULL,
    "budgetIqd" INTEGER,
    "city" TEXT,
    "sizes" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "likedBrands" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "rejectedBrands" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "buyer_ai_memory_pkey" PRIMARY KEY ("buyerId")
);

ALTER TABLE "buyer_ai_memory" ADD CONSTRAINT "buyer_ai_memory_buyerId_fkey" FOREIGN KEY ("buyerId") REFERENCES "buyers"("id") ON DELETE CASCADE ON UPDATE CASCADE;
