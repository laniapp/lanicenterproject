package com.lanicenter.lanicenter_supplier.kyc

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Base64
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.util.Locale

// Seller KYC. Same calls as SellerApi in lanicenter_supplier:
// GET  /api/seller/kyc
// PUT  /api/seller/kyc/profile
// POST /api/seller/kyc/documents
// POST /api/seller/kyc/terms
// POST /api/seller/kyc/submit

object KycEndpoints {
    const val mine = "/api/seller/kyc"
    const val profile = "/api/seller/kyc/profile"
    const val documents = "/api/seller/kyc/documents"
    const val terms = "/api/seller/kyc/terms"
    const val submit = "/api/seller/kyc/submit"
    const val productionBase = "https://api.lanicenter.com"
    const val termsVersion = "v1.0-2026"
    const val appVersion = "1.0.47+52"
}

object KycKind {
    const val nationalIdFront = "NATIONAL_ID_FRONT"
    const val nationalIdBack = "NATIONAL_ID_BACK"
    const val residenceFront = "RESIDENCE_CARD_FRONT"
    const val residenceBack = "RESIDENCE_CARD_BACK"
    const val selfie = "SELFIE_WITH_ID"
    const val incorporation = "COMPANY_INCORPORATION"
    const val license = "COMMERCIAL_LICENSE"
    val required = listOf(
        nationalIdFront,
        nationalIdBack,
        residenceFront,
        residenceBack,
        selfie,
    )
    val companyOneOf = listOf(incorporation, license)
    val walletRails = listOf("FIB", "FASTPAY", "ZAINCASH")
}

class KycApiException(
    val key: String,
    val status: Int = 0,
    val serverMessage: String = "",
    val missing: List<String> = emptyList(),
) : Exception(if (serverMessage.isNotEmpty()) serverMessage else key)

data class KycFixIssue(
    val code: String,
    val scope: String,
    val target: String,
    val note: String?,
) {
    val l10nKey: String get() = "kyc_issue_$code"

    companion object {
        fun fromJson(json: JSONObject): KycFixIssue = KycFixIssue(
            code = json.stringOrNull("code").orEmpty(),
            scope = json.stringOrNull("scope").orEmpty(),
            target = json.stringOrNull("target").orEmpty(),
            note = json.stringOrNull("note"),
        )
    }
}

data class SellerKycDoc(
    val id: String,
    val kind: String,
    val status: String,
    val rejectReason: String?,
) {
    companion object {
        fun fromJson(json: JSONObject): SellerKycDoc = SellerKycDoc(
            id = json.stringOrNull("id").orEmpty(),
            kind = json.stringOrNull("kind").orEmpty(),
            status = json.stringOrNull("status").orEmpty(),
            rejectReason = json.stringOrNull("rejectReason"),
        )
    }
}

data class SellerKycProfile(
    val accountType: String,
    val onboardingStep: Int,
    val legalFullName: String,
    val dateOfBirth: String,
    val phoneE164: String,
    val walletRail: String?,
    val walletNumber: String?,
    val nationalIdNumber: String?,
    val governorate: String?,
    val city: String?,
    val district: String?,
    val addressDetail: String?,
    val tradeName: String?,
    val storeAddress: String?,
    val storeLat: Double?,
    val storeLng: Double?,
    val fixIssues: List<KycFixIssue>,
) {
    companion object {
        fun fromJson(json: JSONObject): SellerKycProfile = SellerKycProfile(
            accountType = json.stringOrNull("accountType") ?: "INDIVIDUAL",
            onboardingStep = json.intLoose("onboardingStep", 1),
            legalFullName = json.stringOrNull("legalFullName").orEmpty(),
            dateOfBirth = json.dateOrEmpty("dateOfBirth"),
            phoneE164 = json.stringOrNull("phoneE164").orEmpty(),
            walletRail = json.stringOrNull("walletRail"),
            walletNumber = json.stringOrNull("walletNumber"),
            nationalIdNumber = json.stringOrNull("nationalIdNumber"),
            governorate = json.stringOrNull("governorate"),
            city = json.stringOrNull("city"),
            district = json.stringOrNull("district"),
            addressDetail = json.stringOrNull("addressDetail"),
            tradeName = json.stringOrNull("tradeName"),
            storeAddress = json.stringOrNull("storeAddress"),
            storeLat = json.doubleOrNull("storeLat"),
            storeLng = json.doubleOrNull("storeLng"),
            fixIssues = json.objectArray("fixIssues").map { KycFixIssue.fromJson(it) }
                .filter { it.code.isNotEmpty() && it.target.isNotEmpty() },
        )
    }
}

