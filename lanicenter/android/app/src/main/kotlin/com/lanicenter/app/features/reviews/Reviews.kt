package com.lanicenter.app.features.reviews

import android.view.HapticFeedbackConstants
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.lanicenter.app.ApiBase
import com.lanicenter.app.BuyerSession
import com.lanicenter.app.HttpBody
import com.lanicenter.app.Ocean
import com.lanicenter.app.TextLine
import com.lanicenter.app.getResult
import com.lanicenter.app.postResult
import kotlin.coroutines.coroutineContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.io.InterruptedIOException
import java.util.Locale
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

// Buyer reviews. Same routes as lanicenter/lib catalog_service and marketplace_api.
// GET  /api/storefront/products/{id}/reviews
// POST /api/storefront/products/{id}/reviews    { rating, comment }
// GET  /api/storefront/seller-reviews?sellerId=
// POST /api/storefront/seller-reviews          { sellerId, rating, comment }

private const val ProductRowLimit = 8
private const val SellerRowLimit = 5
private const val CommentLimit = 500

private val PageCanvas = Color(0xFFF2F2F7)
private val Ink = Color(0xFF1C1C1E)
private val Muted = Color(0xFF3C3C43)
private val StarGold = Color(0xFFF5A524)
private val StarEmpty = Color(0xFF3C3C43).copy(alpha = 0.55f)
private val Danger = Color(0xFFB42318)

internal data class BuyerReview(
    val id: String,
    val rating: Int,
    val comment: String,
    val buyerName: String,
    val createdAt: String,
    val mine: Boolean,
)

internal data class ReviewPage(
    val sellerName: String,
    val ratingAvg: Double?,
    val reviewCount: Int,
    val canReview: Boolean,
    val myReviewId: String?,
    val items: List<BuyerReview>,
)

private sealed interface ReviewFetch {
    data class Ready(val page: ReviewPage) : ReviewFetch
    data class Failed(val message: String) : ReviewFetch
}

private sealed interface ReviewPost {
    data object Saved : ReviewPost
    data class Failed(val message: String) : ReviewPost
}

private sealed interface Net {
    data class Ok(val body: HttpBody) : Net
    data object Timeout : Net
    data object Offline : Net
}

@Composable
fun ProductReviewsSection(
    productId: String,
    modifier: Modifier = Modifier,
    onSummary: (Double?, Int) -> Unit = { _, _ -> },
    onRequestSignIn: () -> Unit = {},
) {
    ReviewSection(
        reloadKey = productId,
        modifier = modifier,
        titleKey = "reviews_title",
        actionKey = "write_review",
        composerTitleKey = "write_review",
        emptyKey = "reviews_empty",
        rowLimit = ProductRowLimit,
        summaryStar = 22.dp,
        rowStar = 16.dp,
        summaryType = 18,
        nameType = 13,
        commentType = 14,
        showPurchaseHint = true,
        onSummary = onSummary,
        onRequestSignIn = onRequestSignIn,
        load = { ReviewApi.product(productId) },
        submit = { rating, comment -> ReviewApi.submitProduct(productId, rating, comment) },
    )
}

@Composable
fun SellerReviewsSection(
    sellerId: String,
    modifier: Modifier = Modifier,
    onRequestSignIn: () -> Unit = {},
) {
    ReviewSection(
        reloadKey = sellerId,
        modifier = modifier,
        titleKey = "seller_reviews_title",
        actionKey = "rate_seller",
        composerTitleKey = "seller_reviews_title",
        emptyKey = "seller_reviews_empty",
        rowLimit = SellerRowLimit,
        summaryStar = 20.dp,
        rowStar = 14.dp,
        summaryType = 16,
        nameType = 12,
        commentType = 13,
        showPurchaseHint = false,
        onSummary = { _, _ -> },
        onRequestSignIn = onRequestSignIn,
        load = { ReviewApi.seller(sellerId) },
        submit = { rating, comment -> ReviewApi.submitSeller(sellerId, rating, comment) },
    )
}

