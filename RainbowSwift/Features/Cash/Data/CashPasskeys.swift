// Port of src/features/cash/services/cashPasskeyService.ts
import AuthenticationServices
import Foundation
import UIKit

// Port of src/features/cash/services/cashPasskeyService.ts:13-54.
@MainActor
final class CashPasskeys: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
  enum PasskeyError: Error { case invalidOptions, missingWindow, invalidCredential, alreadyInProgress }
  private var continuation: CheckedContinuation<String, Error>?
  private var controller: ASAuthorizationController?

  // RN features/cash/services/cashPasskeyService.ts:32,45 substitutes test passkeys.
  func create(optionsJSON: String) async throws -> String {
    if CashTestMode.enabled { try await Task.sleep(for: .seconds(1)); return "{}" }
    let options = try options(optionsJSON)
    guard let rp = options["rp"] as? [String: Any], let rpID = rp["id"] as? String, !rpID.isEmpty,
          let user = options["user"] as? [String: Any], let name = user["name"] as? String,
          let userIDString = user["id"] as? String, let userID = Data(base64URL: userIDString),
          let challengeString = options["challenge"] as? String, let challenge = Data(base64URL: challengeString) else {
      throw PasskeyError.invalidOptions
    }
    let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rpID)
    let request = provider.createCredentialRegistrationRequest(challenge: challenge, name: name, userID: userID)
    if #available(iOS 17.4, *), let credentials = options["excludeCredentials"] as? [[String: Any]] {
      request.excludedCredentials = credentials.compactMap { item in
        guard let id = item["id"] as? String, let data = Data(base64URL: id) else { return nil }
        return ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: data)
      }
    }
    if let selection = options["authenticatorSelection"] as? [String: Any],
       let verification = selection["userVerification"] as? String {
      request.userVerificationPreference = verificationPreference(verification)
    }
    return try await perform(request)
  }

  func assertion(optionsJSON: String) async throws -> String {
    // RN features/cash/services/cashPasskeyService.ts:45-46.
    if CashTestMode.enabled { try await Task.sleep(for: .seconds(1)); return "{}" }
    let options = try options(optionsJSON)
    guard let rpID = options["rpId"] as? String, !rpID.isEmpty,
          let challengeString = options["challenge"] as? String, let challenge = Data(base64URL: challengeString) else {
      throw PasskeyError.invalidOptions
    }
    let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rpID)
    let request = provider.createCredentialAssertionRequest(challenge: challenge)
    if let verification = options["userVerification"] as? String {
      request.userVerificationPreference = verificationPreference(verification)
    }
    if let credentials = options["allowCredentials"] as? [[String: Any]] {
      request.allowedCredentials = credentials.compactMap { item in
        guard let id = item["id"] as? String, let data = Data(base64URL: id) else { return nil }
        return ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: data)
      }
    }
    return try await perform(request)
  }

  private func verificationPreference(_ value: String) -> ASAuthorizationPublicKeyCredentialUserVerificationPreference {
    switch value {
    case "required": return .required
    case "discouraged": return .discouraged
    default: return .preferred
    }
  }

  private func options(_ json: String) throws -> [String: Any] {
    guard let data = json.data(using: .utf8),
          let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let publicKey = envelope["publicKey"] as? [String: Any] else { throw PasskeyError.invalidOptions }
    return publicKey
  }
  private func perform(_ request: ASAuthorizationRequest) async throws -> String {
    guard continuation == nil else { throw PasskeyError.alreadyInProgress }
    guard UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).contains(where: \.isKeyWindow) else {
      throw PasskeyError.missingWindow
    }
    return try await withCheckedThrowingContinuation { continuation in
      self.continuation = continuation
      let controller = ASAuthorizationController(authorizationRequests: [request])
      self.controller = controller
      controller.delegate = self
      controller.presentationContextProvider = self
      controller.performRequests()
    }
  }
  func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
  }
  func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) { finish(.failure(error)) }
  func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
    do {
      let id: Data
      let response: [String: String]
      switch authorization.credential {
      case let credential as ASAuthorizationPlatformPublicKeyCredentialRegistration:
        guard let attestation = credential.rawAttestationObject else { throw PasskeyError.invalidCredential }
        id = credential.credentialID
        response = ["clientDataJSON": credential.rawClientDataJSON.base64URL, "attestationObject": attestation.base64URL]
      case let credential as ASAuthorizationPlatformPublicKeyCredentialAssertion:
        guard let signature = credential.signature, let userID = credential.userID else { throw PasskeyError.invalidCredential }
        id = credential.credentialID
        response = ["clientDataJSON": credential.rawClientDataJSON.base64URL, "authenticatorData": credential.rawAuthenticatorData.base64URL,
                    "signature": signature.base64URL, "userHandle": userID.base64URL]
      default: throw PasskeyError.invalidCredential
      }
      let result: [String: Any] = ["id": id.base64URL, "rawId": id.base64URL, "type": "public-key", "response": response,
                                   "clientExtensionResults": [:]]
      let data = try JSONSerialization.data(withJSONObject: result)
      guard let json = String(data: data, encoding: .utf8) else { throw PasskeyError.invalidCredential }
      finish(.success(json))
    } catch { finish(.failure(error)) }
  }
  private func finish(_ result: Result<String, Error>) {
    let pending = continuation
    continuation = nil
    controller = nil
    pending?.resume(with: result)
  }
}

private extension Data {
  init?(base64URL: String) {
    var value = base64URL.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    value += String(repeating: "=", count: (4 - value.count % 4) % 4)
    self.init(base64Encoded: value)
  }
  var base64URL: String {
    base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
  }
}