data class SellerKycSnapshot(
    val verificationStatus: String,
    val rejectionReason: String?,
    val canPublishProducts: Boolean,
    val profile: SellerKycProfile?,
    val documents: List<SellerKycDoc>,
    val currentTermsVersion: String,
    val termsAccepted: Boolean,
) {
    val fixIssues: List<KycFixIssue> get() = profile?.fixIssues ?: emptyList()
    val hasFixIssues: Boolean get() = fixIssues.isNotEmpty()
    val isApproved: Boolean get() = verificationStatus == "APPROVED"
    val needsOnboarding: Boolean
        get() = verificationStatus == "DRAFT" || verificationStatus == "REJECTED"
    val isPending: Boolean get() = verificationStatus == "PENDING_REVIEW"
    val isSuspended: Boolean get() = verificationStatus == "SUSPENDED"
    val isBlocked: Boolean
        get() = verificationStatus == "SUSPENDED" ||
            verificationStatus == "PENDING_REVIEW" ||
            verificationStatus == "REJECTED" ||
            verificationStatus == "DRAFT"
    val rejectedDocs: List<SellerKycDoc>
        get() = documents.filter { it.status == "REJECTED" }
    val uploadedKinds: Set<String>
        get() = documents.filter { it.status != "REJECTED" && it.status != "SUPERSEDED" }
            .map { it.kind }
            .toSet()

    fun firstFixStep(localUploaded: Set<String>): Int {
        if (fixIssues.isEmpty()) return firstIncompleteStep(localUploaded)
        val company = (profile?.accountType ?: "INDIVIDUAL") == "COMPANY"
        var best = 99
        for (issue in fixIssues) {
            val step: Int
            if (issue.scope == "document") {
                val kind = issue.target.uppercase(Locale.US)
                step = if (kind == KycKind.incorporation || kind == KycKind.license) {
                    if (company) 2 else 1
                } else {
                    1
                }
            } else {
                step = when (issue.target) {
                    "legalFullName", "dateOfBirth", "phoneE164", "walletRail", "walletNumber" -> 0
                    "nationalIdNumber", "governorate", "city", "district", "addressDetail" -> 1
                    "tradeName", "storeAddress", "storeLocation" -> if (company) 2 else 1
                    else -> -1
                }
                if (step < 0) continue
            }
            if (step < best) best = step
        }
        if (best == 99) return firstIncompleteStep(localUploaded)
        return best
    }

    fun firstIncompleteStep(localUploaded: Set<String>): Int {
        val person = profile
        val company = (person?.accountType ?: "INDIVIDUAL") == "COMPANY"
        val kinds = if (localUploaded.isEmpty()) uploadedKinds else localUploaded
        val identityOk = kycLen(person?.legalFullName ?: "") >= 5 &&
            (person?.dateOfBirth ?: "").isNotEmpty() &&
            kycLen(person?.phoneE164 ?: "") >= 10
        if (!identityOk) return 0
        val docsOk = kycNationalIdOk(person?.nationalIdNumber ?: "") &&
            kinds.contains(KycKind.nationalIdFront) &&
            kinds.contains(KycKind.nationalIdBack) &&
            kinds.contains(KycKind.residenceFront) &&
            kinds.contains(KycKind.residenceBack) &&
            kinds.contains(KycKind.selfie) &&
            (person?.governorate ?: "").isNotEmpty() &&
            (person?.city ?: "").isNotEmpty() &&
            (person?.addressDetail ?: "").isNotEmpty()
        if (!docsOk) return 1
        if (company) {
            val row = person
            val companyOk = row != null &&
                !row.tradeName.isNullOrEmpty() &&
                !row.storeAddress.isNullOrEmpty() &&
                row.storeLat != null &&
                row.storeLng != null &&
                (kinds.contains(KycKind.incorporation) || kinds.contains(KycKind.license))
            if (!companyOk) return 2
            return 3
        }
        return 2
    }

    companion object {
        fun fromJson(json: JSONObject): SellerKycSnapshot {
            val seller = json.optJSONObject("seller") ?: JSONObject()
            val terms = json.optJSONObject("terms")
            val acceptedAt = terms?.opt("acceptedAt")
            return SellerKycSnapshot(
                verificationStatus = seller.stringOrNull("verificationStatus") ?: "DRAFT",
                rejectionReason = seller.stringOrNull("rejectionReason"),
                canPublishProducts = json.strictTrue("canPublishProducts"),
                profile = json.optJSONObject("profile")?.let { SellerKycProfile.fromJson(it) },
                documents = json.objectArray("documents").map { SellerKycDoc.fromJson(it) },
                currentTermsVersion = json.stringOrNull("currentTermsVersion")
                    ?: KycEndpoints.termsVersion,
                termsAccepted = terms != null && acceptedAt != null && acceptedAt != JSONObject.NULL,
            )
        }
    }
}