@Composable
private fun ReviewSection(
    reloadKey: String,
    modifier: Modifier,
    titleKey: String,
    actionKey: String,
    composerTitleKey: String,
    emptyKey: String,
    rowLimit: Int,
    summaryStar: Dp,
    rowStar: Dp,
    summaryType: Int,
    nameType: Int,
    commentType: Int,
    showPurchaseHint: Boolean,
    onSummary: (Double?, Int) -> Unit,
    onRequestSignIn: () -> Unit,
    load: () -> ReviewFetch,
    submit: (Int, String) -> ReviewPost,
) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    val summary = rememberUpdatedState(onSummary)
    val requestSignIn = rememberUpdatedState(onRequestSignIn)
    var phase by remember(reloadKey) { mutableStateOf(SectionPhase.Loading) }
    var page by remember(reloadKey) { mutableStateOf<ReviewPage?>(null) }
    var failure by remember(reloadKey) { mutableStateOf<String?>(null) }
    var notice by remember(reloadKey) { mutableStateOf<Notice?>(null) }
    var composer by remember(reloadKey) { mutableStateOf(false) }
    var askSignIn by remember(reloadKey) { mutableStateOf(false) }
    var resumeWrite by remember(reloadKey) { mutableStateOf(false) }
    var busy by remember(reloadKey) { mutableStateOf(false) }
    var submitting by remember(reloadKey) { mutableStateOf(false) }
    var formError by remember(reloadKey) { mutableStateOf<String?>(null) }
    var generation by remember(reloadKey) { mutableIntStateOf(0) }

    suspend fun reload(): ReviewPage? {
        val ticket = generation + 1
        generation = ticket
        phase = SectionPhase.Loading
        val result = withContext(Dispatchers.IO) { load() }
        coroutineContext.ensureActive()
        if (ticket != generation) return null
        return when (result) {
            is ReviewFetch.Ready -> {
                page = result.page
                failure = null
                phase = SectionPhase.Ready
                summary.value(result.page.ratingAvg, result.page.reviewCount)
                result.page
            }
            is ReviewFetch.Failed -> {
                failure = result.message
                phase = SectionPhase.Failed
                summary.value(null, 0)
                null
            }
        }
    }

    suspend fun openComposer() {
        BuyerSession.load(context)
        if (BuyerSession.token.isNullOrBlank()) {
            notice = Notice(ReviewCopy.line("auth_review"), ok = false)
            askSignIn = true
            resumeWrite = true
            return
        }
        val loaded = reload() ?: return
        coroutineContext.ensureActive()
        if (!loaded.canReview) {
            notice = Notice(ReviewCopy.line("err_review_not_purchased"), ok = false)
            return
        }
        formError = null
        composer = true
    }

    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, reloadKey) {
        val observer = LifecycleEventObserver { _, event ->
            if (event != Lifecycle.Event.ON_RESUME || !resumeWrite) return@LifecycleEventObserver
            resumeWrite = false
            BuyerSession.load(context)
            if (!BuyerSession.token.isNullOrBlank()) {
                scope.launch {
                    if (busy) return@launch
                    busy = true
                    try {
                        openComposer()
                    } finally {
                        busy = false
                    }
                }
            }
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }

    LaunchedEffect(reloadKey) {
        BuyerSession.load(context)
        reload()
    }
    LaunchedEffect(notice) {
        if (notice != null) {
            delay(2200)
            notice = null
        }
    }

    val loading = phase == SectionPhase.Loading
    val canReview = page?.canReview == true
    Column(
        modifier.fillMaxWidth().padding(top = 18.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            TextLine(
                ReviewCopy.line(titleKey),
                16,
                Ink,
                FontWeight.ExtraBold,
                Modifier.weight(1f),
            )
            val enabled = !loading && !busy && !submitting
            val interaction = remember { MutableInteractionSource() }
            val pressed by interaction.collectIsPressedAsState()
            val scale by animateFloatAsState(
                targetValue = if (pressed && enabled) 0.96f else 1f,
                animationSpec = tween(durationMillis = 180),
                label = "review-action",
            )
            TextLine(
                ReviewCopy.line(actionKey),
                16,
                Ocean.copy(alpha = if (enabled) 1f else 0.4f),
                FontWeight.Bold,
                Modifier
                    .scale(scale)
                    .clickable(
                        interactionSource = interaction,
                        indication = null,
                        enabled = enabled,
                    ) {
                        scope.launch {
                            if (busy) return@launch
                            busy = true
                            try {
                                openComposer()
                            } finally {
                                busy = false
                            }
                        }
                    }
                    .padding(horizontal = 8.dp, vertical = 4.dp),
            )
        }
        val sellerName = page?.sellerName.orEmpty()
        if (sellerName.isNotEmpty()) {
            TextLine(sellerName, 13, Muted, FontWeight.Medium)
        }
        if (showPurchaseHint && !loading && !canReview) {
            TextLine(ReviewCopy.line("review_need_purchase"), 13, Muted, FontWeight.Normal)
        }
        notice?.let { item ->
            TextLine(item.text, 13, if (item.ok) Ocean else Danger, FontWeight.Medium)
        }
        when (phase) {
            SectionPhase.Loading -> {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(72.dp)
                        .background(Color.White, RoundedCornerShape(16.dp)),
                )
            }
            SectionPhase.Failed -> {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    TextLine(failure ?: ReviewCopy.line("err_generic"), 14, Danger, FontWeight.Medium)
                    TextLine(
                        ReviewCopy.line("retry"),
                        16,
                        Ocean,
                        FontWeight.SemiBold,
                        Modifier.clickable {
                            scope.launch { reload() }
                        }.padding(vertical = 4.dp),
                    )
                }
            }
            SectionPhase.Ready -> {
                val current = page
                val items = current?.items.orEmpty()
                val count = current?.reviewCount ?: 0
                if (showPurchaseHint && (count == 0 || items.isEmpty())) {
                    TextLine(ReviewCopy.line(emptyKey), 14, Muted, FontWeight.Normal)
                } else {
                    SummaryRow(
                        avg = current?.ratingAvg,
                        count = count,
                        star = summaryStar,
                        type = summaryType,
                    )
                    if (items.isEmpty()) {
                        TextLine(ReviewCopy.line(emptyKey), 14, Muted, FontWeight.Normal)
                    } else {
                        items.take(rowLimit).forEach { row ->
                            ReviewRow(row, rowStar, nameType, commentType)
                        }
                    }
                }
            }
        }
    }

    if (askSignIn) {
        Dialog(onDismissRequest = {
            askSignIn = false
            resumeWrite = false
        }) {
            Column(
                Modifier
                    .widthIn(max = 420.dp)
                    .clip(RoundedCornerShape(20.dp))
                    .background(Color.White)
                    .padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                TextLine(ReviewCopy.line("auth_review"), 16, Ink, FontWeight.Medium)
                TextLine(
                    ReviewCopy.line("sign_in"),
                    16,
                    Color.White,
                    FontWeight.SemiBold,
                    Modifier
                        .clip(RoundedCornerShape(24.dp))
                        .background(Ocean)
                        .clickable {
                            askSignIn = false
                            requestSignIn.value()
                        }
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                )
                TextLine(
                    ReviewCopy.line("profile_cancel"),
                    16,
                    Muted,
                    FontWeight.SemiBold,
                    Modifier.clickable {
                        askSignIn = false
                        resumeWrite = false
                    }.padding(vertical = 4.dp),
                )
            }
        }
    }

    if (composer) {
        ReviewComposer(
            title = ReviewCopy.line(composerTitleKey),
            busy = submitting,
            error = formError,
            onDismiss = { if (!submitting) composer = false },
            onSubmit = { rating, comment ->
                scope.launch {
                    if (submitting) return@launch
                    val problem = ReviewApi.validate(rating, comment)
                    if (problem != null) {
                        formError = problem
                        return@launch
                    }
                    submitting = true
                    try {
                        val result = withContext(Dispatchers.IO) { submit(rating, comment) }
                        if (!isActive) return@launch
                        when (result) {
                            ReviewPost.Saved -> {
                                view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                                composer = false
                                notice = Notice(ReviewCopy.line("review_saved"), ok = true)
                                reload()
                            }
                            is ReviewPost.Failed -> formError = result.message
                        }
                    } finally {
                        submitting = false
                    }
                }
            },
        )
    }
}

