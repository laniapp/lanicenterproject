package com.lanicenter.buyer.network

data class Product(
    val id: String,
    val name: String,
    val nameEn: String? = null,
    val nameCkb: String? = null,
    val nameAr: String? = null,
    val brand: String? = null,
    val category: String? = null,
    val condition: String? = null,
    val price: Double = 0.0,
    val retailPrice: Double = 0.0,
    val image: String? = null,
    val inStock: Boolean = true,
    val priceUnit: String = "IQD",
    val discountPercent: Int = 0,
    val variants: List<ProductVariant> = emptyList(),
    val priceTiers: List<PriceTier> = emptyList(),
    val summary: String? = null,
    val sponsored: Boolean = false,
)

data class LoyaltyAccount(
    val points: Int = 0,
    val tier: String = "BRONZE",
)

data class LoyaltyEarnPreview(
    val cartTotal: Double = 0.0,
    val tier: String = "BRONZE",
    val earnRate: Double = 0.01,
    val pointsPreview: Int = 0,
)

data class AiChatTurn(
    val role: String,
    val content: String,
)

data class AiChatAction(
    val type: String,
    val query: String? = null,
    val productId: String? = null,
)

data class AiChatReply(
    val reply: String,
    val searchQuery: String? = null,
    val productIds: List<String> = emptyList(),
    val suggestions: List<String> = emptyList(),
    val actions: List<AiChatAction> = emptyList(),
    val remaining: Int? = null,
    val limit: Int? = null,
    val plusActive: Boolean = false,
)

data class AiBubble(
    val id: String = java.util.UUID.randomUUID().toString(),
    val role: String,
    val text: String,
    val productIds: List<String> = emptyList(),
    val suggestions: List<String> = emptyList(),
    val actions: List<AiChatAction> = emptyList(),
    val searchQuery: String? = null,
)

enum class CompareToggleResult { ADDED, REMOVED, FULL }

data class ProductVariant(
    val id: String,
    val sku: String = "",
    val title: String = "",
    val retailPrice: Double = 0.0,
    val stock: Int = 0,
    val isAvailable: Boolean = true,
    val imageUrl: String? = null,
    val attributes: Map<String, String> = emptyMap(),
) {
    val label: String
        get() = title.ifBlank {
            attributes.entries.joinToString(" · ") { "${it.key}: ${it.value}" }
                .ifBlank { sku.ifBlank { id } }
        }

    val inStock: Boolean get() = isAvailable && stock > 0
}

data class PriceTier(
    val tier: String = "",
    val minQty: Int = 1,
    val unitPrice: Double = 0.0,
)

data class Category(
    val id: String,
    val name: String,
    val nameEn: String? = null,
    val nameCkb: String? = null,
    val nameAr: String? = null,
    val level: Int = 1,
    val image: String? = null,
)

data class DiscoveryBanner(
    val id: String,
    val title: String,
    val image: String? = null,
    val subtitle: String? = null,
)

data class DiscoveryData(
    val brand: String = "Lani Center",
    val materials: List<DiscoveryBanner> = emptyList(),
    val categories: List<Category> = emptyList(),
    val featured: List<Product> = emptyList(),
    val vip: List<Product> = emptyList(),
    val deals: List<Product> = emptyList(),
    val collections: List<DiscoveryBanner> = emptyList(),
    val suppliers: List<DiscoveryBanner> = emptyList(),
)

data class Supplier(
    val id: String,
    val name: String,
    val nameEn: String? = null,
    val nameCkb: String? = null,
    val nameAr: String? = null,
    val logo: String? = null,
    val cover: String? = null,
    val city: String? = null,
    val website: String? = null,
    val bio: String? = null,
    val verified: Boolean = false,
    val topRated: Boolean = false,
    val ratingAvg: Double? = null,
    val reviewCount: Int = 0,
    val following: Boolean = false,
    val followerCount: Int = 0,
)

data class SupplierDetail(
    val supplier: Supplier,
    val products: List<Product> = emptyList(),
)

data class CartItem(
    val id: String,
    val productId: String,
    val variantId: String? = null,
    val quantity: Int,
    val unitPrice: Double,
    val lineTotal: Double,
    val productName: String? = null,
    val productImage: String? = null,
    val sellerName: String? = null,
    val sellerId: String? = null,
)

data class Cart(
    val items: List<CartItem> = emptyList(),
    val itemCount: Int = 0,
    val subtotal: Double = 0.0,
    val currency: String = "IQD",
)

data class Buyer(
    val id: String,
    val name: String,
    val email: String? = null,
    val phone: String? = null,
)

data class AuthTokens(
    val accessToken: String,
    val refreshToken: String? = null,
    val buyer: Buyer? = null,
)