data class KycUploadedDocument(
    val id: String,
    val kind: String,
    val status: String,
    val createdAt: String,
    val mimeType: String,
    val byteSize: Int,
    val captureSource: String,
    val clientQuality: String,
    val ocrNationalIdHint: String?,
) {
    companion object {
        fun fromJson(json: JSONObject): KycUploadedDocument {
            val hint = json.stringOrNull("ocrNationalIdHint").orEmpty()
            return KycUploadedDocument(
                id = json.stringOrNull("id").orEmpty(),
                kind = json.stringOrNull("kind").orEmpty(),
                status = json.stringOrNull("status").orEmpty(),
                createdAt = json.stringOrNull("createdAt").orEmpty(),
                mimeType = json.stringOrNull("mimeType").orEmpty(),
                byteSize = json.intLoose("byteSize", 0),
                captureSource = json.stringOrNull("captureSource").orEmpty(),
                clientQuality = json.stringOrNull("clientQuality").orEmpty(),
                ocrNationalIdHint = hint.ifEmpty { null },
            )
        }
    }
}

data class KycTermsResult(
    val id: String,
    val termsVersion: String,
    val locale: String,
    val acceptedAt: String,
    val docsAuthenticOk: Boolean,
    val liabilityOk: Boolean,
    val deviceId: String?,
    val deviceModel: String?,
    val osVersion: String?,
    val currentTermsVersion: String,
)

data class KycSubmitResult(
    val sellerId: String,
    val verificationStatus: String,
    val rejectionReason: String?,
)

data class KycProfileBody(
    val accountType: String,
    val onboardingStep: Int,
    val legalFullName: String,
    val dateOfBirth: String,
    val phoneE164: String,
    val walletRail: String,
    val walletNumber: String,
    val nationalIdNumber: String,
    val governorate: String,
    val city: String,
    val district: String,
    val addressDetail: String,
    val tradeName: String,
    val storeAddress: String,
    val storeLat: Double?,
    val storeLng: Double?,
) {
    fun jsonObject(): JSONObject {
        val body = JSONObject()
        body.put("accountType", accountType)
        body.put("onboardingStep", onboardingStep)
        body.put("legalFullName", legalFullName)
        body.put("dateOfBirth", dateOfBirth)
        body.put("phoneE164", phoneE164)
        body.put("walletRail", walletRail)
        body.put("walletNumber", walletNumber)
        body.put("nationalIdNumber", nationalIdNumber)
        body.put("governorate", governorate)
        body.put("city", city)
        body.put("district", district)
        body.put("addressDetail", addressDetail)
        if (accountType == "COMPANY") {
            body.put("tradeName", tradeName)
            body.put("storeAddress", storeAddress)
            body.put("storeLat", storeLat ?: JSONObject.NULL)
            body.put("storeLng", storeLng ?: JSONObject.NULL)
        }
        return body
    }
}

enum class KycCaptureKind { idCard, selfie, companyDoc }

enum class KycQualityFail { blur, dark, glare, small }

data class KycQualityResult(val fail: KycQualityFail?) {
    val passed: Boolean get() = fail == null
    val messageKey: String
        get() = when (fail) {
            KycQualityFail.blur -> "kyc_quality_blur"
            KycQualityFail.dark -> "kyc_quality_dark"
            KycQualityFail.glare -> "kyc_quality_glare"
            KycQualityFail.small -> "kyc_quality_small"
            null -> ""
        }

    companion object {
        val ok = KycQualityResult(null)
        fun fail(reason: KycQualityFail) = KycQualityResult(reason)
    }
}

fun kycQualityKind(docKind: String): KycCaptureKind = when (docKind) {
    KycKind.selfie -> KycCaptureKind.selfie
    KycKind.incorporation, KycKind.license -> KycCaptureKind.companyDoc
    else -> KycCaptureKind.idCard
}

