import CoreGraphics
import Foundation
import ImageIO

// Seller KYC. Same calls as SellerApi in lanicenter_supplier:
// GET  /api/seller/kyc
// PUT  /api/seller/kyc/profile
// POST /api/seller/kyc/documents
// POST /api/seller/kyc/terms
// POST /api/seller/kyc/submit

enum KycEndpoints {
  static let mine = "/api/seller/kyc"
  static let profile = "/api/seller/kyc/profile"
  static let documents = "/api/seller/kyc/documents"
  static let terms = "/api/seller/kyc/terms"
  static let submit = "/api/seller/kyc/submit"
  static let productionBase = "https://api.lanicenter.com"
  static let termsVersion = "v1.0-2026"
  static let appVersion = "1.0.47+52"
}

enum KycKind {
  static let nationalIdFront = "NATIONAL_ID_FRONT"
  static let nationalIdBack = "NATIONAL_ID_BACK"
  static let residenceFront = "RESIDENCE_CARD_FRONT"
  static let residenceBack = "RESIDENCE_CARD_BACK"
  static let selfie = "SELFIE_WITH_ID"
  static let incorporation = "COMPANY_INCORPORATION"
  static let license = "COMMERCIAL_LICENSE"
  static let required = [
    nationalIdFront, nationalIdBack, residenceFront, residenceBack, selfie,
  ]
  static let companyOneOf = [incorporation, license]
  static let walletRails = ["FIB", "FASTPAY", "ZAINCASH"]
}

struct KycApiError: Error {
  let key: String
  let status: Int
  let message: String
  let missing: [String]

  init(key: String, status: Int = 0, message: String = "", missing: [String] = []) {
    self.key = key
    self.status = status
    self.message = message
    self.missing = missing
  }
}

struct KycFixIssue {
  let code: String
  let scope: String
  let target: String
  let note: String?

  var l10nKey: String { "kyc_issue_\(code)" }

  init(json: [String: Any]) {
    code = kycString(json["code"]) ?? ""
    scope = kycString(json["scope"]) ?? ""
    target = kycString(json["target"]) ?? ""
    note = kycString(json["note"])
  }
}

struct SellerKycDoc {
  let id: String
  let kind: String
  let status: String
  let rejectReason: String?

  init(json: [String: Any]) {
    id = kycString(json["id"]) ?? ""
    kind = kycString(json["kind"]) ?? ""
    status = kycString(json["status"]) ?? ""
    rejectReason = kycString(json["rejectReason"])
  }
}

struct SellerKycProfile {
  let accountType: String
  let onboardingStep: Int
  let legalFullName: String
  let dateOfBirth: String
  let phoneE164: String
  let walletRail: String?
  let walletNumber: String?
  let nationalIdNumber: String?
  let governorate: String?
  let city: String?
  let district: String?
  let addressDetail: String?
  let tradeName: String?
  let storeAddress: String?
  let storeLat: Double?
  let storeLng: Double?
  let fixIssues: [KycFixIssue]

  init(json: [String: Any]) {
    accountType = kycString(json["accountType"]) ?? "INDIVIDUAL"
    onboardingStep = kycInt(json["onboardingStep"], fallback: 1)
    legalFullName = kycString(json["legalFullName"]) ?? ""
    dateOfBirth = kycDate(json["dateOfBirth"])
    phoneE164 = kycString(json["phoneE164"]) ?? ""
    walletRail = kycString(json["walletRail"])
    walletNumber = kycString(json["walletNumber"])
    nationalIdNumber = kycString(json["nationalIdNumber"])
    governorate = kycString(json["governorate"])
    city = kycString(json["city"])
    district = kycString(json["district"])
    addressDetail = kycString(json["addressDetail"])
    tradeName = kycString(json["tradeName"])
    storeAddress = kycString(json["storeAddress"])
    storeLat = kycDouble(json["storeLat"])
    storeLng = kycDouble(json["storeLng"])
    fixIssues = kycObjectList(json["fixIssues"]).map(KycFixIssue.init).filter {
      !$0.code.isEmpty && !$0.target.isEmpty
    }
  }
}

struct SellerKycSnapshot {
  let verificationStatus: String
  let rejectionReason: String?
  let canPublishProducts: Bool
  let profile: SellerKycProfile?
  let documents: [SellerKycDoc]
  let currentTermsVersion: String
  let termsAccepted: Bool

