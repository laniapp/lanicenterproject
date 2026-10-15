-- PUBLIC vs TEST data isolation (same apps, filter by login lane).

CREATE TYPE "DataLane" AS ENUM ('PUBLIC', 'TEST');

ALTER TABLE "buyers" ADD COLUMN "dataLane" "DataLane" NOT NULL DEFAULT 'PUBLIC';
ALTER TABLE "sellers" ADD COLUMN "dataLane" "DataLane" NOT NULL DEFAULT 'PUBLIC';
ALTER TABLE "platform_operators" ADD COLUMN "dataLane" "DataLane" NOT NULL DEFAULT 'PUBLIC';

CREATE INDEX "buyers_dataLane_idx" ON "buyers"("dataLane");
CREATE INDEX "sellers_dataLane_idx" ON "sellers"("dataLane");
CREATE INDEX "platform_operators_dataLane_idx" ON "platform_operators"("dataLane");