fun kycMissingKeys(
    accountType: String,
    legalName: String,
    dob: String,
    phone: String,
    nationalId: String,
    uploadedKinds: Set<String>,
    governorate: String,
    city: String,
    address: String,
    tradeName: String,
    storeAddress: String,
    lat: Double?,
    lng: Double?,
    docsOk: Boolean,
    liabilityOk: Boolean,
    step: Int,
    isLastStep: Boolean,
    phoneFixPending: Boolean = false,
): List<String> {
    val missing = ArrayList<String>()
    if (kycLen(legalName.trim()) < 5) missing.add("kyc_missing_legal_name")
    if (dob.trim().isEmpty()) missing.add("kyc_missing_dob")
    if (kycLen(phone.trim()) < 10) missing.add("kyc_missing_phone")
    if (phoneFixPending) missing.add("kyc_missing_phone_update")
    if (step >= 1) {
        if (!kycNationalIdOk(nationalId.trim())) missing.add("kyc_missing_national_id")
        if (!uploadedKinds.contains(KycKind.nationalIdFront)) missing.add("kyc_missing_id_front")
        if (!uploadedKinds.contains(KycKind.nationalIdBack)) missing.add("kyc_missing_id_back")
        if (!uploadedKinds.contains(KycKind.residenceFront)) missing.add("kyc_missing_res_front")
        if (!uploadedKinds.contains(KycKind.residenceBack)) missing.add("kyc_missing_res_back")
        if (!uploadedKinds.contains(KycKind.selfie)) missing.add("kyc_missing_selfie")
        if (governorate.trim().isEmpty() || city.trim().isEmpty() || address.trim().isEmpty()) {
            missing.add("kyc_missing_address")
        }
    }
    if (accountType == "COMPANY" && step >= 2) {
        if (tradeName.trim().isEmpty()) missing.add("kyc_missing_trade")
        if (storeAddress.trim().isEmpty()) missing.add("kyc_missing_store")
        if (lat == null || lng == null) missing.add("kyc_missing_pin")
        if (!uploadedKinds.contains(KycKind.incorporation) &&
            !uploadedKinds.contains(KycKind.license)
        ) {
            missing.add("kyc_missing_company_doc")
        }
    }
    if (isLastStep && (!docsOk || !liabilityOk)) missing.add("kyc_missing_terms")
    return missing
}

fun kycPhoneFixPending(phone: String, rejectedPhoneDigits: String?): Boolean {
    if (rejectedPhoneDigits.isNullOrEmpty()) return false
    return kycDigits(phone) == rejectedPhoneDigits
}

fun kycJpegDataUrl(bytes: ByteArray): String {
    val encoded = Base64.encodeToString(bytes, Base64.NO_WRAP)
    return "data:image/jpeg;base64,$encoded"
}

fun assessKycImage(bytes: ByteArray, kind: KycCaptureKind): KycQualityResult {
    if (bytes.size > 5 * 1024 * 1024) return KycQualityResult.fail(KycQualityFail.small)
    val bitmap = try {
        val options = BitmapFactory.Options()
        options.inPreferredConfig = Bitmap.Config.ARGB_8888
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
    } catch (_: OutOfMemoryError) {
        null
    } ?: return KycQualityResult.fail(KycQualityFail.small)
    try {
        val width = bitmap.width
        val height = bitmap.height
        val minEdge = if (kind == KycCaptureKind.companyDoc) 1200 else 900
        if (minOf(width, height) < minEdge) return KycQualityResult.fail(KycQualityFail.small)
        val stats = kycLuminance(bitmap)
        if (stats.n < 50) return KycQualityResult.fail(KycQualityFail.small)
        return kycJudge(stats, kind)
    } finally {
        bitmap.recycle()
    }
}

