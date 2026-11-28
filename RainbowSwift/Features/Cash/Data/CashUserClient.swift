// Port of src/features/cash/services/userClient.ts
import Foundation

// Port of src/features/cash/services/{cashPlatformClient,userClient,cashAccessRefusal}.ts.
struct CashUserClient {
  var baseURL = Env.platformBaseURL
  var apiKey = Env.platformAPIKey
  var session: URLSession = .shared

  struct Phone: Encodable {
    let countryCode = "1"
    let nationalNumber: String
  }
  struct DateOfBirth: Codable {
    let year: Int
    let month: Int
    let day: Int
  }
  struct LegalName: Encodable {
    let firstName: String
    let lastName: String
  }
  struct GovernmentID: Encodable {
    let countryCode = "US"
    let kind = "GOVERNMENT_ID_KIND_SSN_LAST4"
    let value: String
  }
  struct Identity {
    let name: LegalName
    let dateOfBirth: DateOfBirth
    let governmentID: GovernmentID
  }
  struct Credential {
    let token: String
    let expiresAt: Date
  }
  struct UnsupportedLocation: Decodable {
    let countryCode: String?
    let regionCode: String?
    let regionName: String?
  }
  struct KYC {
    let status: String
    let reason: String?
    let unsupportedLocation: UnsupportedLocation?

    enum Outcome { case reviewing, approved, rejected, unsupportedState }
    var outcome: Outcome? {
      switch status {
      case "KYC_STATUS_PENDING", "KYC_STATUS_REVIEW": return .reviewing
      case "KYC_STATUS_APPROVED": return .approved
      case "KYC_STATUS_REJECTED":
        return reason == "KYC_REJECTION_REASON_STATE_NOT_SUPPORTED" ? .unsupportedState : .rejected
      default: return nil
      }
    }
  }
  enum ServiceError: Error {
    case missingConfiguration
    case invalidResponse
    case invalidCredential
    case noSupportedRecoveryMethod
    case networkPolicy
    case accessBlocked
    case server(status: Int, code: Int?)
  }
  enum Registration {
    case created(userID: String, resendAfter: Date)
    case registeredWithoutPasskey, registeredWithPasskey, alreadyRegistered
  }
  enum ResumeResult { case verified(Credential), signupAlreadyComplete }
  enum RecoveryResult {
    case recovered(Credential), identityMismatch, sessionInvalid, codeInvalid, signupIncomplete, accessBlocked
  }
  struct Challenge: Decodable {
    let sessionId: String
    let sessionToken: String
    let publicKeyOptionsJson: String
  }
  struct FinishedLogin: Decodable {
    let sessionId: String
    let sessionToken: String
    let userId: String
  }
  struct PasskeyOptions: Decodable {
    let passkeyId: String
    let publicKeyOptionsJson: String
    let userId: String
  }