private enum class SectionPhase { Loading, Ready, Failed }

private data class Notice(val text: String, val ok: Boolean)

@Composable
private fun SummaryRow(avg: Double?, count: Int, star: Dp, type: Int) {
    val label = "${ReviewCopy.average(avg)} ${ReviewCopy.count(count)}"
    Row(
        Modifier.semantics(mergeDescendants = true) { contentDescription = label },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        StarIcon(filled = true, size = star)
        TextLine(ReviewCopy.average(avg), type, Ink, FontWeight.Black, tabular = true)
        TextLine(ReviewCopy.count(count), 14, Muted, FontWeight.Medium, Modifier.padding(start = 4.dp))
    }
}

@Composable
private fun ReviewRow(row: BuyerReview, star: Dp, nameType: Int, commentType: Int) {
    Column(Modifier.fillMaxWidth().padding(bottom = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            StarRow(rating = row.rating, size = star, onPick = null)
            BasicText(
                text = row.buyerName,
                modifier = Modifier.weight(1f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = TextStyle(color = Ink, fontSize = nameType.sp, fontWeight = FontWeight.Bold),
            )
        }
        if (row.comment.isNotEmpty()) {
            TextLine(row.comment, commentType, Ink, FontWeight.Normal)
        }
    }
}

@Composable
private fun ReviewComposer(
    title: String,
    busy: Boolean,
    error: String?,
    onDismiss: () -> Unit,
    onSubmit: (Int, String) -> Unit,
) {
    var rating by remember { mutableStateOf(0) }
    var comment by remember { mutableStateOf("") }
    val view = LocalView.current
    Dialog(onDismissRequest = { if (!busy) onDismiss() }) {
        Column(
            Modifier
                .widthIn(max = 420.dp)
                .clip(RoundedCornerShape(20.dp))
                .background(PageCanvas)
                .verticalScroll(rememberScrollState())
                .padding(20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            TextLine(title, 18, Ink, FontWeight.ExtraBold, Modifier.fillMaxWidth(), TextAlign.Start)
            TextLine(ReviewCopy.line("review_rate_hint"), 13, Muted, FontWeight.Normal, Modifier.fillMaxWidth(), TextAlign.Center)
            StarRow(rating = rating, size = 36.dp) { next ->
                rating = next
                view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
            }
            val mark = if (rating > 0) "$rating / 5" else " "
            TextLine(mark, 13, Muted, FontWeight.ExtraBold, Modifier.fillMaxWidth(), TextAlign.Center, tabular = true)
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                TextLine(ReviewCopy.line("review_comment"), 13, Muted, FontWeight.SemiBold)
                BasicTextField(
                    value = comment,
                    onValueChange = { next -> if (next.length <= CommentLimit) comment = next },
                    textStyle = TextStyle(color = Ink, fontSize = 16.sp, lineHeight = 22.sp),
                    cursorBrush = SolidColor(Ocean),
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 96.dp)
                        .background(Color.White, RoundedCornerShape(16.dp))
                        .padding(12.dp),
                    decorationBox = { inner ->
                        Box {
                            if (comment.isEmpty()) {
                                TextLine(
                                    ReviewCopy.line("review_comment_hint"),
                                    16,
                                    Muted.copy(alpha = 0.7f),
                                    FontWeight.Normal,
                                )
                            }
                            inner()
                        }
                    },
                )
            }
            if (!error.isNullOrBlank()) {
                TextLine(error, 13, Danger, FontWeight.Medium, Modifier.fillMaxWidth())
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                TextLine(
                    ReviewCopy.line("profile_cancel"),
                    16,
                    Muted,
                    FontWeight.SemiBold,
                    Modifier.clickable(enabled = !busy, onClick = onDismiss).padding(vertical = 8.dp),
                )
                val ready = rating in 1..5 && !busy
                TextLine(
                    if (busy) "…" else ReviewCopy.line("submit_review"),
                    16,
                    Color.White,
                    FontWeight.SemiBold,
                    Modifier
                        .background(Ocean.copy(alpha = if (ready) 1f else 0.4f), RoundedCornerShape(24.dp))
                        .clickable(enabled = ready) { onSubmit(rating, comment) }
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                )
            }
        }
    }
}