data class KycDraft(
    val accountType: String = "INDIVIDUAL",
    val legalFullName: String = "",
    val dateOfBirth: String = "",
    val phoneE164: String = "",
    val walletRail: String = "FIB",
    val walletNumber: String = "",
    val nationalIdNumber: String = "",
    val governorate: String = "",
    val city: String = "",
    val district: String = "",
    val addressDetail: String = "",
    val tradeName: String = "",
    val storeAddress: String = "",
    val storeLat: Double? = null,
    val storeLng: Double? = null,
    val uploadedKinds: Set<String> = emptySet(),
    val docRejectReasons: Map<String, String> = emptyMap(),
    val docsAuthenticOk: Boolean = false,
    val liabilityOk: Boolean = false,
    val termsVersion: String = KycEndpoints.termsVersion,
    val rejectedPhoneDigits: String? = null,
    val step: Int = 0,
) {
    val isCompany: Boolean get() = accountType == "COMPANY"
    val isLastStep: Boolean get() = (isCompany && step == 3) || (!isCompany && step == 2)
    val phoneFixPending: Boolean
        get() = kycPhoneFixPending(phoneE164, rejectedPhoneDigits)

    fun profileBody(onboardingStep: Int): KycProfileBody = KycProfileBody(
        accountType = accountType,
        onboardingStep = onboardingStep,
        legalFullName = legalFullName.trim(),
        dateOfBirth = dateOfBirth.trim(),
        phoneE164 = phoneE164.trim(),
        walletRail = walletRail,
        walletNumber = walletNumber.trim(),
        nationalIdNumber = nationalIdNumber.trim(),
        governorate = governorate.trim(),
        city = city.trim(),
        district = district.trim(),
        addressDetail = addressDetail.trim(),
        tradeName = tradeName.trim(),
        storeAddress = storeAddress.trim(),
        storeLat = if (isCompany) storeLat else null,
        storeLng = if (isCompany) storeLng else null,
    )

    companion object {
        fun hydrate(snap: SellerKycSnapshot, staffPhone: String): KycDraft {
            val person = snap.profile
            val kinds = LinkedHashSet<String>()
            val reasons = LinkedHashMap<String, String>()
            for (doc in snap.documents) {
                if (doc.status == "REJECTED") {
                    reasons[doc.kind] = doc.rejectReason ?: snap.rejectionReason ?: ""
                    kinds.remove(doc.kind)
                } else {
                    kinds.add(doc.kind)
                }
            }
            for (issue in snap.fixIssues) {
                if (issue.scope != "document") continue
                val kind = issue.target.uppercase(Locale.US)
                val note = issue.note?.trim().orEmpty()
                reasons[kind] = if (note.isEmpty()) issue.l10nKey else "${issue.l10nKey}. $note"
                kinds.remove(kind)
            }
            val rejectedDigits = if (snap.fixIssues.any { it.target == "phoneE164" }) {
                kycDigits(person?.phoneE164 ?: "")
            } else {
                null
            }
            val phone = if (staffPhone.isNotEmpty()) staffPhone else person?.phoneE164.orEmpty()
            val step = if (snap.hasFixIssues) {
                snap.firstFixStep(kinds)
            } else {
                snap.firstIncompleteStep(kinds)
            }
            return KycDraft(
                accountType = person?.accountType ?: "INDIVIDUAL",
                legalFullName = person?.legalFullName.orEmpty(),
                dateOfBirth = person?.dateOfBirth.orEmpty(),
                phoneE164 = phone,
                walletRail = person?.walletRail ?: "FIB",
                walletNumber = person?.walletNumber.orEmpty(),
                nationalIdNumber = person?.nationalIdNumber.orEmpty(),
                governorate = person?.governorate.orEmpty(),
                city = person?.city.orEmpty(),
                district = person?.district.orEmpty(),
                addressDetail = person?.addressDetail.orEmpty(),
                tradeName = person?.tradeName.orEmpty(),
                storeAddress = person?.storeAddress.orEmpty(),
                storeLat = person?.storeLat,
                storeLng = person?.storeLng,
                uploadedKinds = kinds,
                docRejectReasons = reasons,
                termsVersion = snap.currentTermsVersion,
                rejectedPhoneDigits = rejectedDigits,
                step = step,
            )
        }
    }
}

sealed class KycAdvance {
    data class Moved(val step: Int) : KycAdvance()
    data class Submitted(val result: KycSubmitResult) : KycAdvance()
}

