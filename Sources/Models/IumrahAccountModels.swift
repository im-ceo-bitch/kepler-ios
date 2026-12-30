import Foundation

struct IumrahAccountProfile: Codable, Hashable {
    let iumrahID: String
    let displayName: String
    let firstName: String
    let lastName: String
    let phone: String
    let email: String
    let telegram: String
    let whatsapp: String

    private enum CodingKeys: String, CodingKey {
        case iumrahID, displayName, firstName, lastName, phone, email, telegram, whatsapp
    }

    init(
        iumrahID: String,
        displayName: String,
        firstName: String,
        lastName: String,
        phone: String,
        email: String,
        telegram: String,
        whatsapp: String
    ) {
        self.iumrahID = iumrahID
        self.displayName = displayName
        self.firstName = firstName
        self.lastName = lastName
        self.phone = phone
        self.email = email
        self.telegram = telegram
        self.whatsapp = whatsapp
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        iumrahID = try box.decode(String.self, forKey: .iumrahID)
        displayName = try box.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        firstName = try box.decodeIfPresent(String.self, forKey: .firstName) ?? ""
        lastName = try box.decodeIfPresent(String.self, forKey: .lastName) ?? ""
        phone = try box.decodeIfPresent(String.self, forKey: .phone) ?? ""
        email = try box.decodeIfPresent(String.self, forKey: .email) ?? ""
        telegram = try box.decodeIfPresent(String.self, forKey: .telegram) ?? ""
        whatsapp = try box.decodeIfPresent(String.self, forKey: .whatsapp) ?? ""
    }
}

struct IumrahAccountProfileUpdateRequest: Encodable {
    let firstName: String
    let lastName: String
    let phone: String
    let email: String
    let telegram: String
    let whatsapp: String
}

struct IumrahAccountSession: Codable, Hashable {
    let token: String
    let expiresAt: String
}

struct IumrahAccountAuthResponse: Decodable {
    let ok: Bool
    let account: IumrahAccountProfile
    let session: IumrahAccountSession
}

struct IumrahAccountSessionResponse: Decodable {
    let ok: Bool
    let account: IumrahAccountProfile
}

struct IumrahPublicIdentityLinkResponse: Decodable {
    let ok: Bool
    let iumrahID: String
    let url: String
}

struct IumrahAccountLoginRequest: Encodable {
    let identifier: String
    let password: String
    let device: IumrahClientDevice
}

struct IumrahEmailLoginStartRequest: Encodable {
    let email: String
    let locale: String
}

struct IumrahEmailLoginConfirmRequest: Encodable {
    let challengeID: String
    let code: String
    let device: IumrahClientDevice
}

struct IumrahPhoneLoginStartRequest: Encodable {
    let phone: String
    let locale: String
}

struct IumrahPhoneLoginStartResponse: Decodable {
    let ok: Bool
    let challengeID: String
    let expiresAt: String?
    let phone: String
}

struct IumrahPhoneLoginConfirmRequest: Encodable {
    let challengeID: String
    let code: String
    let device: IumrahClientDevice
}

struct IumrahPhoneRegistrationStartRequest: Encodable {
    let phone: String
    let firstName: String
    let lastName: String
    let locale: String
}

struct IumrahPhoneRegistrationConfirmRequest: Encodable {
    let challengeID: String
    let code: String
    let device: IumrahClientDevice
}

struct IumrahAccountActivateRequest: Encodable {
    let bookingID: String
    let password: String
    let device: IumrahClientDevice
}

struct IumrahAccountActivationEmailStartRequest: Encodable {
    let bookingID: String
    let email: String
    let locale: String
}

struct IumrahAccountActivationEmailConfirmRequest: Encodable {
    let bookingID: String
    let challengeID: String
    let code: String
    let device: IumrahClientDevice
}

struct IumrahAccountActivationSMSStartRequest: Encodable {
    let bookingID: String
    let phone: String
    let locale: String
}