  var fixIssues: [KycFixIssue] { profile?.fixIssues ?? [] }
  var hasFixIssues: Bool { !fixIssues.isEmpty }
  var isApproved: Bool { verificationStatus == "APPROVED" }
  var needsOnboarding: Bool {
    verificationStatus == "DRAFT" || verificationStatus == "REJECTED"
  }
  var isPending: Bool { verificationStatus == "PENDING_REVIEW" }
  var isSuspended: Bool { verificationStatus == "SUSPENDED" }
  var isBlocked: Bool {
    verificationStatus == "SUSPENDED" || verificationStatus == "PENDING_REVIEW"
      || verificationStatus == "REJECTED" || verificationStatus == "DRAFT"
  }
  var rejectedDocs: [SellerKycDoc] {
    documents.filter { $0.status == "REJECTED" }
  }
  var uploadedKinds: Set<String> {
    Set(documents.compactMap { doc in
      if doc.status == "REJECTED" || doc.status == "SUPERSEDED" { return nil }
      return doc.kind
    })
  }

  init(json: [String: Any]) {
    let seller = json["seller"] as? [String: Any] ?? [:]
    verificationStatus = kycString(seller["verificationStatus"]) ?? "DRAFT"
    rejectionReason = kycString(seller["rejectionReason"])
    canPublishProducts = kycStrictTrue(json["canPublishProducts"])
    if let row = json["profile"] as? [String: Any] {
      profile = SellerKycProfile(json: row)
    } else {
      profile = nil
    }
    documents = kycObjectList(json["documents"]).map(SellerKycDoc.init)
    currentTermsVersion = kycString(json["currentTermsVersion"]) ?? KycEndpoints.termsVersion
    if let terms = json["terms"] as? [String: Any] {
      let acceptedAt = terms["acceptedAt"]
      termsAccepted = acceptedAt != nil && !(acceptedAt is NSNull)
    } else {
      termsAccepted = false
    }
  }

  func firstFixStep(localUploaded: Set<String>) -> Int {
    if fixIssues.isEmpty {
      return firstIncompleteStep(localUploaded: localUploaded)
    }
    let company = (profile?.accountType ?? "INDIVIDUAL") == "COMPANY"
    var best = 99
    for issue in fixIssues {
      let step: Int
      if issue.scope == "document" {
        let kind = kycAsciiUpper(issue.target)
        if kind == KycKind.incorporation || kind == KycKind.license {
          step = company ? 2 : 1
        } else {
          step = 1
        }
      } else {
        switch issue.target {
        case "legalFullName", "dateOfBirth", "phoneE164", "walletRail", "walletNumber":
          step = 0
        case "nationalIdNumber", "governorate", "city", "district", "addressDetail":
          step = 1
        case "tradeName", "storeAddress", "storeLocation":
          step = company ? 2 : 1
        default:
          continue
        }
      }
      if step < best { best = step }
    }
    if best == 99 {
      return firstIncompleteStep(localUploaded: localUploaded)
    }
    return best
  }

  func firstIncompleteStep(localUploaded: Set<String>) -> Int {
    let person = profile
    let company = (person?.accountType ?? "INDIVIDUAL") == "COMPANY"
    let kinds = localUploaded.isEmpty ? uploadedKinds : localUploaded
    let identityOk = kycLen(person?.legalFullName ?? "") >= 5
      && !(person?.dateOfBirth ?? "").isEmpty
      && kycLen(person?.phoneE164 ?? "") >= 10
    if !identityOk { return 0 }
    let docsOk = kycNationalIdOk(person?.nationalIdNumber ?? "")
      && kinds.contains(KycKind.nationalIdFront)
      && kinds.contains(KycKind.nationalIdBack)
      && kinds.contains(KycKind.residenceFront)
      && kinds.contains(KycKind.residenceBack)
      && kinds.contains(KycKind.selfie)
      && !(person?.governorate ?? "").isEmpty
      && !(person?.city ?? "").isEmpty
      && !(person?.addressDetail ?? "").isEmpty
    if !docsOk { return 1 }
    if company {
      let companyOk = !(person?.tradeName ?? "").isEmpty
        && !(person?.storeAddress ?? "").isEmpty
        && person?.storeLat != nil
        && person?.storeLng != nil
        && (kinds.contains(KycKind.incorporation) || kinds.contains(KycKind.license))
      if !companyOk { return 2 }
      return 3
    }
    return 2
  }
}

struct KycUploadedDocument {
  let id: String
  let kind: String
  let status: String
  let createdAt: String
  let mimeType: String
  let byteSize: Int
  let captureSource: String
  let clientQuality: String
  let ocrNationalIdHint: String?