@Composable
private fun StarRow(rating: Int, size: Dp, onPick: ((Int) -> Unit)?) {
    val clamped = rating.coerceIn(0, 5)
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        for (n in 1..5) {
            val filled = n <= clamped
            val scale by animateFloatAsState(
                targetValue = if (filled) 1f else 0.92f,
                animationSpec = tween(durationMillis = 180),
                label = "star-$n",
            )
            StarIcon(
                filled = filled,
                size = size,
                modifier = Modifier
                    .scale(scale)
                    .semantics { contentDescription = "$n / 5" }
                    .clickable(enabled = onPick != null, onClick = { onPick?.invoke(n) }),
            )
        }
    }
}

@Composable
private fun StarIcon(filled: Boolean, size: Dp, modifier: Modifier = Modifier) {
    Canvas(modifier.size(size)) {
        val path = Path()
        val outer = this.size.minDimension / 2f * 0.92f
        val inner = outer * 0.46f
        val cx = this.size.width / 2f
        val cy = this.size.height / 2f
        for (i in 0 until 10) {
            val radius = if (i % 2 == 0) outer else inner
            val angle = (i * 36.0 - 90.0) * PI / 180.0
            val x = cx + (radius * cos(angle)).toFloat()
            val y = cy + (radius * sin(angle)).toFloat()
            if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
        }
        path.close()
        drawPath(path, color = if (filled) StarGold else StarEmpty)
    }
}

private object ReviewApi {
    fun product(productId: String): ReviewFetch {
        val id = productId.trim()
        if (id.isEmpty()) return ReviewFetch.Failed(ReviewCopy.line("err_product_not_found"))
        return when (val net = call { getResult(productUrl(id)) }) {
            Net.Timeout -> ReviewFetch.Failed(ReviewCopy.line("err_timeout"))
            Net.Offline -> ReviewFetch.Failed(ReviewCopy.line("err_network"))
            is Net.Ok -> readPage(net.body, fallbackCountToItems = true, keepSeller = false)
        }
    }

