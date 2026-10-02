#!/usr/bin/env bash
# Full diverse dropship re-seed (~50 ASIN pool, ~5500 products).
# Run on Linux from server/ after git pull or after extracting the PC pack.
set -euo pipefail
cd "$(dirname "$0")"
chmod +x scripts/RESEED-DIVERSE-CATALOG-LINUX.sh
exec bash scripts/RESEED-DIVERSE-CATALOG-LINUX.sh
