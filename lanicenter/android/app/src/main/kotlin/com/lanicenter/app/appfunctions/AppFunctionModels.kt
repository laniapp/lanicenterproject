package com.lanicenter.app.appfunctions

import androidx.appfunctions.AppFunctionSerializable

/** A product summary returned from catalog search. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class ProductSummary(
    /** Stable product id (SPU). */
    val id: String,
    /** Display title. */
    val title: String,
    /** Price shown to the buyer (formatted or numeric string). */
    val price: String,
    /** Optional seller / store name. */
    val sellerName: String,
    /** Optional first variant id when the product has SKUs. */
    val defaultVariantId: String,
)

/** Result of [BaseLaniBuyerAppFunctionService.searchProducts]. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class ProductSearchResult(
    /** Matching products, newest / relevance ordered. */
    val products: List<ProductSummary>,
    /** Total matches reported by the API when available. */
    val total: Int,
)

/** One line in the authenticated buyer cart. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class CartLine(
    /** Product id. */
    val productId: String,
    /** Optional variant / SKU id. */
    val variantId: String,
    /** Line title. */
    val title: String,
    /** Quantity in cart. */
    val quantity: Int,
    /** Unit price string. */
    val unitPrice: String,
)

/** Snapshot of the current cart. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class CartSnapshotResult(
    /** Cart lines. */
    val items: List<CartLine>,
    /** Item count. */
    val itemCount: Int,
    /** Optional cart total string. */
    val total: String,
)

/**
 * Result of a mutating action.
 *
 * When [needsConfirmation] is true, the agent must show [message] to the user
 * and call again with confirm=true.
 */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class MutationResult(
    /** True when the write was applied. */
    val success: Boolean,
    /** Human-readable status or confirmation prompt. */
    val message: String,
    /** When true, re-invoke with confirm=true after user approval. */
    val needsConfirmation: Boolean,
    /** Optional order id after a successful placeOrder. */
    val orderId: String,
    /** Item count after cart mutation (0 when unused). */
    val cartItemCount: Int,
)

/** A recent order summary for the signed-in buyer. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class OrderSummary(
    /** Order id. */
    val id: String,
    /** Order status string from the API. */
    val status: String,
    /** Total amount string. */
    val total: String,
    /** Created-at ISO / display string when available. */
    val createdAt: String,
)

/** List of recent orders. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class OrderListResult(
    /** Orders, newest first. */
    val orders: List<OrderSummary>,
)