    fun seller(sellerId: String): ReviewFetch {
        val id = sellerId.trim()
        if (id.isEmpty()) {
            return ReviewFetch.Ready(
                ReviewPage(
                    sellerName = "",
                    ratingAvg = null,
                    reviewCount = 0,
                    canReview = false,
                    myReviewId = null,
                    items = emptyList(),
                ),
            )
        }
        return when (val net = call { getResult(sellerUrl(id)) }) {
            Net.Timeout -> ReviewFetch.Failed(ReviewCopy.line("err_timeout"))
            Net.Offline -> ReviewFetch.Failed(ReviewCopy.line("err_network"))
            is Net.Ok -> readPage(net.body, fallbackCountToItems = false, keepSeller = true)
        }
    }

    fun submitProduct(productId: String, rating: Int, comment: String): ReviewPost {
        val id = productId.trim()
        if (id.isEmpty()) return ReviewPost.Failed(ReviewCopy.line("err_product_not_found"))
        val text = comment.trim().take(CommentLimit)
        validate(rating, text)?.let { return ReviewPost.Failed(it) }
        if (BuyerSession.token.isNullOrBlank()) return ReviewPost.Failed(ReviewCopy.line("err_unauthorized"))
        val body = JSONObject().put("rating", rating).put("comment", text)
        return post(productUrl(id), body)
    }

    fun submitSeller(sellerId: String, rating: Int, comment: String): ReviewPost {
        val id = sellerId.trim()
        if (id.isEmpty()) return ReviewPost.Failed(ReviewCopy.line("err_generic"))
        val text = comment.trim().take(CommentLimit)
        validate(rating, text)?.let { return ReviewPost.Failed(it) }
        if (BuyerSession.token.isNullOrBlank()) return ReviewPost.Failed(ReviewCopy.line("err_unauthorized"))
        val body = JSONObject().put("sellerId", id).put("rating", rating).put("comment", text)
        return post(sellerPostUrl(), body)
    }

    fun validate(rating: Int, comment: String): String? {
        if (rating !in 1..5) return ReviewCopy.line("err_review_rating")
        val text = comment.trim().take(CommentLimit)
        if (text.length == 1) return ReviewCopy.line("err_review_comment")
        return null
    }

    private fun productUrl(id: String): String =
        "$ApiBase/api/storefront/products/${android.net.Uri.encode(id)}/reviews"

    private fun sellerUrl(id: String): String =
        "$ApiBase/api/storefront/seller-reviews?sellerId=${android.net.Uri.encode(id)}"

    private fun sellerPostUrl(): String = "$ApiBase/api/storefront/seller-reviews"

    private fun post(url: String, body: JSONObject): ReviewPost {
        return when (val net = call { postResult(url, body) }) {
            Net.Timeout -> ReviewPost.Failed(ReviewCopy.line("err_timeout"))
            Net.Offline -> ReviewPost.Failed(ReviewCopy.line("err_network"))
            is Net.Ok -> {
                val code = net.body.code
                val json = net.body.body as? JSONObject
                if (code in 200..299) ReviewPost.Saved else ReviewPost.Failed(ReviewCopy.explain(code, json))
            }
        }
    }

    private fun readPage(body: HttpBody, fallbackCountToItems: Boolean, keepSeller: Boolean): ReviewFetch {
        val json = body.body as? JSONObject
        if (body.code !in 200..299) return ReviewFetch.Failed(ReviewCopy.explain(body.code, json))
        val objectJson = json ?: JSONObject()
        val items = parseItems(objectJson.optJSONArray("items"))
        return ReviewFetch.Ready(
            ReviewPage(
                sellerName = if (keepSeller) clean(objectJson.optString("sellerName")) else "",
                ratingAvg = objectJson.optionalDouble("ratingAvg"),
                reviewCount = objectJson.reviewCount(items, fallbackCountToItems),
                canReview = objectJson.optBoolean("canReview", false),
                myReviewId = clean(objectJson.optString("myReviewId")).ifBlank { null },
                items = items,
            ),
        )
    }

    private fun parseItems(array: JSONArray?): List<BuyerReview> {
        if (array == null) return emptyList()
        val out = ArrayList<BuyerReview>(array.length())
        for (index in 0 until array.length()) {
            val row = array.optJSONObject(index) ?: continue
            val id = clean(row.optString("id"))
            if (id.isEmpty()) continue
            out += BuyerReview(
                id = id,
                rating = row.intValue("rating"),
                comment = clean(row.optString("comment")),
                buyerName = clean(row.optString("buyerName")),
                createdAt = clean(row.optString("createdAt")),
                mine = row.optBoolean("mine", false),
            )
        }
        return out
    }

