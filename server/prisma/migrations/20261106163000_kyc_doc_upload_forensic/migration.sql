-- Forensic action for KYC document uploads (capture assist metadata).
ALTER TYPE "SellerForensicAction" ADD VALUE IF NOT EXISTS 'KYC_DOC_UPLOAD';