  init(json: [String: Any]) {
    id = kycString(json["id"]) ?? ""
    kind = kycString(json["kind"]) ?? ""
    status = kycString(json["status"]) ?? ""
    createdAt = kycString(json["createdAt"]) ?? ""
    mimeType = kycString(json["mimeType"]) ?? ""
    byteSize = kycInt(json["byteSize"], fallback: 0)
    captureSource = kycString(json["captureSource"]) ?? ""
    clientQuality = kycString(json["clientQuality"]) ?? ""
    let hint = kycString(json["ocrNationalIdHint"]) ?? ""
    ocrNationalIdHint = hint.isEmpty ? nil : hint
  }
}

struct KycTermsResult {
  let id: String
  let termsVersion: String
  let locale: String
  let acceptedAt: String
  let docsAuthenticOk: Bool
  let liabilityOk: Bool
  let deviceId: String?
  let deviceModel: String?
  let osVersion: String?
  let currentTermsVersion: String
}

struct KycSubmitResult {
  let sellerId: String
  let verificationStatus: String
  let rejectionReason: String?
}

struct KycProfileBody {
  var accountType: String
  var onboardingStep: Int
  var legalFullName: String
  var dateOfBirth: String
  var phoneE164: String
  var walletRail: String
  var walletNumber: String
  var nationalIdNumber: String
  var governorate: String
  var city: String
  var district: String
  var addressDetail: String
  var tradeName: String
  var storeAddress: String
  var storeLat: Double?
  var storeLng: Double?

  func jsonObject() -> [String: Any] {
    var body: [String: Any] = [
      "accountType": accountType,
      "onboardingStep": onboardingStep,
      "legalFullName": legalFullName,
      "dateOfBirth": dateOfBirth,
      "phoneE164": phoneE164,
      "walletRail": walletRail,
      "walletNumber": walletNumber,
      "nationalIdNumber": nationalIdNumber,
      "governorate": governorate,
      "city": city,
      "district": district,
      "addressDetail": addressDetail,
    ]
    if accountType == "COMPANY" {
      body["tradeName"] = tradeName
      body["storeAddress"] = storeAddress
      if let storeLat {
        body["storeLat"] = storeLat
      } else {
        body["storeLat"] = NSNull()
      }
      if let storeLng {
        body["storeLng"] = storeLng
      } else {
        body["storeLng"] = NSNull()
      }
    }
    return body
  }
}

enum KycCaptureKind {
  case idCard
  case selfie
  case companyDoc
}

enum KycQualityFail {
  case blur
  case dark
  case glare
  case small
}

struct KycQualityResult {
  let fail: KycQualityFail?
  var passed: Bool { fail == nil }
  var messageKey: String {
    switch fail {
    case .blur: return "kyc_quality_blur"
    case .dark: return "kyc_quality_dark"
    case .glare: return "kyc_quality_glare"
    case .small: return "kyc_quality_small"
    case nil: return ""
    }
  }

  static let ok = KycQualityResult(fail: nil)
  static func fail(_ fail: KycQualityFail) -> KycQualityResult {
    KycQualityResult(fail: fail)
  }
}

func kycQualityKind(for docKind: String) -> KycCaptureKind {
  switch docKind {
  case KycKind.selfie:
    return .selfie
  case KycKind.incorporation, KycKind.license:
    return .companyDoc
  default:
    return .idCard
  }
}

func kycMissingKeys(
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
  docsOk: Bool,
  liabilityOk: Bool,
  step: Int,
  isLastStep: Bool,
  phoneFixPending: Bool = false
) -> [String] {
  var missing: [String] = []
  if kycLen(legalName.trimmingCharacters(in: .whitespacesAndNewlines)) < 5 {
    missing.append("kyc_missing_legal_name")
  }
  if dob.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
    missing.append("kyc_missing_dob")
  }
  if kycLen(phone.trimmingCharacters(in: .whitespacesAndNewlines)) < 10 {
    missing.append("kyc_missing_phone")
  }
  if phoneFixPending {
    missing.append("kyc_missing_phone_update")
  }
  if step >= 1 {
    if !kycNationalIdOk(nationalId.trimmingCharacters(in: .whitespacesAndNewlines)) {
      missing.append("kyc_missing_national_id")
    }
    if !uploadedKinds.contains(KycKind.nationalIdFront) {
      missing.append("kyc_missing_id_front")
    }
    if !uploadedKinds.contains(KycKind.nationalIdBack) {
      missing.append("kyc_missing_id_back")
    }
    if !uploadedKinds.contains(KycKind.residenceFront) {
      missing.append("kyc_missing_res_front")
    }
    if !uploadedKinds.contains(KycKind.residenceBack) {
      missing.append("kyc_missing_res_back")
    }
    if !uploadedKinds.contains(KycKind.selfie) {
      missing.append("kyc_missing_selfie")
    }
    if governorate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      || city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      || address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      missing.append("kyc_missing_address")
    }
  }
  if accountType == "COMPANY" && step >= 2 {
    if tradeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      missing.append("kyc_missing_trade")
    }
    if storeAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      missing.append("kyc_missing_store")
    }
    if lat == nil || lng == nil {
      missing.append("kyc_missing_pin")
    }
    if !uploadedKinds.contains(KycKind.incorporation)
      && !uploadedKinds.contains(KycKind.license) {
      missing.append("kyc_missing_company_doc")
    }
  }
  if isLastStep && (!docsOk || !liabilityOk) {
    missing.append("kyc_missing_terms")
  }
  return missing
}

