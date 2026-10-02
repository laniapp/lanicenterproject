package com.lanicenter.app.appfunctions

import androidx.annotation.RequiresApi
import androidx.appfunctions.AppFunction
import androidx.appfunctions.AppFunctionInvalidArgumentException
import androidx.appfunctions.AppFunctionService
import androidx.appfunctions.AppFunctionServiceEntryPoint
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Entry point for on-device AI assistants (Gemini / system agents).
 *
 * KSP generates the concrete [LaniBuyerAppFunctionService] registered in the manifest.
 */
@RequiresApi(36)
@AppFunctionServiceEntryPoint(
    serviceName = "LaniBuyerAppFunctionService",
    appFunctionXmlFileName = "lani_buyer_app_function_service",
)
abstract class BaseLaniBuyerAppFunctionService : AppFunctionService() {
    private val api by lazy { StorefrontApi(this) }

    /**
     * Search the Lani Center catalog for products matching a free-text query.
     *
     * @param query Search text (product name, brand, category keywords).
     * @param limit Max products to return (1–24, default 8).
     */
    @AppFunction(isDescribedByKDoc = true)
    suspend fun searchProducts(
        query: String,
        limit: Int = 8,
    ): ProductSearchResult = withContext(Dispatchers.IO) {
        if (query.isBlank()) {
            throw AppFunctionInvalidArgumentException("query must not be empty")
        }
        api.searchProducts(query, limit)
    }

    /**
     * Get a single product by id from search results.
     *
     * @param productId Product id returned by searchProducts.
     */
    @AppFunction(isDescribedByKDoc = true)
    suspend fun getProduct(
        productId: String,
    ): ProductSummary = withContext(Dispatchers.IO) {
        api.getProduct(productId)
    }

    /**
     * Read the signed-in buyer's cart.
     *
     * Requires the buyer to be logged in inside the Lani Center app.
     */
    @AppFunction(isDescribedByKDoc = true)
    suspend fun getCart(): CartSnapshotResult = withContext(Dispatchers.IO) {
        api.getCart()
    }

    /**
     * Add or update a product quantity in the buyer's cart.
     *
     * Destructive write: call first with confirm=false to get a confirmation
     * prompt, then again with confirm=true after the user approves.
     *
     * @param productId Product id from searchProducts / getProduct.
     * @param quantity Desired quantity (must be >= 1 when confirming).
     * @param variantId Optional SKU / variant id.
     * @param confirm Must be true to apply the cart change.
     */
    @AppFunction(isDescribedByKDoc = true)
    suspend fun addToCart(
        productId: String,
        quantity: Int = 1,
        variantId: String? = null,
        confirm: Boolean = false,
    ): MutationResult = withContext(Dispatchers.IO) {
        if (productId.isBlank()) {
            throw AppFunctionInvalidArgumentException("productId is required")
        }
        if (quantity < 1) {
            throw AppFunctionInvalidArgumentException("quantity must be >= 1")
        }
        val variant = variantId?.trim().orEmpty()
        val variantNote = if (variant.isEmpty()) "" else " (variant $variant)"
        if (!confirm) {
            return@withContext MutationResult(
                success = false,
                message = "Confirm adding product $productId$variantNote with quantity $quantity to the cart. Call addToCart again with confirm=true after the user agrees.",
                needsConfirmation = true,
                orderId = "",
                cartItemCount = 0,
            )
        }
        val cart = api.upsertCart(
            productId = productId,
            quantity = quantity,
            variantId = variant.ifBlank { null },
        )
        MutationResult(
            success = true,
            message = "Cart updated. ${cart.itemCount} item(s) in cart.",
            needsConfirmation = false,
            orderId = "",
            cartItemCount = cart.itemCount,
        )
    }

    /**
     * Place an order from the current cart (Cash on Delivery by default).
     *
     * Destructive write: call first with confirm=false to preview, then with
     * confirm=true after explicit user approval. Prefer getCart first so the
     * user knows what will be ordered.
     *
     * @param customerName Recipient full name (defaults to signed-in profile when null).
     * @param phone Recipient phone (defaults to signed-in profile when null).
     * @param governorate Delivery governorate.
     * @param district Delivery district.
     * @param landmark Delivery landmark / street note.
     * @param paymentMethod Payment method code (default COD when null).
     * @param confirm Must be true to actually place the order.
     */
    @AppFunction(isDescribedByKDoc = true)
    suspend fun placeOrder(
        customerName: String? = null,
        phone: String? = null,
        governorate: String,
        district: String,
        landmark: String,
        paymentMethod: String? = null,
        confirm: Boolean = false,
    ): MutationResult = withContext(Dispatchers.IO) {
        val name = customerName?.trim().orEmpty()
            .ifBlank { AppFunctionsSession.buyerName(this@BaseLaniBuyerAppFunctionService) }
        val phoneResolved = phone?.trim().orEmpty()
            .ifBlank { AppFunctionsSession.buyerPhone(this@BaseLaniBuyerAppFunctionService) }
        if (name.isBlank() || phoneResolved.isBlank()) {
            throw AppFunctionInvalidArgumentException(
                "customerName and phone are required (or sign in so profile defaults are available).",
            )
        }
        if (governorate.isBlank() || district.isBlank() || landmark.isBlank()) {
            throw AppFunctionInvalidArgumentException(
                "governorate, district, and landmark are required for delivery.",
            )
        }
        val pay = paymentMethod?.trim().orEmpty().ifBlank { "COD" }
        val cart = api.getCart()
        if (cart.items.isEmpty()) {
            throw AppFunctionInvalidArgumentException("Cart is empty. Add products with addToCart first.")
        }
        val summary = cart.items.joinToString("; ") { "${it.title} x${it.quantity}" }
        if (!confirm) {
            return@withContext MutationResult(
                success = false,
                message = "Confirm placing a $pay order for $name ($phoneResolved) to $governorate / $district / $landmark. Items: $summary. Total: ${cart.total.ifBlank { "see app" }}. Call placeOrder again with confirm=true after the user agrees.",
                needsConfirmation = true,
                orderId = "",
                cartItemCount = cart.itemCount,
            )
        }
        api.checkout(
            customerName = name,
            phone = phoneResolved,
            governorate = governorate,
            district = district,
            landmark = landmark,
            paymentMethod = pay,
        )
    }

    /**
     * List recent orders for the signed-in buyer.
     *
     * @param limit Max orders to return (1–20, default 5).
     */
    @AppFunction(isDescribedByKDoc = true)
    suspend fun listOrders(
        limit: Int = 5,
    ): OrderListResult = withContext(Dispatchers.IO) {
        api.listOrders(limit)
    }
}