    private fun call(block: () -> HttpBody): Net =
        try {
            Net.Ok(block())
        } catch (_: InterruptedIOException) {
            Net.Timeout
        } catch (_: IOException) {
            Net.Offline
        }

    private fun JSONObject.optionalDouble(key: String): Double? {
        if (!has(key) || isNull(key)) return null
        return when (val raw = opt(key)) {
            is Number -> raw.toDouble()
            is String -> raw.toDoubleOrNull()
            else -> null
        }
    }

    private fun JSONObject.reviewCount(items: List<BuyerReview>, fallbackToItems: Boolean): Int {
        if (!has("reviewCount") || isNull("reviewCount")) {
            return if (fallbackToItems) items.size else 0
        }
        return when (val raw = opt("reviewCount")) {
            is Number -> raw.toInt()
            is String -> raw.toIntOrNull() ?: if (fallbackToItems) items.size else 0
            else -> if (fallbackToItems) items.size else 0
        }
    }

    private fun JSONObject.intValue(key: String): Int {
        if (!has(key) || isNull(key)) return 0
        return when (val raw = opt(key)) {
            is Number -> raw.toInt()
            is String -> raw.toIntOrNull() ?: 0
            else -> 0
        }
    }

    private fun clean(value: String): String {
        val trimmed = value.trim()
        return if (trimmed == "null") "" else trimmed
    }
}