func kycPhoneFixPending(phone: String, rejectedPhoneDigits: String?) -> Bool {
  guard let rejected = rejectedPhoneDigits, !rejected.isEmpty else { return false }
  return kycDigits(phone) == rejected
}

func kycJpegDataUrl(_ bytes: Data) -> String {
  "data:image/jpeg;base64,\(bytes.base64EncodedString())"
}

func assessKycImage(_ data: Data, kind: KycCaptureKind) -> KycQualityResult {
  if data.count > 5 * 1024 * 1024 {
    return .fail(.small)
  }
  guard let image = kycDecodeImage(data) else { return .fail(.small) }
  let width = image.width
  let height = image.height
  let minEdge = kind == .companyDoc ? 1200 : 900
  if min(width, height) < minEdge { return .fail(.small) }
  if width <= 0 || height <= 0 || width > Int.max / 4 { return .fail(.small) }
  let bytesPerRow = width * 4
  if height > Int.max / bytesPerRow { return .fail(.small) }
  var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
  var stats = KycLumStats()
  let drew = pixels.withUnsafeMutableBytes { raw -> Bool in
    guard let base = raw.baseAddress,
      let ctx = CGContext(
        data: base,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: bytesPerRow,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      )
    else { return false }
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
    let buffer = raw.bindMemory(to: UInt8.self)
    stats = kycLuminance(buffer, width: width, height: height, bytesPerRow: bytesPerRow)
    return true
  }
  if !drew || stats.n < 50 { return .fail(.small) }
  return kycJudge(stats, kind: kind)
}

struct KycDraft {
  var accountType: String = "INDIVIDUAL"
  var legalFullName: String = ""
  var dateOfBirth: String = ""
  var phoneE164: String = ""
  var walletRail: String = "FIB"
  var walletNumber: String = ""
  var nationalIdNumber: String = ""
  var governorate: String = ""
  var city: String = ""
  var district: String = ""
  var addressDetail: String = ""
  var tradeName: String = ""
  var storeAddress: String = ""
  var storeLat: Double?
  var storeLng: Double?
  var uploadedKinds: Set<String> = []
  var docRejectReasons: [String: String] = [:]
  var docsAuthenticOk = false
  var liabilityOk = false
  var termsVersion: String = KycEndpoints.termsVersion
  var rejectedPhoneDigits: String?
  var step = 0

  var isCompany: Bool { accountType == "COMPANY" }
  var isLastStep: Bool { (isCompany && step == 3) || (!isCompany && step == 2) }
  var phoneFixPending: Bool {
    kycPhoneFixPending(phone: phoneE164, rejectedPhoneDigits: rejectedPhoneDigits)
  }

  static func hydrate(_ snap: SellerKycSnapshot, staffPhone: String) -> KycDraft {
    var draft = KycDraft()
    draft.termsVersion = snap.currentTermsVersion
    if let person = snap.profile {
      draft.accountType = person.accountType
      draft.legalFullName = person.legalFullName
      draft.dateOfBirth = person.dateOfBirth
      draft.phoneE164 = person.phoneE164
      draft.walletRail = person.walletRail ?? "FIB"
      draft.walletNumber = person.walletNumber ?? ""
      draft.nationalIdNumber = person.nationalIdNumber ?? ""
      draft.governorate = person.governorate ?? ""
      draft.city = person.city ?? ""
      draft.district = person.district ?? ""
      draft.addressDetail = person.addressDetail ?? ""
      draft.tradeName = person.tradeName ?? ""
      draft.storeAddress = person.storeAddress ?? ""
      draft.storeLat = person.storeLat
      draft.storeLng = person.storeLng
    }
    for doc in snap.documents {
      if doc.status == "REJECTED" {
        draft.docRejectReasons[doc.kind] = doc.rejectReason ?? snap.rejectionReason ?? ""
        draft.uploadedKinds.remove(doc.kind)
      } else {
        draft.uploadedKinds.insert(doc.kind)
      }
    }
    for issue in snap.fixIssues where issue.scope == "document" {
      let kind = kycAsciiUpper(issue.target)
      let note = issue.note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      draft.docRejectReasons[kind] = note.isEmpty ? issue.l10nKey : "\(issue.l10nKey). \(note)"
      draft.uploadedKinds.remove(kind)
    }
    if snap.fixIssues.contains(where: { $0.target == "phoneE164" }) {
      draft.rejectedPhoneDigits = kycDigits(snap.profile?.phoneE164 ?? draft.phoneE164)
    } else {
      draft.rejectedPhoneDigits = nil
    }
    if !staffPhone.isEmpty {
      draft.phoneE164 = staffPhone
    }
    draft.step = snap.hasFixIssues
      ? snap.firstFixStep(localUploaded: draft.uploadedKinds)
      : snap.firstIncompleteStep(localUploaded: draft.uploadedKinds)
    return draft
  }

