package com.lanicenter.buyer.model

import android.content.Context
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.ShoppingBag
import androidx.compose.material.icons.filled.Store
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import com.lanicenter.buyer.ui.theme.LaniColors

/**
 * Top app verticals — mirrors Flutter `AppVertical`
 * (`shop` / `cars` / `realEstate` / `marketplace`).
 */
enum class AppVertical(
    /** Flutter enum `name` / SharedPreferences value. */
    val storageValue: String,
    /** Storefront `GET /products?kind=` — shop maps to `items`. */
    val apiKind: String,
    val labelKey: String,
    val labelFallback: String,
    val accent: Color,
    /** Soft background wash — Flutter `AppVertical.wash`. */
    val wash: Color,
    val bannerKey: String,
    val bannerFallback: String,
    val systemIcon: ImageVector,
) {
    Shop(
        storageValue = "shop",
        apiKind = "items",
        labelKey = "vertical_shop",
        labelFallback = "Shop",
        accent = LaniColors.Ocean,
        wash = Color(0xFFEFF6FF),
        bannerKey = "",
        bannerFallback = "",
        systemIcon = Icons.Filled.ShoppingBag,
    ),
    Cars(
        storageValue = "cars",
        apiKind = "cars",
        labelKey = "vertical_cars",
        labelFallback = "Cars",
        accent = LaniColors.Ocean,
        wash = Color(0xFFEFF6FF),
        bannerKey = "vertical_cars_banner",
        bannerFallback = "Start selling",
        systemIcon = Icons.Filled.DirectionsCar,
    ),
    RealEstate(
        storageValue = "realEstate",
        apiKind = "realestate",
        labelKey = "vertical_real_estate",
        labelFallback = "Real Estate",
        accent = Color(0xFFEA580C),
        wash = Color(0xFFFFF7ED),
        bannerKey = "vertical_re_banner",
        bannerFallback = "Sell your property now",
        systemIcon = Icons.Filled.Home,
    ),
    Marketplace(
        storageValue = "marketplace",
        apiKind = "marketplace",
        labelKey = "vertical_marketplace",
        labelFallback = "Marketplace",
        accent = Color(0xFF374151),
        wash = Color(0xFFF3F4F6),
        bannerKey = "vertical_mkt_banner",
        bannerFallback = "Best offers",
        systemIcon = Icons.Filled.Store,
    );

    companion object {
        const val PREFS_KEY = "lani_app_vertical"
        private const val PREFS = "lani_buyer"

        fun fromStorage(raw: String?): AppVertical = when (raw?.trim()) {
            "cars" -> Cars
            "realEstate" -> RealEstate
            "marketplace" -> Marketplace
            else -> Shop
        }

        fun load(context: Context): AppVertical {
            val prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            return fromStorage(prefs.getString(PREFS_KEY, null))
        }

        fun save(context: Context, vertical: AppVertical) {
            context.applicationContext
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putString(PREFS_KEY, vertical.storageValue)
                .apply()
        }
    }
}
