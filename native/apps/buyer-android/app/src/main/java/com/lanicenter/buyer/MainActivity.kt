package com.lanicenter.buyer

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Category
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.LocalOffer
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.key
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.fragment.app.FragmentActivity
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.lanicenter.buyer.l10n.LaniL10n
import com.lanicenter.buyer.ui.chrome.LaniBuyerDock
import com.lanicenter.buyer.ui.chrome.LaniDockTab
import com.lanicenter.buyer.ui.screens.AIAssistantScreen
import com.lanicenter.buyer.ui.screens.AddressesScreen
import com.lanicenter.buyer.ui.screens.BiometricLockGate
import com.lanicenter.buyer.ui.screens.CartScreen
import com.lanicenter.buyer.ui.screens.CategoriesScreen
import com.lanicenter.buyer.ui.screens.CheckoutScreen
import com.lanicenter.buyer.ui.screens.DealsScreen
import com.lanicenter.buyer.ui.screens.EditProfileScreen
import com.lanicenter.buyer.ui.screens.ForceUpdateGate
import com.lanicenter.buyer.ui.screens.FollowingScreen
import com.lanicenter.buyer.ui.screens.HomeScreen
import com.lanicenter.buyer.ui.screens.LoyaltyScreen
import com.lanicenter.buyer.ui.screens.CompareScreen
import com.lanicenter.buyer.ui.screens.NotificationsScreen
import com.lanicenter.buyer.ui.screens.OnboardingPrefs
import com.lanicenter.buyer.ui.screens.OnboardingScreen
import com.lanicenter.buyer.ui.screens.OrderDetailScreen
import com.lanicenter.buyer.ui.screens.OrdersScreen
import com.lanicenter.buyer.ui.screens.ProductDetailScreen
import com.lanicenter.buyer.ui.screens.ProfileScreen
import com.lanicenter.buyer.ui.screens.SearchScreen
import com.lanicenter.buyer.ui.screens.SettingsScreen
import com.lanicenter.buyer.ui.screens.SupplierScreen
import com.lanicenter.buyer.ui.screens.SuppliersListScreen
import com.lanicenter.buyer.ui.screens.SupportChatScreen
import com.lanicenter.buyer.ui.screens.WishlistScreen
import com.lanicenter.buyer.ui.theme.LaniBuyerTheme
import com.lanicenter.buyer.ui.theme.LaniColors
import java.net.URLDecoder
import java.net.URLEncoder
import java.nio.charset.StandardCharsets
import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge

