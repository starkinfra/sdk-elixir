# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to the following versioning pattern:

Given a version number MAJOR.MINOR.PATCH, increment:

- MAJOR version when the **API** version is incremented. This may include backwards incompatible changes;
- MINOR version when **breaking changes** are introduced OR **new functionalities** are added in a backwards compatible manner;
- PATCH version when backwards compatible bug **fixes** are implemented.

## [Unreleased]

## [0.4.0] - 2026-12-18
### Changed
- starkbank_ecdsa to v2.0.0 (P-256 and P-384 support, hedged RFC 6979 nonces and low-S signatures; secp256k1 keys keep working as before)
### Fixed
- Event.parse! and PixReversal.parse!, which returned the {:ok, {resource, cache_pid}} tuple of parse() instead of {resource, cache_pid}

## [0.3.0] - 2026-12-15
### Added
- PublicKey resource with query, query!, page and page! functions
### Changed
- signature verification tries the cached Stark public key first, then fetches up to 10 keys (limit=10) in at most one request and tries each of them. Only the first usable key of the list is cached, so a key the API no longer lists keeps verifying from the cache until a verification fails and the list is fetched again
### Fixed
- signature verification crashing on a signature that is well-formed DER of the wrong structure or holds a negative INTEGER, which now returns invalidSignature without any request, and on a listed public key it cannot read (wrong structure, RSA, Ed25519, an enormous EC point), which is now skipped. A listed P-256 key is skipped too and never cached
- an unexpected /public-key response with status 200 returns an unknownError with a fixed message and no response body; a failed request keeps the cached key, and a list with no usable key empties it
- the cache Agent that verify starts without a cache_pid is now stopped in every outcome, and the one parse and parse_and_verify start is stopped when the verification fails or raises