struct IumrahAccountActivationSMSConfirmRequest: Encodable {
    let bookingID: String
    let challengeID: String
    let code: String
    let device: IumrahClientDevice
}

struct IumrahBookingPhoneVerificationStartRequest: Encodable {
    let bookingID: String
    let phone: String
    let locale: String
}

struct IumrahBookingPhoneVerificationConfirmRequest: Encodable {
    let bookingID: String
    let challengeID: String
    let code: String
}

struct IumrahAccountPhoneVerificationStartRequest: Encodable {
    let phone: String
    let locale: String
}

struct IumrahAccountPhoneVerificationConfirmRequest: Encodable {
    let challengeID: String
    let code: String
}

struct IumrahPhoneChallengeStartResponse: Decodable {
    let ok: Bool
    let challengeID: String
    let expiresAt: String?
    let phone: String
}

struct IumrahPhoneVerificationResponse: Decodable {
    let ok: Bool
    let phone: String
    let verifiedAt: String
}

struct IumrahPhoneVerificationStatusResponse: Decodable {
    let ok: Bool
    let verified: Bool
    let phone: String
    let verifiedAt: String
}

struct IumrahAccountTripsResponse: Decodable {
    let ok: Bool
    let trips: [ClientTripSnapshot]
}

struct IumrahTravelerForm: Codable, Identifiable, Hashable {
    var id: Int { position }
    let position: Int
    let travelerType: String
    var relationship: String?
    var firstName: String
    var middleName: String
    var lastName: String
    var gender: String
    var dateOfBirth: String
    var placeOfBirth: String
    var nationality: String
    var residenceCountry: String
    var passportNumber: String
    var passportIssueDate: String
    var passportExpiryDate: String
    var passportIssuingCountry: String
    var phone: String
    var email: String
    var emergencyName: String
    var emergencyPhone: String
    var emergencyRelation: String
    let hasPassport: Bool
    let completed: Bool
}

struct IumrahTravelerSaveRequest: Encodable {
    let relationship: String?
    let firstName: String
    let middleName: String
    let lastName: String
    let gender: String
    let dateOfBirth: String
    let placeOfBirth: String
    let nationality: String
    let residenceCountry: String
    let passportNumber: String
    let passportIssueDate: String
    let passportExpiryDate: String
    let passportIssuingCountry: String
    let phone: String
    let email: String
    let emergencyName: String
    let emergencyPhone: String
    let emergencyRelation: String

    init(_ form: IumrahTravelerForm) {
        relationship = form.relationship
        firstName = form.firstName
        middleName = form.middleName
        lastName = form.lastName
        gender = form.gender
        dateOfBirth = form.dateOfBirth
        placeOfBirth = form.placeOfBirth
        nationality = form.nationality
        residenceCountry = form.residenceCountry
        passportNumber = form.passportNumber
        passportIssueDate = form.passportIssueDate
        passportExpiryDate = form.passportExpiryDate
        passportIssuingCountry = form.passportIssuingCountry
        phone = form.phone
        email = form.email
        emergencyName = form.emergencyName
        emergencyPhone = form.emergencyPhone
        emergencyRelation = form.emergencyRelation
    }
}

struct IumrahTravelerSaveResponse: Decodable {
    let ok: Bool
    let traveler: IumrahTravelerForm
}

struct IumrahCheckoutPayment: Codable, Hashable {
    let visaCardNumber: String
    let visaHolder: String
    let hasPaymeQR: Bool
    let paymeQRURL: String?
    let humoCardNumber: String
    let humoHolder: String
    let instructions: String
}

struct IumrahPaymentReceipt: Codable, Identifiable, Hashable {
    let id: String
    let paymentMethod: String
    let note: String?
    let reviewStatus: String
    let createdAt: String
    let url: String?
    let contentType: String?
    let filename: String?
    var amountUsd: Double? = nil
    var reviewReason: String? = nil
}

struct IumrahTravelDocument: Codable, Identifiable, Hashable {
    let id: String
    let documentKind: String
    let title: String
    let contentType: String
    let createdAt: String
    let url: String
    let bookingReference: String?
    var slots: [String]? = nil
    var publicationStatus: String? = nil
}