  func profileBody(onboardingStep: Int) -> KycProfileBody {
    let trim: (String) -> String = {
      $0.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return KycProfileBody(
      accountType: accountType,
      onboardingStep: onboardingStep,
      legalFullName: trim(legalFullName),
      dateOfBirth: trim(dateOfBirth),
      phoneE164: trim(phoneE164),
      walletRail: walletRail,
      walletNumber: trim(walletNumber),
      nationalIdNumber: trim(nationalIdNumber),
      governorate: trim(governorate),
      city: trim(city),
      district: trim(district),
      addressDetail: trim(addressDetail),
      tradeName: trim(tradeName),
      storeAddress: trim(storeAddress),
      storeLat: isCompany ? storeLat : nil,
      storeLng: isCompany ? storeLng : nil
    )
  }
}

enum KycAdvance {
  case moved(Int)
  case submitted(KycSubmitResult)
}

struct KycClient {
  var baseURL: String
  var token: String
  var lang: String
  var deviceId: String
  var hardwareId: String

  init(
    token: String,
    lang: String = "ckb",
    deviceId: String = "",
    hardwareId: String = "",
    baseURL: String = KycEndpoints.productionBase
  ) {
    self.token = token
    self.lang = lang
    self.deviceId = deviceId
    self.hardwareId = hardwareId
    self.baseURL = baseURL
  }

  func getSellerKyc() async throws -> SellerKycSnapshot {
    let json = try await send(KycEndpoints.mine, method: "GET", body: nil, cameraCapture: false)
    return SellerKycSnapshot(json: json)
  }

  func upsertSellerKycProfile(_ body: KycProfileBody) async throws -> SellerKycProfile {
    let json = try await send(
      KycEndpoints.profile,
      method: "PUT",
      body: try kycJsonData(body.jsonObject()),
      cameraCapture: false
    )
    guard let row = json["profile"] as? [String: Any] else {
      throw KycApiError(key: "err_generic")
    }
    return SellerKycProfile(json: row)
  }

  func uploadSellerKycDocument(
    kind: String,
    dataUrl: String,
    cameraCapture: Bool,
    captureSource: String? = nil,
    clientQuality: String? = nil,
    ocrNationalIdHint: String? = nil
  ) async throws -> KycUploadedDocument {
    var payload: [String: Any] = [
      "kind": kind,
      "image": dataUrl,
      "cameraCapture": cameraCapture,
    ]
    if let captureSource {
      payload["captureSource"] = captureSource
    }
    if let clientQuality {
      payload["clientQuality"] = clientQuality
    }
    if let ocrNationalIdHint, !ocrNationalIdHint.isEmpty {
      payload["ocrNationalIdHint"] = ocrNationalIdHint
    }
    let json = try await send(
      KycEndpoints.documents,
      method: "POST",
      body: try kycJsonData(payload),
      cameraCapture: cameraCapture
    )
    guard let row = json["document"] as? [String: Any] else {
      throw KycApiError(key: "err_generic")
    }
    return KycUploadedDocument(json: row)
  }

  func uploadCaptured(
    kind: String,
    jpeg: Data,
    cameraCapture: Bool,
    qualityKind: KycCaptureKind,
    captureSource: String = "camera",
    clientQuality: String = "ok",
    ocrNationalIdHint: String? = nil
  ) async throws -> KycUploadedDocument {
    let quality = assessKycImage(jpeg, kind: qualityKind)
    if !quality.passed {
      throw KycApiError(key: quality.messageKey)
    }
    return try await uploadSellerKycDocument(
      kind: kind,
      dataUrl: kycJpegDataUrl(jpeg),
      cameraCapture: cameraCapture,
      captureSource: captureSource,
      clientQuality: clientQuality,
      ocrNationalIdHint: ocrNationalIdHint
    )
  }