class KycClient(
    val token: String,
    val lang: String = "ckb",
    val deviceId: String = "",
    val hardwareId: String = "",
    val baseURL: String = KycEndpoints.productionBase,
) {
    fun getSellerKyc(): SellerKycSnapshot {
        val json = send(KycEndpoints.mine, "GET", null, false)
        return SellerKycSnapshot.fromJson(json)
    }

    fun upsertSellerKycProfile(body: KycProfileBody): SellerKycProfile {
        val json = send(KycEndpoints.profile, "PUT", body.jsonObject(), false)
        val row = json.optJSONObject("profile") ?: throw KycApiException("err_generic")
        return SellerKycProfile.fromJson(row)
    }

    fun uploadSellerKycDocument(
        kind: String,
        dataUrl: String,
        cameraCapture: Boolean,
        captureSource: String? = null,
        clientQuality: String? = null,
        ocrNationalIdHint: String? = null,
    ): KycUploadedDocument {
        val payload = JSONObject()
        payload.put("kind", kind)
        payload.put("image", dataUrl)
        payload.put("cameraCapture", cameraCapture)
        if (captureSource != null) payload.put("captureSource", captureSource)
        if (clientQuality != null) payload.put("clientQuality", clientQuality)
        if (!ocrNationalIdHint.isNullOrEmpty()) payload.put("ocrNationalIdHint", ocrNationalIdHint)
        val json = send(KycEndpoints.documents, "POST", payload, cameraCapture)
        val row = json.optJSONObject("document") ?: throw KycApiException("err_generic")
        return KycUploadedDocument.fromJson(row)
    }

    fun uploadCaptured(
        kind: String,
        jpeg: ByteArray,
        cameraCapture: Boolean,
        qualityKind: KycCaptureKind,
        captureSource: String = "camera",
        clientQuality: String = "ok",
        ocrNationalIdHint: String? = null,
    ): KycUploadedDocument {
        val quality = assessKycImage(jpeg, qualityKind)
        if (!quality.passed) throw KycApiException(quality.messageKey)
        return uploadSellerKycDocument(
            kind = kind,
            dataUrl = kycJpegDataUrl(jpeg),
            cameraCapture = cameraCapture,
            captureSource = captureSource,
            clientQuality = clientQuality,
            ocrNationalIdHint = ocrNationalIdHint,
        )
    }

    fun retrySellerKycDocument(kind: String, dataUrl: String, cameraCapture: Boolean): KycUploadedDocument {
        return uploadSellerKycDocument(kind, dataUrl, cameraCapture)
    }

    fun acceptSellerKycTerms(
        termsVersion: String,
        locale: String,
        docsAuthenticOk: Boolean,
        liabilityOk: Boolean,
        deviceId: String? = null,
        deviceModel: String? = null,
        osVersion: String? = null,
    ): KycTermsResult {
        val payload = JSONObject()
        payload.put("termsVersion", termsVersion)
        payload.put("locale", locale)
        payload.put("docsAuthenticOk", docsAuthenticOk)
        payload.put("liabilityOk", liabilityOk)
        if (deviceId != null) payload.put("deviceId", deviceId)
        if (deviceModel != null) payload.put("deviceModel", deviceModel)
        if (osVersion != null) payload.put("osVersion", osVersion)
        val json = send(KycEndpoints.terms, "POST", payload, false)
        val row = json.optJSONObject("acceptance") ?: JSONObject()
        return KycTermsResult(
            id = row.stringOrNull("id").orEmpty(),
            termsVersion = row.stringOrNull("termsVersion") ?: termsVersion,
            locale = row.stringOrNull("locale") ?: locale,
            acceptedAt = row.stringOrNull("acceptedAt").orEmpty(),
            docsAuthenticOk = row.strictTrue("docsAuthenticOk"),
            liabilityOk = row.strictTrue("liabilityOk"),
            deviceId = row.stringOrNull("deviceId"),
            deviceModel = row.stringOrNull("deviceModel"),
            osVersion = row.stringOrNull("osVersion"),
            currentTermsVersion = json.stringOrNull("currentTermsVersion") ?: KycEndpoints.termsVersion,
        )
    }

    fun submitSellerKyc(): KycSubmitResult {
        val json = send(KycEndpoints.submit, "POST", null, false, writeEmpty = true)
        val seller = json.optJSONObject("seller") ?: throw KycApiException("err_generic")
        return KycSubmitResult(
            sellerId = seller.stringOrNull("id").orEmpty(),
            verificationStatus = seller.stringOrNull("verificationStatus").orEmpty(),
            rejectionReason = seller.stringOrNull("rejectionReason"),
        )
    }

    fun advance(draft: KycDraft, locale: String, deviceModel: String, osVersion: String): KycAdvance {
        val name = draft.legalFullName.trim()
        val dob = draft.dateOfBirth.trim()
        val phone = draft.phoneE164.trim()
        if (draft.step == 0) {
            if (kycLen(name) < 5 || dob.isEmpty() || kycLen(phone) < 10) {
                throw KycApiException("kyc_fill_step1")
            }
            if (draft.phoneFixPending) throw KycApiException("kyc_missing_phone_update")
            upsertSellerKycProfile(draft.profileBody(2))
            return KycAdvance.Moved(1)
        }
        if (draft.step == 1) {
            val nationalId = draft.nationalIdNumber.trim()
            if (!kycNationalIdOk(nationalId) ||
                draft.governorate.trim().isEmpty() ||
                draft.city.trim().isEmpty() ||
                draft.addressDetail.trim().isEmpty()
            ) {
                throw KycApiException("kyc_fill_step2")
            }
            for (kind in KycKind.required) {
                if (!draft.uploadedKinds.contains(kind)) throw KycApiException("kyc_docs_required")
            }
            val nextServerStep = if (draft.isCompany) 3 else 4
            upsertSellerKycProfile(draft.profileBody(nextServerStep))
            return KycAdvance.Moved(2)
        }
        if (draft.step == 2 && draft.isCompany) {
            if (draft.tradeName.trim().isEmpty() ||
                draft.storeAddress.trim().isEmpty() ||
                draft.storeLat == null ||
                draft.storeLng == null
            ) {
                throw KycApiException("kyc_fill_step3")
            }
            if (!draft.uploadedKinds.contains(KycKind.incorporation) &&
                !draft.uploadedKinds.contains(KycKind.license)
            ) {
                throw KycApiException("kyc_company_doc_required")
            }
            upsertSellerKycProfile(draft.profileBody(4))
            return KycAdvance.Moved(3)
        }
        if (draft.isLastStep) {
            if (!draft.docsAuthenticOk || !draft.liabilityOk) {
                throw KycApiException("kyc_terms_required")
            }
            if (draft.phoneFixPending) throw KycApiException("kyc_missing_phone_update")
            acceptSellerKycTerms(
                termsVersion = draft.termsVersion,
                locale = locale,
                docsAuthenticOk = true,
                liabilityOk = true,
                deviceId = deviceId,
                deviceModel = deviceModel,
                osVersion = osVersion,
            )
            return KycAdvance.Submitted(submitSellerKyc())
        }
        return KycAdvance.Moved(draft.step)
    }

    private fun send(
        path: String,
        method: String,
        body: JSONObject?,
        cameraCapture: Boolean,
        writeEmpty: Boolean = false,
    ): JSONObject {
        val url = kycUrl(baseURL, path)
        val connection = (url.openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 45_000
            readTimeout = 60_000
            useCaches = false
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Accept-Language", if (lang.isEmpty()) "ckb" else lang)
            setRequestProperty("X-Client", "lanicenter-supplier-flutter")
            setRequestProperty("User-Agent", "LaniSupplier/${KycEndpoints.appVersion} (android)")
            if (token.isNotEmpty()) setRequestProperty("Authorization", "Bearer $token")
            if (deviceId.isNotEmpty()) setRequestProperty("X-Device-Id", deviceId)
            if (hardwareId.isNotEmpty()) setRequestProperty("X-Hardware-Id", hardwareId)
            if (cameraCapture) setRequestProperty("X-Kyc-Capture", "camera")
            if (body != null || writeEmpty) {
                doOutput = true
                setRequestProperty("Content-Type", "application/json")
            }
        }
        try {
            if (body != null) {
                connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            } else if (writeEmpty) {
                connection.outputStream.use { it.write(ByteArray(0)) }
            }
            val code = try {
                connection.responseCode
            } catch (_: SocketTimeoutException) {
                throw KycApiException("err_timeout")
            } catch (error: KycApiException) {
                throw error
            } catch (_: Exception) {
                throw KycApiException("err_network")
            }
            val text = readBody(connection, code)
            val parsed = parseObject(text)
            if (code !in 200..299) throw kycHttpError(code, parsed, text)
            return parsed ?: JSONObject()
        } finally {
            connection.disconnect()
        }
    }
}