## [0.2.0] - 2026-12-01
### Added
- template_replacements parameter to CreditNote, as a CreditNote.TemplateReplacements struct or a map
- IssuingCard.update_multi and update_multi! functions, to update several cards in one request (PATCH /v2/issuing-card), through a patch_multi in the SDK's Rest module
- holder_name, holder_tax_id and holder_external_id parameters to IssuingCard.update, to assign a holder to a pending card
- dispute_id attribute to PixRequest resource
- PixSubscriptionBacenId utility to generate Pix subscription bacenIds
- AiKnowledgeBase, AiVoice, AiSpeech, AiTranscript, AiAgent, AiChat and AiMessage resources
- Deprecated create pix infraction
- StaticBrcode resource
- DynamicBrcode resource
- PixKeyHolmes resource
- PixKeyHolmes.Log sub-resource
- PixInternalTransactionReport resource
- PixInternalTransactionReport.Log sub-resource
- PixPullRequest resource
- PixPullRequest.Log sub-resource
- Ledger resource
- Ledger.Rule sub-resource
- Ledger.Log sub-resource
- LedgerTransaction resource
- CreditHolmes resource
- CreditHolmes.Log sub-resource
- CreditPreview resource
- CreditPreview.CreditNotePreview sub-resource
- CreditNote.pdf method
- CreditNote.payment method
- IssuingBillingInvoice resource
- IssuingBillingTransaction resource
- IssuingDesign resource
- IssuingEmbossingKit resource
- IssuingEmbossingRequest resource
- IssuingEmbossingRequest.Log sub-resource
- IssuingRestock resource
- IssuingRestock.Log sub-resource
- PixFraud resource
- PixFraud.Log sub-resource
- PixPullSubscription resource
- PixPullSubscription.Log sub-resource
- IssuingStock resource
- IssuingStock.Log sub-resource
- IssuingRule missing parameters
- schedule and purposes attributes to IssuingRule resource
- PixUser resource
- PixUser.Statistics sub-resource
- PixDispute resource
- PixDispute.Transaction sub-resource
- PixDispute.Log sub-resource
- priority and reason attributes and response method to PixRequest resource
- description attribute and response method to PixReversal resource
- tags, flow, dispute_id, is_monitoring_required and reversal attributes to PixChargeback resource
- tags, bacen_id, flow and claimer_bank_code attributes to PixClaim resource
- method, operator_email, operator_phone, tags, fraud_type, fraud_id, flow, amount and dispute_id attributes to PixInfraction resource
- chunk_count attribute to PixStatement resource
- update method and product_id, installment_count, merchant_category_type, merchant_category_number, confirmed, description, metadata and zip_code attributes to IssuingPurchase resource
- installment attribute to IssuingPurchase.Log sub-resource
- product_id and is_pin_defined attributes to IssuingCard resource
- limit and max_limit attributes to IssuingBalance resource
- brcode, due, link and metadata attributes to IssuingInvoice resource
- customer_type attribute to IssuingProduct resource
- Rule sub-resource and rules, debtor_workspace_id and nominal_interest attributes to CreditNote resource
- BrcodePreview resource
- IssuingToken resource
- IssuingToken.Log sub-resource
- IssuingTokenDesign resource
- IssuingTokenRequest sub-resource
- IssuingTokenActivation sub-resource
- IssuingStockRule resource
- CardMethod sub-resource
- MerchantCategory sub-resource
- MerchantCountry sub-resource
- IndividualAccountRequest resource
- IndividualAccountRequest.Address sub-resource
- IndividualAccountRequest.Log sub-resource
- IndividualAccountAttachment resource
- IndividualAccountAttachment.Log sub-resource
- IndividualIdentity resource
- IndividualIdentity.Log sub-resource
- BusinessIdentity resource
- BusinessIdentity.Log sub-resource
- BusinessAttachment resource
- BusinessAttachment.Log sub-resource
- BusinessAccountRequest resource
- BusinessAccountRequest.Address sub-resource
- BusinessAccountRequest.Owner sub-resource
- BusinessAccountRequest.Log sub-resource
- CreditSigner resource
### Changed
- holder_name, holder_tax_id and holder_external_id are no longer enforced keys of the IssuingCard struct, so a physical card can be created without a holder
- IssuingBin resource to IssuingProduct
- settlement parameter to funding_type and client parameter to holder_type of IssuingProduct
- IssuingAuthorization parse and response to IssuingPurchase.parse and IssuingPurchase.response
- CreditNote signers attribute to return CreditSigner structs, with the same fields as CreditNote.Signer
- IssuingRule categories, countries and methods attributes to return MerchantCategory, MerchantCountry and CardMethod structs
### Deprecated
- CreditNote.Signer sub-resource, replaced by CreditSigner resource
### Fixed
- query parameters in post requests
- user option sent as query string in post requests
- ssl and public_key applications missing from extra_applications, breaking every request on OTP 26+
- query parameters in delete requests
- amount, expiration, document_id, status, transaction_ids, workspace_id and tax_amount attributes of CreditNote resource not being parsed
- README headings for PixKey, PixClaim, IssuingEmbossingRequest and Webhook
- CreditNote.Invoice parsing crash when descriptions or discounts are nil
- nominal_amount required by CreditNote struct, which prevented creating a CreditNote with only amount
- IssuingPurchase.response! sending amount 0, an empty reason and empty tags when they were not given
- missing uppercase X in the random characters of BacenId, EndToEndId, ReturnId and PixSubscriptionBacenId
### Removed
- IssuingAuthorization resource
- category parameter of IssuingProduct resource

## [0.1.0] - 2022-06-03
### Added
- credit receiver's billing address on CreditNote

## [0.0.1] - 2022-05-27
### Added
- CreditNote resource for money lending with Stark Infra's endorsement
- PixRequest resource for Indirect and Direct Participants
- PixReversal resource for Indirect and Direct Participants
- PixDirector resource for Direct Participants
- PixBalance resource for Indirect and Direct Participants
- PixStatement resource for Direct Participants
- PixClaim resource for Indirect and Direct Participants
- PixKey resource for Indirect and Direct Participants
- PixDomain resource for Indirect and Direct Participants
- PixInfraction resource for Indirect and Direct Participants
- PixChargeback resource for Indirect and Direct Participants
- IssuingAuthorization resource for Sub Issuers
- IssuingBalance resource for Sub Issuers
- IssuingBin resource for Sub Issuers
- IssuingCard resource for Sub Issuers
- IssuingHolder resource for Sub Issuers
- IssuingInvoice resource for Sub Issuers
- IssuingPurchase resource for Sub Issuers
- IssuingTransaction resource for Sub Issuers
- IssuingWithdrawal resource for Sub Issuers
- Webhook resource to receive Events
- Event resource for webhook receptions
- Event.Attempt sub-resource to allow retrieval of information on failed webhook event delivery attempts
