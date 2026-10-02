// File: lib/core/constants/cart_limits.dart

/// Upper bound for a single line quantity in the buyer UI.
/// Sane cap that still lets bulk buyers place large orders — real availability
/// is enforced against variant stock (`stock - stockReserved`).
const int kMaxBuyQuantity = 9999;