private class KycLumStats {
    var sum = 0.0
    var sumSq = 0.0
    var n = 0
    var bright = 0
    var dark = 0
}

private fun kycLuminance(bitmap: Bitmap): KycLumStats {
    val stats = KycLumStats()
    val row = IntArray(bitmap.width)
    var y = 0
    while (y < bitmap.height) {
        bitmap.getPixels(row, 0, bitmap.width, 0, y, bitmap.width, 1)
        var x = 0
        while (x < bitmap.width) {
            val color = row[x]
            val red = (color shr 16) and 0xff
            val green = (color shr 8) and 0xff
            val blue = color and 0xff
            val lum = 0.299 * red + 0.587 * green + 0.114 * blue
            stats.sum += lum
            stats.sumSq += lum * lum
            stats.n += 1
            if (lum > 245) stats.bright += 1
            if (lum < 25) stats.dark += 1
            x += 8
        }
        y += 8
    }
    return stats
}

private fun kycJudge(stats: KycLumStats, kind: KycCaptureKind): KycQualityResult {
    val mean = stats.sum / stats.n
    val variance = (stats.sumSq / stats.n) - (mean * mean)
    val brightRatio = stats.bright.toDouble() / stats.n
    val darkRatio = stats.dark.toDouble() / stats.n
    if (mean < 55 || darkRatio > 0.35) return KycQualityResult.fail(KycQualityFail.dark)
    if (mean > 210 || brightRatio > 0.28) return KycQualityResult.fail(KycQualityFail.glare)
    val blurFloor = if (kind == KycCaptureKind.selfie) 180.0 else 220.0
    if (variance < blurFloor) return KycQualityResult.fail(KycQualityFail.blur)
    return KycQualityResult.ok
}

