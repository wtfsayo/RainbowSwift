// Port of src/features/cash/stores/cashSetupSessionStore.ts
import AuthenticationServices
import Foundation
import Observation
import UIKit

// Port of src/features/cash/stores/{cashSetupSessionStore,verifyPhoneFlowStore}.ts and
// src/features/cash/screens/cash-deposit-setup/steps/{useSubmitPhoneFlow,useSubmitReviewFlow,useAddPasskeyFlow}.ts.
@MainActor
@Observable final class CashSetupSession {
  static let shared = CashSetupSession()
  enum Step { case phone, confirmPhone, identity, ssn, review, passkey, allDone, cardDetails, cardAdded }
  enum Challenge { case signup(String), resume(String), recovery(String) }
  enum Notice { case existingAccount, identityMismatch, error, recoveryLocked, reviewing, approved, rejected, unsupportedState, passkeyError, alreadyRegistered }
  var step: Step = .phone
  var notice: Notice?
  var busy = false
  var restoringAccess = false
  var phone = ""
  var code = ""
  var firstName = ""
  var lastName = ""
  var birthDate: Date?
  var ssn = ""
  var resendAfter = Date.distantPast
  private(set) var challenge: Challenge?
  private(set) var bootstrap: CashUserClient.Credential?
  private(set) var kycSubmitted = false
  private(set) var rejection: CashUserClient.UnsupportedLocation?
  private var generation = 0
  private let client = CashUserClient()
  private let passkeys = CashPasskeys()