  func retrySellerKycDocument(kind: String, dataUrl: String, cameraCapture: Bool) async throws -> KycUploadedDocument {
    try await uploadSellerKycDocument(
      kind: kind,
      dataUrl: dataUrl,
      cameraCapture: cameraCapture
    )
  }

  func acceptSellerKycTerms(
    termsVersion: String,
    locale: String,
    docsAuthenticOk: Bool,
    liabilityOk: Bool,
    deviceId: String? = nil,
    deviceModel: String? = nil,
    osVersion: String? = nil
  ) async throws -> KycTermsResult {
    var payload: [String: Any] = [
      "termsVersion": termsVersion,
      "locale": locale,
      "docsAuthenticOk": docsAuthenticOk,
      "liabilityOk": liabilityOk,
    ]
    if let deviceId { payload["deviceId"] = deviceId }
    if let deviceModel { payload["deviceModel"] = deviceModel }
    if let osVersion { payload["osVersion"] = osVersion }
    let json = try await send(
      KycEndpoints.terms,
      method: "POST",
      body: try kycJsonData(payload),
      cameraCapture: false
    )
    let row = json["acceptance"] as? [String: Any] ?? [:]
    return KycTermsResult(
      id: kycString(row["id"]) ?? "",
      termsVersion: kycString(row["termsVersion"]) ?? termsVersion,
      locale: kycString(row["locale"]) ?? locale,
      acceptedAt: kycString(row["acceptedAt"]) ?? "",
      docsAuthenticOk: kycStrictTrue(row["docsAuthenticOk"]),
      liabilityOk: kycStrictTrue(row["liabilityOk"]),
      deviceId: kycString(row["deviceId"]),
      deviceModel: kycString(row["deviceModel"]),
      osVersion: kycString(row["osVersion"]),
      currentTermsVersion: kycString(json["currentTermsVersion"]) ?? KycEndpoints.termsVersion
    )
  }

  func submitSellerKyc() async throws -> KycSubmitResult {
    let json = try await send(
      KycEndpoints.submit,
      method: "POST",
      body: Data(),
      cameraCapture: false
    )
    guard let seller = json["seller"] as? [String: Any] else {
      throw KycApiError(key: "err_generic")
    }
    return KycSubmitResult(
      sellerId: kycString(seller["id"]) ?? "",
      verificationStatus: kycString(seller["verificationStatus"]) ?? "",
      rejectionReason: kycString(seller["rejectionReason"])
    )
  }

  func advance(
    _ draft: KycDraft,
    locale: String,
    deviceModel: String,
    osVersion: String
  ) async throws -> KycAdvance {
    let name = draft.legalFullName.trimmingCharacters(in: .whitespacesAndNewlines)
    let dob = draft.dateOfBirth.trimmingCharacters(in: .whitespacesAndNewlines)
    let phone = draft.phoneE164.trimmingCharacters(in: .whitespacesAndNewlines)
    if draft.step == 0 {
      if kycLen(name) < 5 || dob.isEmpty || kycLen(phone) < 10 {
        throw KycApiError(key: "kyc_fill_step1")
      }
      if draft.phoneFixPending {
        throw KycApiError(key: "kyc_missing_phone_update")
      }
      _ = try await upsertSellerKycProfile(draft.profileBody(onboardingStep: 2))
      return .moved(1)
    }
    if draft.step == 1 {
      let nationalId = draft.nationalIdNumber.trimmingCharacters(in: .whitespacesAndNewlines)
      if !kycNationalIdOk(nationalId)
        || draft.governorate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || draft.city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || draft.addressDetail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        throw KycApiError(key: "kyc_fill_step2")
      }
      for kind in KycKind.required where !draft.uploadedKinds.contains(kind) {
        throw KycApiError(key: "kyc_docs_required")
      }
      let nextServerStep = draft.isCompany ? 3 : 4
      _ = try await upsertSellerKycProfile(draft.profileBody(onboardingStep: nextServerStep))
      return .moved(2)
    }
    if draft.step == 2 && draft.isCompany {
      if draft.tradeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || draft.storeAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || draft.storeLat == nil
        || draft.storeLng == nil {
        throw KycApiError(key: "kyc_fill_step3")
      }
      if !draft.uploadedKinds.contains(KycKind.incorporation)
        && !draft.uploadedKinds.contains(KycKind.license) {
        throw KycApiError(key: "kyc_company_doc_required")
      }
      _ = try await upsertSellerKycProfile(draft.profileBody(onboardingStep: 4))
      return .moved(3)
    }
    if draft.isLastStep {
      if !draft.docsAuthenticOk || !draft.liabilityOk {
        throw KycApiError(key: "kyc_terms_required")
      }
      if draft.phoneFixPending {
        throw KycApiError(key: "kyc_missing_phone_update")
      }
      _ = try await acceptSellerKycTerms(
        termsVersion: draft.termsVersion,
        locale: locale,
        docsAuthenticOk: true,
        liabilityOk: true,
        deviceId: deviceId,
        deviceModel: deviceModel,
        osVersion: osVersion
      )
      let submitted = try await submitSellerKyc()
      return .submitted(submitted)
    }
    return .moved(draft.step)
  }