private val reviewTables: Map<String, Map<String, String>> = mapOf(
    "ckb" to mapOf(
        "auth_review" to "بچۆ ژوورەوە بۆ نووسینی ھەڵسەنگاندن",
        "err_review_comment" to "تکایە ھەڵسەنگاندنێکی کورت بنووسە",
        "err_review_not_purchased" to "تەنھا ئەو کڕیارانەی ئەم بەرھەمەیان کڕیوە دەتوانن ھەڵسەنگاندن بنووسن",
        "err_review_rating" to "ئاستی ھەڵسەنگاندن دەبێت لە 1 بۆ 5 بێت",
        "err_generic" to "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
        "err_product_not_found" to "بەرھەم نەدۆزرایەوە.",
        "err_unauthorized" to "تکایە دووبارە بچۆ ژوورەوە.",
        "err_network" to "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە.",
        "err_timeout" to "وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە.",
        "rate_seller" to "ھەڵسەنگاندنی فرۆشیار",
        "review_comment" to "ھەڵسەنگاندنەکەت",
        "review_comment_hint" to "بۆچوونەکەت بنووسە (ئارەزوومەندانە)",
        "review_need_purchase" to "دوای کڕین و وەرگرتنی بەرھەمەکە دەتوانیت ھەڵسەنگاندن بنووسیت.",
        "review_saved" to "ھەڵسەنگاندن پاشەکەوت کرا",
        "review_rate_hint" to "ئەستێرەیەک لێبدە بۆ ھەڵسەنگاندن",
        "reviews_title" to "ھەڵسەنگاندنەکان",
        "reviews_empty" to "ھێشتا ھیچ ھەڵسەنگاندنێک نییە. دوای وەرگرتنی داواکارییەکەت یەکەم کەس بە ھەڵسەنگاندن بنووسیت.",
        "reviews_count" to "{count} ھەڵسەنگاندن",
        "seller_reviews_empty" to "ھێشتا ھیچ ھەڵسەنگاندنێک بۆ ئەم فرۆشیارە نییە.",
        "seller_reviews_title" to "ھەڵسەنگاندنەکانی فرۆشیار",
        "submit_review" to "ناردن",
        "write_review" to "نووسینی ھەڵسەنگاندن",
        "profile_cancel" to "پاشگەزبوونەوە",
        "retry" to "دووبارە ھەوڵبدەرەوە",
        "sign_in" to "چوونەژوورەوە",
    ),
    "bad" to mapOf(
        "auth_review" to "بچە ژوورێ بو نووسینی ھەڵسەنگاندن",
        "err_review_comment" to "ھیڤی دکەم ھەڵسەنگاندنێکی کورت بنووسە",
        "err_review_not_purchased" to "تەنھا ئەو کڕیارانەی ئەڤ بەرھەمەیان کڕیوە دشێن ھەڵسەنگاندن بنووسن",
        "err_review_rating" to "ئاستی ھەڵسەنگاندن دبێ ژ 1 بو 5 بێت",
        "err_generic" to "ھەڵەیەک ڕوویدا. ژنوو ھەول بدەڤە.",
        "err_product_not_found" to "بەرھەم نەدۆزرایەوە.",
        "err_unauthorized" to "ھیڤی دکەم ژنوو بچە ژوورێ.",
        "err_network" to "کێشەی ھێڵی ئینتەرنێت ھەیە. ھیڤی دکەم ژنوو ھەول بدەڤە.",
        "err_timeout" to "سێرڤەر گەلەک درەنگ کەت. ھیڤی دکەم ژنوو ھەول بدەڤە.",
        "rate_seller" to "ھەڵسەنگاندنی فرۆشیار",
        "review_comment" to "ھەڵسەنگاندنا تە",
        "review_comment_hint" to "ئەزموونا تە بنووسە (ئارەزوومەند)",
        "review_need_purchase" to "دوای کڕین و وەرگرتنی بەرھەمێ دشێی ھەڵسەنگاندن بنووسیت.",
        "review_saved" to "ھەڵسەنگاندن پاشەکەوت کر",
        "review_rate_hint" to "ئەستێرەیەک لێبدە بو ھەڵسەنگاندن",
        "reviews_title" to "ھەڵسەنگاندنێن",
        "reviews_empty" to "ھێشتا ھیچ ھەڵسەنگاندنێک نییە. دوای وەرگرتنی داخوازیا تە یا من کەس بە ھەڵسەنگاندن بنووسیت.",
        "reviews_count" to "{count} ھەڵسەنگاندن",
        "seller_reviews_empty" to "ھێشتا ھیچ ھەڵسەنگاندنێک بو ئەڤ فرۆشیارە نییە.",
        "seller_reviews_title" to "ھەڵسەنگاندنێن فرۆشیار",
        "submit_review" to "ھنارتن",
        "write_review" to "نووسینی ھەڵسەنگاندن",
        "profile_cancel" to "پاشڤەچوون",
        "retry" to "ژنوو ھەول بدەڤە",
        "sign_in" to "چوونە ژوورێ",
    ),
    "ar" to mapOf(
        "auth_review" to "سجل الدخول لكتابة تقييم للمنتج",
        "err_review_comment" to "يرجى كتابة مراجعة قصيرة",
        "err_review_not_purchased" to "يمكن فقط للمشترين الذين استلموا هذا المنتج كتابة تقييم",
        "err_review_rating" to "يجب أن يكون التقييم من 1 إلى 5 نجوم",
        "err_generic" to "حدث خطأ غير متوقع. يرجى المحاولة مجدداً.",
        "err_product_not_found" to "المنتج غير موجود.",
        "err_unauthorized" to "انتهت الجلسة. يرجى تسجيل الدخول مرة أخرى.",
        "err_network" to "مشكلة في الاتصال بالشبكة. يرجى المحاولة مجدداً.",
        "err_timeout" to "استغرق الخادم وقتاً طويلاً. يرجى المحاولة مجدداً.",
        "rate_seller" to "تقييم البائع",
        "review_comment" to "تقييمك",
        "review_comment_hint" to "شارك تجربتك (اختياري)",
        "review_need_purchase" to "يمكنك كتابة تقييم بعد شراء هذا المنتج واستلامه.",
        "review_saved" to "تم حفظ التقييم",
        "review_rate_hint" to "اضغط على نجمة للتقييم",
        "reviews_title" to "التقييمات",
        "reviews_empty" to "لا توجد تقييمات بعد. كن أول من يقيّم بعد استلام طلبك.",
        "reviews_count" to "{count} تقييم",
        "seller_reviews_empty" to "لا توجد تقييمات لهذا البائع بعد.",
        "seller_reviews_title" to "تقييمات البائع",
        "submit_review" to "إرسال",
        "write_review" to "اكتب تقييماً",
        "profile_cancel" to "إلغاء",
        "retry" to "إعادة المحاولة",
        "sign_in" to "تسجيل الدخول",
    ),
    "en" to mapOf(
        "auth_review" to "Sign in to write a product review",
        "err_review_comment" to "Please write a short review",
        "err_review_not_purchased" to "Only customers who ordered this product can review it",
        "err_review_rating" to "Rating must be 1–5",
        "err_generic" to "Something went wrong. Try again.",
        "err_product_not_found" to "Product not found.",
        "err_unauthorized" to "Please sign in again.",
        "err_network" to "Network problem. Please try again.",
        "err_timeout" to "The server took too long. Please try again.",
        "rate_seller" to "Rate seller",
        "review_comment" to "Your review",
        "review_comment_hint" to "Share your experience (optional)",
        "review_need_purchase" to "You can write a review after you buy and receive this product.",
        "review_saved" to "Review saved",
        "review_rate_hint" to "Tap a star to rate",
        "reviews_title" to "Reviews",
        "reviews_empty" to "No reviews yet. Be the first after you receive an order.",
        "reviews_count" to "{count} reviews",
        "seller_reviews_empty" to "No seller reviews yet.",
        "seller_reviews_title" to "Seller reviews",
        "submit_review" to "Submit",
        "write_review" to "Write a review",
        "profile_cancel" to "Cancel",
        "retry" to "Retry",
        "sign_in" to "Sign in",
    ),
    "hac" to mapOf(
        "auth_review" to "بچۆ ژوورەوە بۆ نووسینی ھەڵسەنگاندن",
        "err_review_comment" to "تکایە ھەڵسەنگاندنێکی کورت بنووسە",
        "err_review_not_purchased" to "تەنھا ئەو کڕیارانەی ئەم بەرھەمەیان کڕیوە دەتوانن ھەڵسەنگاندن بنووسن",
        "err_review_rating" to "ئاستی ھەڵسەنگاندن دەبێت لە 1 بۆ 5 بێت",
        "err_generic" to "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.",
        "err_product_not_found" to "بەرھەم نەدۆزرایەوە.",
        "err_unauthorized" to "تکایە دووبارە بچۆ ژوورەوە.",
        "err_network" to "کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە.",
        "err_timeout" to "سێرڤەر زۆر دواکەوت. تکایە دووبارە ھەوڵبدەرەوە.",
        "rate_seller" to "ھەڵسەنگاندنی فرۆشیار",
        "review_comment" to "ھەڵسەنگاندنەکەت",
        "review_comment_hint" to "ئەزموونەکەت بنووسە (ئارەزوومەندانە)",
        "review_need_purchase" to "دوای کڕین و وەرگرتنی بەرھەمەکە دەتوانیت ھەڵسەنگاندن بنووسیت.",
        "review_saved" to "ھەڵسەنگاندن پاشەکەوت کرا",
        "review_rate_hint" to "ئەستێرەیەک لێبدە بۆ ھەڵسەنگاندن",
        "reviews_title" to "ھەڵسەنگاندنەکان",
        "reviews_empty" to "ھێشتا ھیچ ھەڵسەنگاندنێک نییە. دوای وەرگرتنی داواکارییەکەت یەکەم کەس بە ھەڵسەنگاندن بنووسیت.",
        "reviews_count" to "{count} ھەڵسەنگاندن",
        "seller_reviews_empty" to "ھێشتا ھیچ ھەڵسەنگاندنێک بۆ ئەم فرۆشیارە نییە.",
        "seller_reviews_title" to "ھەڵسەنگاندنەکانی فرۆشیار",
        "submit_review" to "ناردن",
        "write_review" to "نووسینی ھەڵسەنگاندن",
        "profile_cancel" to "پاشگەزبوونەوە",
        "retry" to "دووبارە ھەوڵبدەرەوە",
        "sign_in" to "چوونەژوورەوە",
    ),
)


