package com.lanicenter.buyer.ui.screens

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.ShoppingBag
import androidx.compose.material.icons.filled.SupportAgent
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.lanicenter.buyer.l10n.LaniL10n
import com.lanicenter.buyer.ui.theme.LaniColors
import kotlinx.coroutines.launch

private fun t(key: String, fallback: String) = LaniL10n.t(key, fallback)

object OnboardingPrefs {
    const val PREFS = "lani_buyer"
    const val KEY = "lani_onboarding_done"

    fun isDone(context: Context): Boolean =
        context.applicationContext
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(KEY, false)

    fun markDone(context: Context) {
        context.applicationContext
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY, true)
            .apply()
    }
}

private data class OnboardingSlide(
    val icon: ImageVector,
    val titleKey: String,
    val titleFb: String,
    val bodyKey: String,
    val bodyFb: String,
)

/** Light first-launch onboarding (Flutter onboarding — 3 info slides). */
@Composable
fun OnboardingScreen(onFinished: () -> Unit) {
    val slides = listOf(
        OnboardingSlide(
            Icons.Filled.ShoppingBag,
            "onboarding_shop_title", "Shop everything in one place",
            "onboarding_shop_body",
            "Retail or wholesale — browse every kind of product from sellers and factories, like a full marketplace.",
        ),
        OnboardingSlide(
            Icons.Filled.CreditCard,
            "onboarding_pay_title", "Pay with local wallets",
            "onboarding_pay_body",
            "Cash on delivery or Iraqi wallets (FIB, FastPay, Zain, Qi) when the seller connects them.",
        ),
        OnboardingSlide(
            Icons.Filled.SupportAgent,
            "onboarding_support_title", "Support when you need it",
            "onboarding_support_body",
            "Ask about orders, shipping, or your account — live chat is in the app.",
        ),
    )
    val pagerState = rememberPagerState(pageCount = { slides.size })
    val scope = rememberCoroutineScope()
    val last = slides.lastIndex

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
            .padding(top = 8.dp),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp),
            horizontalArrangement = Arrangement.End,
        ) {
            TextButton(onClick = onFinished) {
                Text(
                    t("onboarding_skip", "Skip"),
                    color = LaniColors.Ocean,
                    fontWeight = FontWeight.Bold,
                )
            }
        }

        Text(
            text = "Lani Center",
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.Black,
            color = LaniColors.Ocean,
            modifier = Modifier
                .align(Alignment.CenterHorizontally)
                .padding(top = 4.dp),
        )

        HorizontalPager(
            state = pagerState,
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth(),
        ) { page ->
            val slide = slides[page]
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(horizontal = 32.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Box(
                    modifier = Modifier
                        .size(96.dp)
                        .background(LaniColors.OceanSoft, CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        slide.icon,
                        contentDescription = null,
                        tint = LaniColors.Ocean,
                        modifier = Modifier.size(44.dp),
                    )
                }
                Spacer(Modifier.height(28.dp))
                Text(
                    t(slide.titleKey, slide.titleFb),
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.Black,
                    color = LaniColors.Ocean,
                    textAlign = TextAlign.Center,
                )
                Spacer(Modifier.height(12.dp))
                Text(
                    t(slide.bodyKey, slide.bodyFb),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
            }
        }

        Row(
            modifier = Modifier
                .align(Alignment.CenterHorizontally)
                .padding(bottom = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            repeat(slides.size) { i ->
                val on = i == pagerState.currentPage
                Box(
                    modifier = Modifier
                        .height(8.dp)
                        .width(if (on) 20.dp else 8.dp)
                        .background(
                            if (on) LaniColors.Ocean else MaterialTheme.colorScheme.outlineVariant,
                            RoundedCornerShape(99.dp),
                        ),
                )
            }
        }

        Button(
            onClick = {
                if (pagerState.currentPage >= last) {
                    onFinished()
                } else {
                    scope.launch {
                        pagerState.animateScrollToPage(pagerState.currentPage + 1)
                    }
                }
            },
            colors = ButtonDefaults.buttonColors(containerColor = LaniColors.Ocean),
            shape = RoundedCornerShape(14.dp),
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 24.dp, vertical = 24.dp),
        ) {
            Text(
                if (pagerState.currentPage >= last) {
                    t("onboarding_start", "Start shopping")
                } else {
                    t("onboarding_next", "Next")
                },
                fontWeight = FontWeight.SemiBold,
            )
        }
    }
}
