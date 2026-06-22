import Foundation

// MARK: - EnableBankingModels
//
// DTO-uri pentru Enable Banking API (Berlin Group NextGenPSD2 wrapped).
// Specificația oficială: https://enablebanking.com/docs/api/reference/
//
// Toate datele financiare rămân pe device — Solomon nu trimite nimic la cloud
// propriu, doar interpretează ce primește de la Enable Banking pentru contul
// utilizatorului autenticat.

enum EnableBankingModels {

    // MARK: - ASPSP (banca)

    struct ASPSP: Codable, Hashable, Sendable {
        let name: String
        let country: String
        let logo: String?
        let psuTypes: [String]?
        let authMethods: [AuthMethod]?
        let maximumConsentValidity: Int?    // în secunde, default 180*86400
        let bic: String?
        let beta: Bool?
        let requiredPsuHeaders: [String]?

        enum CodingKeys: String, CodingKey {
            case name, country, logo, bic, beta
            case psuTypes = "psu_types"
            case authMethods = "auth_methods"
            case maximumConsentValidity = "maximum_consent_validity"
            case requiredPsuHeaders = "required_psu_headers"
        }
    }

    struct AuthMethod: Codable, Hashable, Sendable {
        let name: String
        let title: String?
        let psuType: String?
        let credentials: [Credential]?

        enum CodingKeys: String, CodingKey {
            case name, title, credentials
            case psuType = "psu_type"
        }
    }

    struct Credential: Codable, Hashable, Sendable {
        let name: String
        let title: String?
        let required: Bool?
        let `protected`: Bool?
    }

    struct ASPSPList: Codable, Sendable {
        let aspsps: [ASPSP]
    }

    // MARK: - Auth request/response

    struct AuthRequest: Codable, Sendable {
        let access: AccessScope
        let aspsp: ASPSPRef
        let state: String
        let redirectUrl: String
        let psuType: String              // "personal" sau "business"
        let authMethod: String?
        let credentials: [String: String]?
        let language: String?

        enum CodingKeys: String, CodingKey {
            case access, aspsp, state, language, credentials
            case redirectUrl = "redirect_url"
            case psuType = "psu_type"
            case authMethod = "auth_method"
        }
    }

    struct AccessScope: Codable, Sendable {
        let validUntil: String           // ISO-8601 UTC

        enum CodingKeys: String, CodingKey {
            case validUntil = "valid_until"
        }
    }

    struct ASPSPRef: Codable, Sendable {
        let name: String
        let country: String
    }

    struct AuthResponse: Codable, Sendable {
        let url: String                  // URL la care se redirecționează userul
        let authorizationId: String
        let psuIdHash: String?

        enum CodingKeys: String, CodingKey {
            case url
            case authorizationId = "authorization_id"
            case psuIdHash = "psu_id_hash"
        }
    }

    // MARK: - Session

    struct SessionCreateRequest: Codable, Sendable {
        let code: String
    }

    struct SessionResponse: Codable, Sendable {
        let sessionId: String
        let accounts: [Account]
        let aspsp: ASPSPRef
        let access: AccessScope

        enum CodingKeys: String, CodingKey {
            case accounts, aspsp, access
            case sessionId = "session_id"
        }
    }

    // MARK: - Account

    struct Account: Codable, Hashable, Sendable {
        let uid: String
        let accountId: AccountID?
        let name: String?
        let currency: String?
        let cashAccountType: String?
        let product: String?

        enum CodingKeys: String, CodingKey {
            case uid, name, currency, product
            case accountId = "account_id"
            case cashAccountType = "cash_account_type"
        }
    }

    struct AccountID: Codable, Hashable, Sendable {
        let iban: String?
        let bban: String?
        let other: AccountOther?
    }

    struct AccountOther: Codable, Hashable, Sendable {
        let identification: String?
        let schemeName: String?

        enum CodingKeys: String, CodingKey {
            case identification
            case schemeName = "scheme_name"
        }
    }

    // MARK: - Balance

    struct BalancesResponse: Codable, Sendable {
        let balances: [Balance]
    }

    struct Balance: Codable, Hashable, Sendable {
        let name: String?
        let balanceAmount: Amount
        let balanceType: String?         // "CLAV" (closing), "ITBD" (interim), "OPBD" (opening), etc.
        let referenceDate: String?

        enum CodingKeys: String, CodingKey {
            case name
            case balanceAmount = "balance_amount"
            case balanceType = "balance_type"
            case referenceDate = "reference_date"
        }
    }

    struct Amount: Codable, Hashable, Sendable {
        let currency: String
        let amount: String               // string pentru a păstra precizia, parse-uim cu Decimal
    }

    // MARK: - Transactions

    struct TransactionsResponse: Codable, Sendable {
        let transactions: [BankTransaction]
        let continuationKey: String?

        enum CodingKeys: String, CodingKey {
            case transactions
            case continuationKey = "continuation_key"
        }
    }

    struct BankTransaction: Codable, Hashable, Sendable {
        let transactionId: String?
        let entryReference: String?
        let bookingDate: String?         // YYYY-MM-DD
        let valueDate: String?
        let transactionDate: String?
        let transactionAmount: Amount
        let creditor: Party?
        let debtor: Party?
        let creditorAccount: AccountID?
        let debtorAccount: AccountID?
        let remittanceInformation: [String]?
        let bankTransactionCode: String?
        let merchantCategoryCode: String?
        let transactionStatus: String?   // "BOOK" booked, "PDNG" pending, "INFO" info

        enum CodingKeys: String, CodingKey {
            case transactionId = "transaction_id"
            case entryReference = "entry_reference"
            case bookingDate = "booking_date"
            case valueDate = "value_date"
            case transactionDate = "transaction_date"
            case transactionAmount = "transaction_amount"
            case creditor, debtor
            case creditorAccount = "creditor_account"
            case debtorAccount = "debtor_account"
            case remittanceInformation = "remittance_information"
            case bankTransactionCode = "bank_transaction_code"
            case merchantCategoryCode = "merchant_category_code"
            case transactionStatus = "transaction_status"
        }
    }

    struct Party: Codable, Hashable, Sendable {
        let name: String?
    }

    // MARK: - Error response

    struct APIError: Codable, Sendable {
        let error: String?
        let message: String?
        let code: String?
    }
}