private object ReviewCopy {
    fun line(key: String): String {
        val lang = language()
        return reviewTables[lang]?.get(key)
            ?: reviewTables.getValue("ckb")[key]
            ?: reviewTables.getValue("en")[key]
            ?: key
    }

    fun count(n: Int): String = line("reviews_count").replace("{count}", n.toString())

    fun average(value: Double?): String =
        if (value == null) "—" else String.format(Locale.US, "%.1f", value)

    fun explain(code: Int, json: JSONObject?): String {
        val key = json?.optString("errorKey").orEmpty().ifBlank { json?.optString("error_key").orEmpty() }
        if (key.isNotEmpty()) {
            val known = reviewTables[language()]?.get(key) ?: reviewTables.getValue("ckb")[key]
            if (known != null) return known
        }
        val server = json?.optString("error").orEmpty()
        if (server.any { it.code > 127 }) return server
        if (code == 401 || code == 403) return line("err_unauthorized")
        if (code == 502 || code == 503 || code == 504 || code == 520 || code == 522 || code == 523 || code == 530) {
            return line("err_network")
        }
        return line("err_generic")
    }

    private fun language(): String {
        val code = BuyerSession.language.trim().lowercase(Locale.US)
        return when (code) {
            "en", "kmr" -> "en"
            "ar" -> "ar"
            "bad" -> "bad"
            "hac" -> "hac"
            "ckb", "ku", "" -> "ckb"
            else -> {
                val device = Locale.getDefault().language.lowercase(Locale.US)
                when (device) {
                    "en" -> "en"
                    "ar" -> "ar"
                    else -> "ckb"
                }
            }
        }
    }
}