  private func send(
    _ path: String,
    method: String,
    body: Data?,
    cameraCapture: Bool
  ) async throws -> [String: Any] {
    let url = try kycURL(base: baseURL, path: path)
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(lang.isEmpty ? "ckb" : lang, forHTTPHeaderField: "Accept-Language")
    request.setValue("lanicenter-supplier-flutter", forHTTPHeaderField: "X-Client")
    request.setValue("LaniSupplier/\(KycEndpoints.appVersion) (ios)", forHTTPHeaderField: "User-Agent")
    if !token.isEmpty {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if !deviceId.isEmpty {
      request.setValue(deviceId, forHTTPHeaderField: "X-Device-Id")
    }
    if !hardwareId.isEmpty {
      request.setValue(hardwareId, forHTTPHeaderField: "X-Hardware-Id")
    }
    if cameraCapture {
      request.setValue("camera", forHTTPHeaderField: "X-Kyc-Capture")
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = body
    }
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await KycNet.session.data(for: request)
    } catch let error as URLError {
      if error.code == .timedOut { throw KycApiError(key: "err_timeout") }
      if error.code == .cancelled { throw KycApiError(key: "err_generic") }
      throw KycApiError(key: "err_network")
    } catch let error as KycApiError {
      throw error
    } catch {
      throw KycApiError(key: "err_network")
    }
    return try kycDecode(data, response)
  }
}

private enum KycNet {
  static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 60
    config.timeoutIntervalForResource = 60
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    config.httpCookieStorage = nil
    return URLSession(configuration: config)
  }()
}

private struct KycLumStats {
  var sum = 0.0
  var sumSq = 0.0
  var n = 0
  var bright = 0
  var dark = 0
}

private func kycDecodeImage(_ data: Data) -> CGImage? {
  guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
  let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
  let width = (props?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
  let height = (props?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
  let maxPixel = max(width, height)
  if maxPixel > 0 {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPixel,
    ]
    if let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
      return image
    }
  }
  return CGImageSourceCreateImageAtIndex(source, 0, nil)
}

private func kycLuminance(
  _ buffer: UnsafeMutableBufferPointer<UInt8>,
  width: Int,
  height: Int,
  bytesPerRow: Int
) -> KycLumStats {
  var stats = KycLumStats()
  var y = 0
  while y < height {
    var x = 0
    while x < width {
      let i = y * bytesPerRow + x * 4
      if i + 3 >= buffer.count { return stats }
      let alpha = Int(buffer[i + 3])
      var red = Int(buffer[i])
      var green = Int(buffer[i + 1])
      var blue = Int(buffer[i + 2])
      if alpha > 0 && alpha < 255 {
        red = min(255, red * 255 / alpha)
        green = min(255, green * 255 / alpha)
        blue = min(255, blue * 255 / alpha)
      } else if alpha == 0 {
        red = 0
        green = 0
        blue = 0
      }
      let lum = 0.299 * Double(red) + 0.587 * Double(green) + 0.114 * Double(blue)
      stats.sum += lum
      stats.sumSq += lum * lum
      stats.n += 1
      if lum > 245 { stats.bright += 1 }
      if lum < 25 { stats.dark += 1 }
      x += 8
    }
    y += 8
  }
  return stats
}

private func kycJudge(_ stats: KycLumStats, kind: KycCaptureKind) -> KycQualityResult {
  let mean = stats.sum / Double(stats.n)
  let variance = (stats.sumSq / Double(stats.n)) - (mean * mean)
  let brightRatio = Double(stats.bright) / Double(stats.n)
  let darkRatio = Double(stats.dark) / Double(stats.n)
  if mean < 55 || darkRatio > 0.35 { return .fail(.dark) }
  if mean > 210 || brightRatio > 0.28 { return .fail(.glare) }
  let blurFloor = kind == .selfie ? 180.0 : 220.0
  if variance < blurFloor { return .fail(.blur) }
  return .ok
}