private fun kycUrl(base: String, path: String): URL {
    var root = base.trim()
    while (root.endsWith("/")) root = root.dropLast(1)
    if (root.isEmpty()) root = KycEndpoints.productionBase
    val url = URL(root + path)
    val scheme = url.protocol.lowercase(Locale.US)
    if ((scheme != "https" && scheme != "http") || url.host.isNullOrEmpty()) {
        throw KycApiException("err_generic")
    }
    return url
}

private fun readBody(connection: HttpURLConnection, code: Int): String {
    val stream = if (code in 200..299) connection.inputStream else connection.errorStream
    if (stream == null) return ""
    return stream.bufferedReader(Charsets.UTF_8).use { it.readText() }
}

private fun parseObject(text: String): JSONObject? {
    val trimmed = text.trim()
    if (trimmed.isEmpty()) return JSONObject()
    if (!trimmed.startsWith("{")) return null
    return try {
        JSONObject(trimmed)
    } catch (_: Exception) {
        null
    }
}

private fun kycHttpError(status: Int, body: JSONObject?, raw: String): KycApiException {
    val message = when {
        body != null && body.has("error") && !body.isNull("error") -> body.get("error").toString()
        body != null && body.has("message") && !body.isNull("message") -> body.get("message").toString()
        body == null && raw.isNotEmpty() && !raw.trimStart().startsWith("<") -> raw.trim().take(500)
        else -> ""
    }
    val serverKey = body?.stringOrNull("errorKey").orEmpty()
    val missing = ArrayList<String>()
    val list = body?.optJSONArray("missing")
    if (list != null) {
        for (i in 0 until list.length()) {
            val item = list.opt(i)
            if (item is String) missing.add(item)
        }
    }
    if (status == 413 || message.lowercase(Locale.US).contains("too large")) {
        return KycApiException("err_payload_too_large", status, message, missing)
    }
    if (serverKey.isNotEmpty()) return KycApiException(serverKey, status, message, missing)
    if (status == 401) return KycApiException("err_unauthorized", status, message, missing)
    if (status == 403) return KycApiException("err_forbidden", status, message, missing)
    if (status == 404) return KycApiException("err_not_found", status, message, missing)
    if (status == 502 || status == 503 || status == 504 || status == 520 ||
        status == 522 || status == 523 || status == 530
    ) {
        return KycApiException("err_network", status, message, missing)
    }
    return KycApiException("err_generic", status, message, missing)
}

private fun JSONObject.stringOrNull(key: String): String? {
    if (!has(key) || isNull(key)) return null
    return get(key).toString()
}

private fun JSONObject.strictTrue(key: String): Boolean {
    if (!has(key) || isNull(key)) return false
    return get(key) == true
}

private fun JSONObject.doubleOrNull(key: String): Double? {
    if (!has(key) || isNull(key)) return null
    return when (val value = get(key)) {
        is Number -> value.toDouble()
        is String -> value.toDoubleOrNull()
        else -> null
    }
}

private fun JSONObject.intLoose(key: String, fallback: Int): Int {
    if (!has(key) || isNull(key)) return fallback
    return when (val value = get(key)) {
        is Number -> value.toInt()
        is String -> value.toIntOrNull() ?: fallback
        else -> fallback
    }
}

private fun JSONObject.dateOrEmpty(key: String): String {
    val raw = stringOrNull(key) ?: return ""
    val split = raw.indexOf('T')
    return if (split < 0) raw else raw.substring(0, split)
}

private fun JSONObject.objectArray(key: String): List<JSONObject> {
    val raw = optJSONArray(key) ?: return emptyList()
    val out = ArrayList<JSONObject>(raw.length())
    for (i in 0 until raw.length()) {
        val item = raw.optJSONObject(i) ?: continue
        out.add(item)
    }
    return out
}

fun kycDigits(raw: String): String = buildString {
    for (ch in raw) {
        if (ch in '0'..'9') append(ch)
    }
}

fun kycLen(raw: String): Int = raw.length

fun kycNationalIdOk(raw: String): Boolean {
    if (raw.length != 12) return false
    for (ch in raw) {
        if (ch !in '0'..'9') return false
    }
    return true
}