struct IumrahCheckoutPricing: Decodable, Hashable {
    let totalUsd: Double?
    let totalDiscountUsd: Double?
    let payableUsd: Double
}

struct IumrahUmrahCertificate: Codable, Hashable, Identifiable { let position: Int; let id: String; let name: String; let issuedAt: String }
struct IumrahTravelFeedback: Codable, Hashable { let rating: Int; let comment: String; let createdAt: String }
struct IumrahTravelFeedbackRequest: Encodable { let rating: Int; let comment: String }
struct IumrahTravelFeedbackResponse: Decodable { let ok: Bool; let feedback: IumrahTravelFeedback }

struct IumrahCheckoutResponse: Decodable {
    // Older checkout responses carry the payable amount inside a legacy envelope.
    private enum CodingKeys: String, CodingKey {
        case certificates, feedback, quotedPricing = "rewards"
        case ok, iumrahID, accountActive, status, travelers, payment, receipts, documents
        case paymentReview, cancellationRequestedAt, documentRequirements
    }

    var certificates: [IumrahUmrahCertificate]? = nil
    var feedback: IumrahTravelFeedback? = nil
    private var quotedPricing: IumrahCheckoutPricing? = nil
    let ok: Bool
    let iumrahID: String
    let accountActive: Bool
    let status: String
    let travelers: [IumrahTravelerForm]
    let payment: IumrahCheckoutPayment
    let receipts: [IumrahPaymentReceipt]
    let documents: [IumrahTravelDocument]
    var paymentReview: IumrahPaymentReview? = nil
    var cancellationRequestedAt: String? = nil
    var documentRequirements: [IumrahDocumentRequirement]? = nil

    // Use the server's agreed total, never the original package estimate.
    // When both representations exist, stop payment on a discrepancy.
    var pricing: IumrahCheckoutPricing? {
        guard ok else { return nil }
        if let quote = quotedPricing {
            guard quote.payableUsd.isFinite, quote.payableUsd >= 0 else { return nil }
            if let cents = paymentReview?.dueCents {
                guard cents >= 0, Int(exactly: (quote.payableUsd * 100).rounded()) == cents else { return nil }
            }
            return quote
        }
        guard let cents = paymentReview?.dueCents, cents >= 0, let value = Double(exactly: cents) else { return nil }
        return IumrahCheckoutPricing(totalUsd: nil, totalDiscountUsd: nil, payableUsd: value / 100)
    }

    var paidAmountUsd: Double? {
        if let cents = paymentReview?.paidCents, cents > 0, let value = Double(exactly: cents) {
            return value / 100
        }
        return pricing?.payableUsd
    }
}

struct IumrahSimpleResponse: Decodable { let ok: Bool }
struct IumrahReceiptResponse: Decodable { let ok: Bool; let id: String }

struct IumrahDeviceRegistrationRequest: Encodable {
    let device: IumrahClientDevice
}

struct IumrahSecuritySession: Decodable, Identifiable, Hashable {
    let id: String
    let deviceName: String
    let model: String
    let platform: String
    let osVersion: String
    let appVersion: String
    let city: String
    let region: String
    let country: String
    let createdAt: String
    let lastActiveAt: String
    let expiresAt: String
    let isCurrent: Bool
    let isPrimary: Bool
    let canTerminate: Bool
}

struct IumrahAppleConnectionStatus: Decodable, Hashable {
    let linked: Bool
    let linkedAt: String?
}

struct IumrahGoogleConnectionStatus: Decodable, Hashable {
    let linked: Bool
    let linkedAt: String?
}

struct IumrahVerifiedLoginPhone: Decodable, Hashable {
    let phone: String
    let verifiedAt: String
}

struct IumrahVerifiedLoginEmail: Decodable, Hashable {
    let email: String
    let verifiedAt: String
}