private func kycURL(base: String, path: String) throws -> URL {
  var root = base.trimmingCharacters(in: .whitespacesAndNewlines)
  while root.hasSuffix("/") { root.removeLast() }
  if root.isEmpty { root = KycEndpoints.productionBase }
  guard let url = URL(string: root + path),
    let scheme = url.scheme?.lowercased(),
    scheme == "https" || scheme == "http",
    let host = url.host,
    !host.isEmpty
  else {
    throw KycApiError(key: "err_generic")
  }
  return url
}

private func kycJsonData(_ body: [String: Any]) throws -> Data {
  do {
    return try JSONSerialization.data(withJSONObject: body)
  } catch {
    throw KycApiError(key: "err_generic")
  }
}

private func kycDecode(_ data: Data, _ response: URLResponse) throws -> [String: Any] {
  guard let http = response as? HTTPURLResponse else {
    throw KycApiError(key: "err_network")
  }
  let parsed = try? JSONSerialization.jsonObject(with: data)
  let object = parsed as? [String: Any]
  if !(200..<300).contains(http.statusCode) {
    throw kycHttpError(status: http.statusCode, body: object)
  }
  if data.isEmpty { return [:] }
  guard let object else { throw KycApiError(key: "err_generic", status: http.statusCode) }
  return object
}

private func kycHttpError(status: Int, body: [String: Any]?) -> KycApiError {
  let message = (body?["error"] as? String) ?? (body?["message"] as? String) ?? ""
  let serverKey = (body?["errorKey"] as? String) ?? ""
  var missing: [String] = []
  if let list = body?["missing"] as? [Any] {
    missing = list.compactMap { $0 as? String }
  }
  if status == 413 || message.lowercased().contains("too large") {
    return KycApiError(key: "err_payload_too_large", status: status, message: message, missing: missing)
  }
  if !serverKey.isEmpty {
    return KycApiError(key: serverKey, status: status, message: message, missing: missing)
  }
  if status == 401 {
    return KycApiError(key: "err_unauthorized", status: status, message: message, missing: missing)
  }
  if status == 403 {
    return KycApiError(key: "err_forbidden", status: status, message: message, missing: missing)
  }
  if status == 404 {
    return KycApiError(key: "err_not_found", status: status, message: message, missing: missing)
  }
  if [502, 503, 504, 520, 522, 523, 530].contains(status) {
    return KycApiError(key: "err_network", status: status, message: message, missing: missing)
  }
  return KycApiError(key: "err_generic", status: status, message: message, missing: missing)
}

private func kycString(_ value: Any?) -> String? {
  if value == nil || value is NSNull { return nil }
  if let text = value as? String { return text }
  if let number = value as? NSNumber {
    if CFGetTypeID(number) == CFBooleanGetTypeID() {
      return number.boolValue ? "true" : "false"
    }
    return number.stringValue
  }
  return nil
}

private func kycStrictTrue(_ value: Any?) -> Bool {
  guard let number = value as? NSNumber else { return false }
  if CFGetTypeID(number) != CFBooleanGetTypeID() { return false }
  return number.boolValue
}

private func kycDouble(_ value: Any?) -> Double? {
  if value == nil || value is NSNull { return nil }
  if let number = value as? NSNumber {
    if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
    return number.doubleValue
  }
  if let text = value as? String { return Double(text) }
  return nil
}

private func kycInt(_ value: Any?, fallback: Int) -> Int {
  if value == nil || value is NSNull { return fallback }
  if let number = value as? NSNumber {
    if CFGetTypeID(number) == CFBooleanGetTypeID() { return fallback }
    return number.intValue
  }
  if let text = value as? String, let parsed = Int(text) { return parsed }
  return fallback
}

private func kycDate(_ value: Any?) -> String {
  guard let raw = kycString(value), !raw.isEmpty else { return "" }
  if let split = raw.firstIndex(of: "T") {
    return String(raw[..<split])
  }
  return raw
}

private func kycObjectList(_ value: Any?) -> [[String: Any]] {
  guard let list = value as? [Any] else { return [] }
  return list.compactMap { $0 as? [String: Any] }
}

func kycDigits(_ raw: String) -> String {
  String(raw.filter { $0.isASCII && $0.isNumber })
}

func kycLen(_ raw: String) -> Int { raw.utf16.count }

func kycNationalIdOk(_ raw: String) -> Bool {
  if raw.utf16.count != 12 { return false }
  return raw.allSatisfy { $0.isASCII && $0.isNumber }
}

private func kycAsciiUpper(_ raw: String) -> String {
  raw.uppercased(with: Locale(identifier: "en_US_POSIX"))
}