/** FragmentActivity required for AndroidX BiometricPrompt. */
class MainActivity : FragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        LaniL10n.init(this)
        setContent {
            var lang by remember { mutableStateOf(LaniL10n.language) }
            var onboardingDone by remember { mutableStateOf(OnboardingPrefs.isDone(this@MainActivity)) }
            val layoutDir = if (LaniL10n.isRtl) LayoutDirection.Rtl else LayoutDirection.Ltr

            CompositionLocalProvider(LocalLayoutDirection provides layoutDir) {
                key(lang) {
                    LaniBuyerTheme {
                        ForceUpdateGate()
                        BiometricLockGate()

                        if (!onboardingDone) {
                            OnboardingScreen(
                                onFinished = {
                                    OnboardingPrefs.markDone(this@MainActivity)
                                    onboardingDone = true
                                },
                            )
                        } else {
                        val navController = rememberNavController()
                        var cartBadge by remember { mutableIntStateOf(0) }
                        val api = remember { com.lanicenter.buyer.network.ApiClient(this@MainActivity) }
                        val backStack by navController.currentBackStackEntryAsState()
                        val current = backStack?.destination?.route
                        LaunchedEffect(current) {
                            if (!api.accessToken.isNullOrBlank()) {
                                cartBadge = runCatching { api.cart().itemCount }.getOrDefault(0)
                            } else {
                                cartBadge = 0
                            }
                        }
                        val dockTabs = listOf(
                            LaniDockTab("home", LaniL10n.t("nav_home", "Home"), Icons.Filled.Home),
                            LaniDockTab("categories", LaniL10n.t("nav_categories", "Categories"), Icons.Filled.Category),
                            LaniDockTab("deals", LaniL10n.t("nav_deals", "Deals"), Icons.Filled.LocalOffer),
                            LaniDockTab("cart", LaniL10n.t("nav_cart", "Cart"), Icons.Filled.ShoppingCart, badge = cartBadge),
                            LaniDockTab("profile", LaniL10n.t("nav_profile", "Profile"), Icons.Filled.Person),
                        )
                        val showBottomBar = current in dockTabs.map { it.route }

                        fun openProduct(id: String) {
                            val encoded = URLEncoder.encode(id, StandardCharsets.UTF_8.toString())
                            navController.navigate("product/$encoded")
                        }

                        fun openOrder(id: String) {
                            val encoded = URLEncoder.encode(id, StandardCharsets.UTF_8.toString())
                            navController.navigate("order/$encoded")
                        }

                        fun openSupplier(id: String) {
                            val encoded = URLEncoder.encode(id, StandardCharsets.UTF_8.toString())
                            navController.navigate("supplier/$encoded")
                        }

                        Scaffold(
                            containerColor = LaniColors.canvas,
                            bottomBar = {},
                        ) { padding ->
                            Box(
                                Modifier
                                    .fillMaxSize()
                                    .padding(padding),
                            ) {
                            NavHost(
                                navController = navController,
                                startDestination = "home",
                                modifier = Modifier
                                    .fillMaxSize()
                                    .padding(bottom = if (showBottomBar) 88.dp else 0.dp),
                            ) {
                                composable("home") {
                                    HomeScreen(
                                        onProductClick = ::openProduct,
                                        onOpenSearch = { navController.navigate("search") },
                                        onOpenNotifications = { navController.navigate("notifications") },
                                        onOpenSuppliers = { navController.navigate("suppliers") },
                                        onOpenSupplier = ::openSupplier,
                                        onOpenAi = { navController.navigate("ai") },
                                    )
                                }
                                composable("categories") { CategoriesScreen(onProductClick = ::openProduct) }
                                composable("deals") { DealsScreen(onProductClick = ::openProduct) }
                                composable("cart") {
                                    CartScreen(
                                        onCheckout = { navController.navigate("checkout") },
                                        onBrowse = {
                                            navController.navigate("home") {
                                                popUpTo("home") { inclusive = true }
                                                launchSingleTop = true
                                            }
                                        },
                                    )
                                }
                                composable("profile") {
                                    ProfileScreen(
                                        onOpenWishlist = { navController.navigate("wishlist") },
                                        onOpenOrders = { navController.navigate("orders") },
                                        onOpenSupport = { navController.navigate("support") },
                                        onOpenAddresses = { navController.navigate("addresses") },
                                        onOpenSettings = { navController.navigate("settings") },
                                        onOpenNotifications = { navController.navigate("notifications") },
                                        onOpenSuppliers = { navController.navigate("suppliers") },
                                        onOpenEditProfile = { navController.navigate("edit-profile") },
                                        onOpenFollowing = { navController.navigate("following") },
                                        onOpenLoyalty = { navController.navigate("loyalty") },
                                        onOpenCompare = { navController.navigate("compare") },
                                        onOpenAi = { navController.navigate("ai") },
                                        onLanguageChanged = { code ->
                                            LaniL10n.setLanguage(this@MainActivity, code)
                                            lang = code
                                        },
                                    )
                                }
                                composable("search") {
                                    SearchScreen(
                                        onBack = { navController.popBackStack() },
                                        onProductClick = ::openProduct,
                                    )
                                }
                                composable("wishlist") {
                                    WishlistScreen(
                                        onBack = { navController.popBackStack() },
                                        onProductClick = ::openProduct,
                                    )
                                }
                                composable("orders") {
                                    OrdersScreen(
                                        onBack = { navController.popBackStack() },
                                        onOpenOrder = ::openOrder,
                                    )
                                }
                                composable(
                                    route = "order/{id}",
                                    arguments = listOf(navArgument("id") { type = NavType.StringType }),
                                ) { entry ->
                                    val raw = entry.arguments?.getString("id").orEmpty()
                                    val id = URLDecoder.decode(raw, StandardCharsets.UTF_8.toString())
                                    OrderDetailScreen(
                                        orderId = id,
                                        onBack = { navController.popBackStack() },
                                    )
                                }
                                composable("notifications") {
                                    NotificationsScreen(
                                        onBack = { navController.popBackStack() },
                                        onOpenOrder = ::openOrder,
                                        onOpenProfile = {
                                            navController.navigate("profile") {
                                                popUpTo("home")
                                                launchSingleTop = true
                                            }
                                        },
                                    )
                                }
                                composable("suppliers") {
                                    SuppliersListScreen(
                                        onBack = { navController.popBackStack() },
                                        onOpenSupplier = ::openSupplier,
                                    )
                                }
                                composable(
                                    route = "supplier/{id}",
                                    arguments = listOf(navArgument("id") { type = NavType.StringType }),
                                ) { entry ->
                                    val raw = entry.arguments?.getString("id").orEmpty()
                                    val id = URLDecoder.decode(raw, StandardCharsets.UTF_8.toString())
                                    SupplierScreen(
                                        supplierId = id,
                                        onBack = { navController.popBackStack() },
                                        onProductClick = ::openProduct,
                                    )
                                }
                                composable("addresses") {
                                    AddressesScreen(onBack = { navController.popBackStack() })
                                }
                                composable("edit-profile") {
                                    EditProfileScreen(onBack = { navController.popBackStack() })
                                }
                                composable("following") {
                                    FollowingScreen(
                                        onBack = { navController.popBackStack() },
                                        onOpenSupplier = ::openSupplier,
                                    )
                                }
                                composable("loyalty") {
                                    LoyaltyScreen(onBack = { navController.popBackStack() })
                                }
                                composable("compare") {
                                    CompareScreen(
                                        onBack = { navController.popBackStack() },
                                        onProductClick = ::openProduct,
                                    )
                                }
                                composable("settings") {
                                    SettingsScreen(
                                        onBack = { navController.popBackStack() },
                                        onLanguageChanged = { code ->
                                            LaniL10n.setLanguage(this@MainActivity, code)
                                            lang = code
                                        },
                                        onOpenSupport = { navController.navigate("support") },
                                    )
                                }
                                composable("checkout") {
                                    CheckoutScreen(
                                        onBack = { navController.popBackStack() },
                                        onDone = {
                                            navController.navigate("orders") {
                                                popUpTo("cart") { inclusive = false }
                                            }
                                        },
                                    )
                                }
                                composable("support") {
                                    SupportChatScreen(onBack = { navController.popBackStack() })
                                }
                                composable("ai") {
                                    AIAssistantScreen(
                                        onBack = { navController.popBackStack() },
                                        onProductClick = ::openProduct,
                                        onOpenSearch = { navController.navigate("search") },
                                        onOpenCart = {
                                            navController.navigate("cart") {
                                                popUpTo("home")
                                                launchSingleTop = true
                                            }
                                        },
                                        onOpenOrders = { navController.navigate("orders") },
                                        onOpenSupport = { navController.navigate("support") },
                                        onOpenWishlist = { navController.navigate("wishlist") },
                                    )
                                }
                                composable(
                                    route = "product/{id}",
                                    arguments = listOf(navArgument("id") { type = NavType.StringType }),
                                ) { entry ->
                                    val raw = entry.arguments?.getString("id").orEmpty()
                                    val id = URLDecoder.decode(raw, StandardCharsets.UTF_8.toString())
                                    ProductDetailScreen(
                                        productId = id,
                                        onBack = { navController.popBackStack() },
                                    )
                                }
                            }
                            if (showBottomBar) {
                                LaniBuyerDock(
                                    tabs = dockTabs,
                                    selectedRoute = current,
                                    onSelect = { route ->
                                        navController.navigate(route) {
                                            popUpTo(navController.graph.startDestinationId) {
                                                saveState = true
                                            }
                                            launchSingleTop = true
                                            restoreState = true
                                        }
                                    },
                                    modifier = Modifier.align(Alignment.BottomCenter),
                                )
                            }
                            }
                        }
                        }
                    }
                }
            }
        }
    }
}