  var phoneVerified: Bool { bootstrap.map { $0.expiresAt > Date() } ?? false }
  var identity: CashUserClient.Identity? {
    let first = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
    let last = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
    let namePattern = #"^\p{L}+(?:[ '\-]\p{L}+)*$"#
    guard first.utf16.count <= 100, last.utf16.count <= 100,
          first.range(of: namePattern, options: .regularExpression) != nil,
          last.range(of: namePattern, options: .regularExpression) != nil,
          let birthDate, birthDate < Calendar.current.startOfDay(for: Date()),
          ssn.range(of: #"^\d{4}$"#, options: .regularExpression) != nil, ssn != "0000" else { return nil }
    let parts = Calendar.current.dateComponents([.year, .month, .day], from: birthDate)
    guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
    return CashUserClient.Identity(name: .init(firstName: first, lastName: last), dateOfBirth: .init(year: year, month: month, day: day), governmentID: .init(value: ssn))
  }
  func reset() {
    generation += 1
    step = .phone; notice = nil; busy = false; phone = ""; code = ""; firstName = ""; lastName = ""; birthDate = nil; ssn = ""
    challenge = nil; bootstrap = nil; kycSubmitted = false; rejection = nil; restoringAccess = false
  }
  func submitPhone(restoring: Bool = false) async {
    guard !busy, phone.count == 10 else { return }
    busy = true
    let run = generation
    defer { if generation == run { busy = false } }
    do {
      if restoring {
        let result = try await client.startRecovery(nationalNumber: phone)
        guard generation == run else { return }
        challenge = .recovery(result.id); resendAfter = result.resendAfter
      } else {
        let result = try await client.createUser(nationalNumber: phone)
        guard generation == run else { return }
        switch result {
        case .created(let id, let resend): challenge = .signup(id); resendAfter = resend
        case .registeredWithoutPasskey:
          let resume = try await client.startSignupResume(nationalNumber: phone)
          guard generation == run else { return }
          challenge = .resume(resume.id); resendAfter = resume.resendAfter
        case .registeredWithPasskey: notice = .existingAccount; return
        case .alreadyRegistered: notice = .alreadyRegistered; return
        }
      }
      code = ""; notice = nil; step = .confirmPhone
    } catch { if generation == run { notice = .error } }
  }
  func resend() async {
    guard !busy, Date() >= resendAfter, let challenge else { return }
    busy = true
    let run = generation
    defer { if generation == run { busy = false } }
    do {
      switch challenge {
      case .signup(let id): resendAfter = try await client.resendPhoneCode(userID: id)
      case .resume:
        let result = try await client.startSignupResume(nationalNumber: phone)
        guard generation == run else { return }
        self.challenge = .resume(result.id); resendAfter = result.resendAfter
      case .recovery:
        let result = try await client.startRecovery(nationalNumber: phone)
        guard generation == run else { return }
        self.challenge = .recovery(result.id); resendAfter = result.resendAfter
      }
      if generation == run { code = "" }
    } catch { if generation == run { notice = .error } }
  }
  func verifyCode() async {
    guard !busy, code.count == 6, let challenge else { return }
    if case .recovery = challenge { step = .identity; return }
    busy = true
    let run = generation
    defer { if generation == run { busy = false } }
    do {
      let credential: CashUserClient.Credential
      switch challenge {
      case .signup(let id): credential = try await client.verifyPhone(userID: id, code: code)
      case .resume(let id):
        switch try await client.finishSignupResume(id: id, code: code) {
        case .verified(let value): credential = value
        case .signupAlreadyComplete:
          let recovery = try await client.startRecovery(nationalNumber: phone)
          guard generation == run else { return }
          self.challenge = .recovery(recovery.id); resendAfter = recovery.resendAfter; code = ""; return
        }
      case .recovery: return
      }
      guard generation == run else { return }
      bootstrap = credential
      if case .resume = challenge {
        let result = try? await client.userStatus(bootstrapToken: credential.token)
        guard generation == run else { return }
        if let result, let outcome = result.outcome {
          kycSubmitted = true; applyKYC(result, outcome: outcome); return
        }
      }
      step = .identity
    } catch { if generation == run { code = ""; notice = .error } }
  }
  func submitReview(reviewDelay: TimeInterval) async {
    guard !busy, let identity else { return }
    busy = true
    let run = generation
    defer { if generation == run { busy = false } }
    do {
      if case .recovery(let id) = challenge {
        switch try await client.finishRecovery(id: id, code: code, identity: identity) {
        case .recovered(let credential):
          guard generation == run else { return }
          bootstrap = credential; step = .passkey
        case .identityMismatch: notice = .identityMismatch
        case .accessBlocked: notice = .recoveryLocked
        case .codeInvalid: code = ""; step = .confirmPhone; notice = .error
        case .sessionInvalid:
          let next = try await client.startRecovery(nationalNumber: phone)
          guard generation == run else { return }
          challenge = .recovery(next.id); resendAfter = next.resendAfter; code = ""; step = .confirmPhone
        case .signupIncomplete:
          let next = try await client.startSignupResume(nationalNumber: phone)
          guard generation == run else { return }
          challenge = .resume(next.id); resendAfter = next.resendAfter; code = ""; step = .confirmPhone
        }
        return
      }
      guard let bootstrap, bootstrap.expiresAt > Date() else { reset(); return }
      var status: CashUserClient.KYC
      if kycSubmitted { status = try await client.userStatus(bootstrapToken: bootstrap.token) }
      else {
        status = try await client.submitOnboarding(identity: identity, bootstrapToken: bootstrap.token)
        guard generation == run else { return }
        kycSubmitted = true
      }
      let reviewingAt = Date().addingTimeInterval(reviewDelay)
      while status.outcome == nil || status.outcome == .reviewing {
        guard generation == run else { return }
        if Date() >= reviewingAt { notice = .reviewing }
        try await Task.sleep(for: .seconds(3))
        do { status = try await client.userStatus(bootstrapToken: bootstrap.token) }
        catch { if generation == run { notice = .reviewing }; return }
      }
      guard generation == run, let outcome = status.outcome else { return }
      applyKYC(status, outcome: outcome)
    } catch { if generation == run { notice = kycSubmitted ? .reviewing : .error } }
  }
  func checkKYC() async {
    guard let bootstrap, bootstrap.expiresAt > Date() else { reset(); return }
    do {
      let status = try await client.userStatus(bootstrapToken: bootstrap.token)
      if let outcome = status.outcome { applyKYC(status, outcome: outcome) }
      else { notice = .reviewing }
    } catch { notice = .reviewing }
  }
  private func applyKYC(_ status: CashUserClient.KYC, outcome: CashUserClient.KYC.Outcome) {
    rejection = status.unsupportedLocation
    switch outcome {
    case .approved: notice = .approved
    case .reviewing: notice = .reviewing
    case .rejected: notice = .rejected
    case .unsupportedState: notice = .unsupportedState
    }
  }
  func enrollPasskey() async {
    guard !busy, let bootstrap, bootstrap.expiresAt > Date() else { return }
    busy = true
    let run = generation
    defer { if generation == run { busy = false } }
    do {
      let options = try await client.addPasskey(bootstrapToken: bootstrap.token)
      let creation = try await passkeys.create(optionsJSON: options.publicKeyOptionsJson)
      try await client.finishAddPasskey(bootstrapToken: bootstrap.token, id: options.passkeyId, credentialJSON: creation, name: UIDevice.current.model)
      guard generation == run else { return }
      CashAccountStore.shared.setUserID(options.userId)
      self.bootstrap = nil; ssn = ""; firstName = ""; lastName = ""; birthDate = nil
      step = .allDone
    } catch let error as ASAuthorizationError where error.code == .canceled {
      return
    } catch { if generation == run { notice = .passkeyError } }
  }
}
