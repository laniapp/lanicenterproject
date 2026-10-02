-- Allow buyer/seller/admin cancel to persist on Order.status
ALTER TYPE "OrderStatus" ADD VALUE IF NOT EXISTS 'CANCELLED';