  private struct Empty: Codable {}
  private struct ErrorBody: Decodable { let code: Int? }
  private struct PhoneRequest: Encodable { let phone: Phone }
  private struct UserIDRequest: Encodable { let userId: String }
  private struct VerificationRequest: Encodable { let userId: String; let code: String }
  private struct CreateResponse: Decodable { let userId: String; let resendAfter: String? }
  private struct ResendResponse: Decodable { let resendAfter: String? }
  private struct ResumeResponse: Decodable { let resumeId: String; let resendAfter: String? }
  private struct RecoveryResponse: Decodable { let recoveryId: String; let methods: [String]?; let resendAfter: String? }
  private struct TokenResponse: Decodable { let bootstrapToken: String?; let accessToken: String?; let expiresIn: String? }
  private struct OnboardingRequest: Encodable {
    let countryCode = "US"
    let legalName: LegalName
    let dateOfBirth: DateOfBirth
    let governmentId: GovernmentID
  }
  private struct KYCResponse: Decodable {
    let kycStatus: String
    let kycRejectionReason: String?
    let unsupportedLocation: UnsupportedLocation?
  }
  private struct StatusResponse: Decodable {
    struct Status: Decodable {
      struct Access: Decodable { let status: String }
      struct KYCStatus: Decodable { let status: String; let reason: String?; let unsupportedLocation: UnsupportedLocation? }
      let access: Access?
      let kyc: KYCStatus
    }
    let status: Status
  }
  private struct FinishResumeRequest: Encodable { let resumeId: String; let code: String }
  private struct RecoveryDetails: Encodable {
    let countryCode = "US"
    let legalName: LegalName
    let dateOfBirth: DateOfBirth
    let governmentId: GovernmentID
  }
  private struct FinishRecoveryRequest: Encodable { let recoveryId: String; let code: String; let personalDetails: RecoveryDetails }
  private struct FinishPasskeyRequest: Encodable { let passkeyId: String; let credentialCreationJson: String; let passkeyName: String }
  private struct LoginByUser: Encodable { let userId: String }
  private struct FinishLoginRequest: Encodable { let sessionId: String; let sessionToken: String; let credentialAssertionJson: String }
  private struct FinalizeRequest: Encodable { let sessionId: String; let sessionToken: String }

  private func request<Response: Decodable, Body: Encodable>(
    _ path: String, method: String = "POST", body: Body, token: String? = nil, rawErrors: Bool = false
  ) async throws -> Response {
    guard !baseURL.isEmpty, !apiKey.isEmpty else { throw ServiceError.missingConfiguration }
    guard let url = URL(string: baseURL + "/v1" + path) else { throw ServiceError.invalidResponse }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("Bearer \(token ?? apiKey)", forHTTPHeaderField: "Authorization")
    if method != "GET" {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONEncoder().encode(body)
    }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
    guard (200..<300).contains(http.statusCode) else {
      let code = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.code
      if !rawErrors {
        if http.statusCode == 403, let code, [600, 601, 602].contains(code) { throw ServiceError.networkPolicy }
        if code == 1340 { throw ServiceError.accessBlocked }
      }
      throw ServiceError.server(status: http.statusCode, code: code)
    }
    if Response.self == Empty.self, data.isEmpty { return Empty() as! Response }
    return try JSONDecoder().decode(Response.self, from: data)
  }