/** Login may return tokens or require TOTP (Flutter BuyerLoginResult). */
sealed class LoginResult {
    data class Session(val tokens: AuthTokens) : LoginResult()
    data class MfaRequired(val mfaToken: String) : LoginResult()
}

class MfaRequiredException(val mfaToken: String) : Exception("2FA required")

data class WishlistItem(
    val id: String,
    val productId: String,
    val product: Product?,
)

data class BuyerAddress(
    val id: String,
    val fullName: String,
    val phone: String,
    val governorate: String,
    val district: String,
    val landmark: String,
    val isDefault: Boolean = false,
    val latitude: Double? = null,
    val longitude: Double? = null,
)

data class OrderSummary(
    val id: String,
    val status: String,
    val total: Double = 0.0,
    val currency: String = "IQD",
    val paymentMethod: String = "COD",
    val paymentStatus: String = "NOT_REQUIRED",
    val governorate: String? = null,
    val district: String? = null,
    val createdAt: String? = null,
    val parcelsCount: Int = 0,
)

data class OrderLine(
    val productId: String,
    val variantId: String? = null,
    val name: String,
    val quantity: Int,
    val unitPrice: Double = 0.0,
    val lineTotal: Double = 0.0,
    val image: String? = null,
)

data class OrderDetail(
    val id: String,
    val status: String,
    val total: Double = 0.0,
    val currency: String = "IQD",
    val paymentMethod: String = "COD",
    val paymentStatus: String = "NOT_REQUIRED",
    val customerName: String? = null,
    val phone: String? = null,
    val governorate: String? = null,
    val district: String? = null,
    val landmark: String? = null,
    val createdAt: String? = null,
    val items: List<OrderLine> = emptyList(),
    val tracking: OrderTracking? = null,
)

data class TrackingEvent(
    val key: String = "",
    val label: String = "",
    val at: String? = null,
    val done: Boolean = false,
    val note: String? = null,
)

data class OrderTracking(
    val currentStatus: String = "",
    val trackingCode: String? = null,
    val pipeline: List<String> = listOf("PENDING", "PROCESSING", "DISPATCHED", "DELIVERED"),
    val timeline: List<TrackingEvent> = emptyList(),
)

data class CheckoutRequest(
    val customerName: String,
    val phone: String,
    val governorate: String,
    val district: String,
    val landmark: String,
    val paymentMethod: String,
    val latitude: Double? = null,
    val longitude: Double? = null,
    val couponCode: String? = null,
    val vip: Boolean = false,
    val appChannel: Boolean = false,
    val qiNative: Boolean = false,
    val qiInAppCard: Boolean = false,
    val clientChannel: String = "app",
)

data class CheckoutResult(
    val status: String,
    val paymentMethod: String?,
    val orderId: String?,
    val orderCount: Int,
    val paymentStatus: String? = null,
    val payment: PaymentInfo? = null,
    val rawMessage: String? = null,
)

data class PaymentInfo(
    val qrCode: String? = null,
    val readableCode: String? = null,
    val deepLink: String? = null,
)

data class PaymentStatus(
    val orderId: String,
    val paymentStatus: String,
    val status: String,
    val paymentMethod: String? = null,
    val payment: PaymentInfo? = null,
)

data class SupportSession(
    val authToken: String,
    val pubsubToken: String? = null,
    val cableUrl: String? = null,
    val contactId: Int? = null,
    val welcomeTitle: String = "Lani Center Support",
    val welcomeTagline: String = "",
    val outOfOfficeMessage: String = "",
    val csatEnabled: Boolean = false,
)

data class SupportMessage(
    val id: Int,
    val content: String,
    val isFromBuyer: Boolean,
    val createdAt: String? = null,
    val senderName: String? = null,
    val contentType: String = "text",
)

enum class UpdateSeverity { NONE, SOFT, FORCE }

data class UpdateCheckResult(
    val severity: UpdateSeverity,
    val storeUrl: String? = null,
    val minVersion: String? = null,
    val currentVersion: String? = null,
    val liveVersion: String? = null,
)

object PaymentMethods {
    data class Option(val id: String, val label: String, val type: String = "wallet")

    /** Flutter checkout filters COD out — wallet-first defaults. */
    val WALLET = listOf(
        Option("FIB", "FIB"),
        Option("FASTPAY", "FastPay"),
        Option("ZAIN", "ZainCash"),
        Option("QI", "Qi / SuperQi"),
        Option("ASIAPAY", "AsiaPay"),
    )

    val ALL = listOf(Option("COD", "Cash on delivery (COD)", type = "cod")) + WALLET
}

class ApiException(
    val code: Int,
    override val message: String,
    val errorKey: String? = null,
    val remaining: Int? = null,
    val limit: Int? = null,
    val plusActive: Boolean = false,
) : Exception(message)