struct IumrahSecurityOverview: Decodable, Hashable {
    let ok: Bool
    let iumrahID: String
    let currentSessionID: String
    let currentDeviceIsPrimary: Bool
    let primaryDeviceProtected: Bool
    let loginPhone: IumrahVerifiedLoginPhone?
    let loginEmail: IumrahVerifiedLoginEmail?
    let apple: IumrahAppleConnectionStatus
    let google: IumrahGoogleConnectionStatus?
    let sessions: [IumrahSecuritySession]
}

struct IumrahClaimPrimaryRequest: Encodable {
    let password: String
}

struct IumrahPrimaryRecoveryStartRequest: Encodable {
    let method: String
    let locale: String
}

struct IumrahPrimaryRecoveryStartResponse: Decodable {
    let ok: Bool
    let method: String
    let challengeID: String
    let expiresAt: String?
    let maskedDestination: String
}

struct IumrahPrimaryRecoveryConfirmRequest: Encodable {
    let method: String
    let challengeID: String
    let code: String
}


struct IumrahSensitiveAuthorizationResponse: Decodable {
    let ok: Bool
    let securityProof: String
    let proofExpiresAt: String
    let overview: IumrahSecurityOverview
}

struct IumrahAppleRequest: Encodable {
    let identityToken: String
    let nonce: String
}

struct IumrahAppleSignInRequest: Encodable {
    let identityToken: String
    let nonce: String
    let device: IumrahClientDevice
}

struct IumrahAppleLinkResponse: Decodable {
    let ok: Bool
    let appleLinked: Bool
    let iumrahID: String
}

struct IumrahGoogleRequest: Encodable {
    let identityToken: String
    let nonce: String
}

struct IumrahGoogleSignInRequest: Encodable {
    let identityToken: String
    let nonce: String
    let device: IumrahClientDevice
}

struct IumrahGoogleLinkResponse: Decodable {
    let ok: Bool
    let googleLinked: Bool
    let iumrahID: String
}

struct IumrahEmailChallengeStartRequest: Encodable {
    let email: String
    let locale: String
}

struct IumrahEmailChallengeStartResponse: Decodable {
    let ok: Bool
    let challengeID: String
    let expiresAt: String?
}

struct IumrahEmailChallengeConfirmRequest: Encodable {
    let challengeID: String
    let code: String
}

struct IumrahEmailChallengeConfirmResponse: Decodable {
    let ok: Bool
    let email: String
    let verifiedAt: String
}

struct IumrahPasswordChangeRequest: Encodable {
    let currentPassword: String
    let newPassword: String
}

struct IumrahPasswordChangeResponse: Decodable {
    let ok: Bool
    let sessionsRevoked: Bool
}

struct IumrahPasswordRecoveryConfirmRequest: Encodable {
    let challengeID: String
    let code: String
    let newPassword: String
}

struct IumrahPasswordRecoveryResponse: Decodable {
    let ok: Bool
    let iumrahID: String
    let sessionsRevoked: Bool
}

struct IumrahTerminateSessionResponse: Decodable {
    let ok: Bool
    let signedOut: Bool
}

struct IumrahAccountTripDetailResponse: Decodable {
    let ok: Bool
    let trip: ClientTripSnapshot
    let booking: RemoteBooking
    let assignment: ClientBookingAssignment?
    let esims: [ClientESIMProfile]?
    let statusHistory: [BookingStatusHistoryEntry]?
}

struct IumrahAccountLinkBookingRequest: Encodable {
    let bookingID: String
}

struct IumrahAccountLinkBookingResponse: Decodable {
    let ok: Bool
    let pilgrimID: String
    let bookingNumber: Int?
    let bookingDisplayNumber: String?
}


struct IumrahPaymentReview: Codable, Hashable {
    let dueCents: Int?
    let paidCents: Int
    let satisfied: Bool
    var historicalConfirmed: Bool? = nil
}
struct IumrahDocumentRequirement: Codable, Hashable, Identifiable {
    var id: String { key }
    let key: String
    let kind: String
    let label: String
    let travelerPosition: Int?
    let ready: Bool
    var state: String? = nil
}