  private func duration(_ value: String?) -> TimeInterval? {
    guard let value, value.range(of: #"^(?:0|[1-9]\d*)(?:\.\d{1,9})?s$"#, options: .regularExpression) != nil,
          let seconds = Double(value.dropLast()), seconds.isFinite else { return nil }
    return seconds
  }
  private func credential(_ response: TokenResponse, bootstrap: Bool) throws -> Credential {
    guard let token = bootstrap ? response.bootstrapToken : response.accessToken,
          !token.isEmpty, (!bootstrap || (token.hasPrefix("bst_") && token.count > 4)),
          let seconds = duration(response.expiresIn), seconds > 0,
          seconds <= 9_007_199_254_740 else { throw ServiceError.invalidCredential }
    return Credential(token: token, expiresAt: Date().addingTimeInterval(seconds))
  }
  private func resendDate(_ value: String?) -> Date { Date().addingTimeInterval(duration(value) ?? 0) }

  // RN features/cash/services/userClient.ts:239-392 defines the test signup and authentication fixtures.
  func createUser(nationalNumber: String) async throws -> Registration {
    if CashTestMode.enabled {
      if nationalNumber == "5550001303" { return .registeredWithPasskey }
      if nationalNumber == "5550001304" || nationalNumber == "5550001305" { return .registeredWithoutPasskey }
      return .created(userID: "e2e-user-id", resendAfter: Date().addingTimeInterval(30))
    }
    do {
      let result: CreateResponse = try await request("/signup/CreateUserWithPhone", body: PhoneRequest(phone: Phone(nationalNumber: nationalNumber)))
      return .created(userID: result.userId, resendAfter: resendDate(result.resendAfter))
    } catch ServiceError.server(let status, let code) {
      switch code {
      case 1300: return .alreadyRegistered
      case 1303: return .registeredWithPasskey
      case 1304: return .registeredWithoutPasskey
      default: throw ServiceError.server(status: status, code: code)
      }
    }
  }
  func verifyPhone(userID: String, code: String) async throws -> Credential {
    if CashTestMode.enabled {
      guard code == "000000" else { throw ServiceError.invalidResponse }
      return Credential(token: "bst_e2e", expiresAt: Date().addingTimeInterval(3600))
    }
    let result: TokenResponse = try await request("/signup/VerifyPhone", body: VerificationRequest(userId: userID, code: code))
    return try credential(result, bootstrap: true)
  }
  func resendPhoneCode(userID: String) async throws -> Date {
    if CashTestMode.enabled { return Date().addingTimeInterval(30) }
    let result: ResendResponse = try await request("/signup/ResendPhoneCode", body: UserIDRequest(userId: userID))
    return resendDate(result.resendAfter)
  }
  func submitOnboarding(identity: Identity, bootstrapToken: String) async throws -> KYC {
    if CashTestMode.enabled { return KYC(status: "KYC_STATUS_APPROVED", reason: nil, unsupportedLocation: nil) }
    let body = OnboardingRequest(legalName: identity.name, dateOfBirth: identity.dateOfBirth, governmentId: identity.governmentID)
    let result: KYCResponse = try await request("/onboarding/SubmitOnboarding", body: body, token: bootstrapToken)
    return KYC(status: result.kycStatus, reason: result.kycRejectionReason, unsupportedLocation: result.unsupportedLocation)
  }
  func userStatus(bootstrapToken: String) async throws -> KYC {
    if CashTestMode.enabled {
      return KYC(status: bootstrapToken == "bst_e2e_kyc_pending" ? "KYC_STATUS_PENDING" : "KYC_STATUS_APPROVED", reason: nil, unsupportedLocation: nil)
    }
    let result: StatusResponse = try await request("/status/GetUserStatus", method: "GET", body: Empty(), token: bootstrapToken)
    if result.status.access?.status == "ACCESS_STATUS_BLOCKED" { throw ServiceError.accessBlocked }
    let kyc = result.status.kyc
    return KYC(status: kyc.status, reason: kyc.reason, unsupportedLocation: kyc.unsupportedLocation)
  }
  func startSignupResume(nationalNumber: String) async throws -> (id: String, resendAfter: Date) {
    if CashTestMode.enabled {
      return (nationalNumber == "5550001305" ? "e2e-resume-id-kyc-pending" : "e2e-resume-id", Date().addingTimeInterval(30))
    }
    let result: ResumeResponse = try await request("/signup/resume/StartSignupResume", body: PhoneRequest(phone: Phone(nationalNumber: nationalNumber)))
    return (result.resumeId, resendDate(result.resendAfter))
  }
  func finishSignupResume(id: String, code: String) async throws -> ResumeResult {
    if CashTestMode.enabled {
      if code == "001322" { return .signupAlreadyComplete }
      guard code == "000000" else { throw ServiceError.invalidResponse }
      return .verified(Credential(token: id == "e2e-resume-id-kyc-pending" ? "bst_e2e_kyc_pending" : "bst_e2e", expiresAt: Date().addingTimeInterval(3600)))
    }
    do {
      let result: TokenResponse = try await request("/signup/resume/FinishSignupResume", body: FinishResumeRequest(resumeId: id, code: code))
      return .verified(try credential(result, bootstrap: true))
    } catch ServiceError.server(_, 1322) { return .signupAlreadyComplete }
  }
  func startRecovery(nationalNumber: String) async throws -> (id: String, resendAfter: Date) {
    if CashTestMode.enabled { return ("e2e-recovery-id", Date().addingTimeInterval(30)) }
    let result: RecoveryResponse = try await request("/recovery/StartRecovery", body: PhoneRequest(phone: Phone(nationalNumber: nationalNumber)))
    guard result.methods?.contains("RECOVERY_METHOD_PERSONAL_DETAILS") == true else { throw ServiceError.noSupportedRecoveryMethod }
    return (result.recoveryId, resendDate(result.resendAfter))
  }
  func finishRecovery(id: String, code: String, identity: Identity) async throws -> RecoveryResult {
    if CashTestMode.enabled {
      guard code == "000000" else { return .codeInvalid }
      return .recovered(Credential(token: "bst_e2e", expiresAt: Date().addingTimeInterval(3600)))
    }
    let details = RecoveryDetails(legalName: identity.name, dateOfBirth: identity.dateOfBirth, governmentId: identity.governmentID)
    do {
      let result: TokenResponse = try await request("/recovery/FinishRecovery", body: FinishRecoveryRequest(recoveryId: id, code: code, personalDetails: details), rawErrors: true)
      return .recovered(try credential(result, bootstrap: true))
    } catch ServiceError.server(let status, let code) {
      switch code {
      case 403: return .identityMismatch
      case 1320: return .sessionInvalid
      case 1321: return .codeInvalid
      case 1323: return .signupIncomplete
      case 1340: return .accessBlocked
      case 600, 601, 602:
        if status == 403 { throw ServiceError.networkPolicy }
        throw ServiceError.server(status: status, code: code)
      default: throw ServiceError.server(status: status, code: code)
      }
    }
  }
  func addPasskey(bootstrapToken: String) async throws -> PasskeyOptions {
    if CashTestMode.enabled { return PasskeyOptions(passkeyId: "e2e-passkey-id", publicKeyOptionsJson: "{}", userId: "e2e-user-id") }
    return try await request("/passkeys/AddPasskey", body: Empty(), token: bootstrapToken)
  }
  func finishAddPasskey(bootstrapToken: String, id: String, credentialJSON: String, name: String) async throws {
    if CashTestMode.enabled { return }
    let _: Empty = try await request("/passkeys/FinishAddPasskey", body: FinishPasskeyRequest(passkeyId: id, credentialCreationJson: credentialJSON, passkeyName: name), token: bootstrapToken)
  }
  func startLogin(userID: String) async throws -> Challenge {
    if CashTestMode.enabled { return Challenge(sessionId: "e2e-session-id", sessionToken: "e2e-session-token", publicKeyOptionsJson: "{}") }
    return try await request("/auth/StartLogin", body: LoginByUser(userId: userID))
  }
  func startLogin(nationalNumber: String) async throws -> Challenge {
    if CashTestMode.enabled { return Challenge(sessionId: "e2e-session-id", sessionToken: "e2e-session-token", publicKeyOptionsJson: "{}") }
    return try await request("/auth/StartLogin", body: PhoneRequest(phone: Phone(nationalNumber: nationalNumber)))
  }
  func finishLogin(challenge: Challenge, assertionJSON: String) async throws -> FinishedLogin {
    if CashTestMode.enabled { return FinishedLogin(sessionId: challenge.sessionId, sessionToken: challenge.sessionToken, userId: "e2e-user-id") }
    return try await request("/auth/FinishLogin", body: FinishLoginRequest(sessionId: challenge.sessionId, sessionToken: challenge.sessionToken, credentialAssertionJson: assertionJSON))
  }
  func finalizeAuth(login: FinishedLogin) async throws -> Credential {
    if CashTestMode.enabled { return Credential(token: "e2e-access-token", expiresAt: Date().addingTimeInterval(3600)) }
    let result: TokenResponse = try await request("/auth/FinalizeAuth", body: FinalizeRequest(sessionId: login.sessionId, sessionToken: login.sessionToken))
    return try credential(result, bootstrap: false)
  }
  func logout(token: String) async throws {
    let _: Empty = try await request("/auth/Logout", body: Empty(), token: token)
  }
}
