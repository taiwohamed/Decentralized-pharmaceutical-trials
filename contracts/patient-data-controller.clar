;; Patient Data Controller Smart Contract
;; Manages patient consent, data sharing, anonymization, compliance tracking, and payment release

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-consent (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-milestone-not-met (err u106))
(define-constant err-invalid-status (err u107))

;; Data Variables
(define-data-var trial-active bool true)
(define-data-var total-patients uint u0)
(define-data-var total-sites uint u0)
(define-data-var compliance-threshold uint u90)

;; Data Maps

;; Patient registration and consent tracking
(define-map patients
  { patient-id: (string-ascii 64) }
  {
    anonymous-id: (string-ascii 128),
    consent-status: bool,
    consent-timestamp: uint,
    data-sharing-enabled: bool,
    trial-site: principal,
    enrollment-date: uint,
    status: (string-ascii 20)
  }
)

;; Trial site authorization
(define-map trial-sites
  { site-address: principal }
  {
    site-name: (string-ascii 100),
    authorized: bool,
    registration-date: uint,
    patient-count: uint,
    compliance-score: uint
  }
)

;; Data sharing permissions between sites
(define-map data-sharing-permissions
  { from-site: principal, to-site: principal }
  {
    approved: bool,
    approval-date: uint,
    data-types: (list 10 (string-ascii 50))
  }
)

;; Anonymization key management
(define-map anonymization-keys
  { patient-id: (string-ascii 64) }
  {
    key-hash: (buff 32),
    created-at: uint,
    last-rotated: uint,
    rotation-count: uint
  }
)

;; Protocol compliance tracking
(define-map compliance-records
  { record-id: uint }
  {
    patient-id: (string-ascii 64),
    trial-site: principal,
    compliance-type: (string-ascii 50),
    status: bool,
    timestamp: uint,
    notes: (string-ascii 256)
  }
)

;; Payment milestones
(define-map payment-milestones
  { milestone-id: uint }
  {
    trial-site: principal,
    amount: uint,
    description: (string-ascii 200),
    criteria-met: bool,
    paid: bool,
    due-date: uint,
    completion-date: uint
  }
)

;; Counters
(define-data-var compliance-record-nonce uint u0)
(define-data-var milestone-nonce uint u0)

;; Read-only functions

(define-read-only (get-patient-info (patient-id (string-ascii 64)))
  (map-get? patients { patient-id: patient-id })
)

(define-read-only (get-trial-site-info (site-address principal))
  (map-get? trial-sites { site-address: site-address })
)

(define-read-only (check-data-sharing-permission (from-site principal) (to-site principal))
  (map-get? data-sharing-permissions { from-site: from-site, to-site: to-site })
)

(define-read-only (get-anonymization-key (patient-id (string-ascii 64)))
  (map-get? anonymization-keys { patient-id: patient-id })
)

(define-read-only (get-compliance-record (record-id uint))
  (map-get? compliance-records { record-id: record-id })
)

(define-read-only (get-payment-milestone (milestone-id uint))
  (map-get? payment-milestones { milestone-id: milestone-id })
)

(define-read-only (is-trial-active)
  (var-get trial-active)
)

(define-read-only (get-total-patients)
  (var-get total-patients)
)

(define-read-only (get-total-sites)
  (var-get total-sites)
)

;; Public functions

;; Register a new trial site
(define-public (register-trial-site (site-address principal) (site-name (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? trial-sites { site-address: site-address })) err-already-exists)
    
    (map-set trial-sites
      { site-address: site-address }
      {
        site-name: site-name,
        authorized: true,
        registration-date: block-height,
        patient-count: u0,
        compliance-score: u100
      }
    )
    
    (var-set total-sites (+ (var-get total-sites) u1))
    (ok true)
  )
)

;; Register a new patient
(define-public (register-patient 
  (patient-id (string-ascii 64)) 
  (anonymous-id (string-ascii 128))
  (trial-site principal))
  (let
    (
      (site-info (unwrap! (map-get? trial-sites { site-address: trial-site }) err-not-found))
    )
    (asserts! (get authorized site-info) err-unauthorized)
    (asserts! (is-none (map-get? patients { patient-id: patient-id })) err-already-exists)
    
    (map-set patients
      { patient-id: patient-id }
      {
        anonymous-id: anonymous-id,
        consent-status: false,
        consent-timestamp: u0,
        data-sharing-enabled: false,
        trial-site: trial-site,
        enrollment-date: block-height,
        status: "enrolled"
      }
    )
    
    ;; Update site patient count
    (map-set trial-sites
      { site-address: trial-site }
      (merge site-info { patient-count: (+ (get patient-count site-info) u1) })
    )
    
    (var-set total-patients (+ (var-get total-patients) u1))
    (ok true)
  )
)

;; Update patient consent
(define-public (update-consent 
  (patient-id (string-ascii 64)) 
  (consent-status bool)
  (data-sharing-enabled bool))
  (let
    (
      (patient-info (unwrap! (map-get? patients { patient-id: patient-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get trial-site patient-info)) err-unauthorized)
    
    (map-set patients
      { patient-id: patient-id }
      (merge patient-info {
        consent-status: consent-status,
        consent-timestamp: block-height,
        data-sharing-enabled: data-sharing-enabled
      })
    )
    
    (ok true)
  )
)

;; Generate anonymization key
(define-public (generate-anonymization-key 
  (patient-id (string-ascii 64))
  (key-hash (buff 32)))
  (let
    (
      (patient-info (unwrap! (map-get? patients { patient-id: patient-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get trial-site patient-info)) err-unauthorized)
    
    (map-set anonymization-keys
      { patient-id: patient-id }
      {
        key-hash: key-hash,
        created-at: block-height,
        last-rotated: block-height,
        rotation-count: u0
      }
    )
    
    (ok true)
  )
)

;; Approve data sharing between sites
(define-public (approve-data-sharing 
  (from-site principal) 
  (to-site principal)
  (data-types (list 10 (string-ascii 50))))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? trial-sites { site-address: from-site })) err-not-found)
    (asserts! (is-some (map-get? trial-sites { site-address: to-site })) err-not-found)
    
    (map-set data-sharing-permissions
      { from-site: from-site, to-site: to-site }
      {
        approved: true,
        approval-date: block-height,
        data-types: data-types
      }
    )
    
    (ok true)
  )
)

;; Share anonymized data
(define-public (share-data 
  (patient-id (string-ascii 64))
  (to-site principal))
  (let
    (
      (patient-info (unwrap! (map-get? patients { patient-id: patient-id }) err-not-found))
      (from-site (get trial-site patient-info))
      (permission (unwrap! (map-get? data-sharing-permissions { from-site: from-site, to-site: to-site }) err-unauthorized))
    )
    (asserts! (get data-sharing-enabled patient-info) err-invalid-consent)
    (asserts! (get approved permission) err-unauthorized)
    
    (ok true)
  )
)

;; Record protocol compliance
(define-public (record-compliance
  (patient-id (string-ascii 64))
  (compliance-type (string-ascii 50))
  (status bool)
  (notes (string-ascii 256)))
  (let
    (
      (patient-info (unwrap! (map-get? patients { patient-id: patient-id }) err-not-found))
      (record-id (var-get compliance-record-nonce))
    )
    (asserts! (is-eq tx-sender (get trial-site patient-info)) err-unauthorized)
    
    (map-set compliance-records
      { record-id: record-id }
      {
        patient-id: patient-id,
        trial-site: tx-sender,
        compliance-type: compliance-type,
        status: status,
        timestamp: block-height,
        notes: notes
      }
    )
    
    (var-set compliance-record-nonce (+ record-id u1))
    (ok record-id)
  )
)

;; Create payment milestone
(define-public (create-milestone
  (trial-site principal)
  (amount uint)
  (description (string-ascii 200))
  (due-date uint))
  (let
    (
      (milestone-id (var-get milestone-nonce))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? trial-sites { site-address: trial-site })) err-not-found)
    
    (map-set payment-milestones
      { milestone-id: milestone-id }
      {
        trial-site: trial-site,
        amount: amount,
        description: description,
        criteria-met: false,
        paid: false,
        due-date: due-date,
        completion-date: u0
      }
    )
    
    (var-set milestone-nonce (+ milestone-id u1))
    (ok milestone-id)
  )
)

;; Mark milestone as completed
(define-public (complete-milestone (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? payment-milestones { milestone-id: milestone-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get criteria-met milestone)) err-invalid-status)
    
    (map-set payment-milestones
      { milestone-id: milestone-id }
      (merge milestone {
        criteria-met: true,
        completion-date: block-height
      })
    )
    
    (ok true)
  )
)

;; Release payment for milestone
(define-public (release-payment (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? payment-milestones { milestone-id: milestone-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get criteria-met milestone) err-milestone-not-met)
    (asserts! (not (get paid milestone)) err-invalid-status)
    
    ;; Transfer STX payment
    (try! (stx-transfer? (get amount milestone) tx-sender (get trial-site milestone)))
    
    (map-set payment-milestones
      { milestone-id: milestone-id }
      (merge milestone { paid: true })
    )
    
    (ok true)
  )
)

;; Update patient status
(define-public (update-patient-status 
  (patient-id (string-ascii 64))
  (new-status (string-ascii 20)))
  (let
    (
      (patient-info (unwrap! (map-get? patients { patient-id: patient-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get trial-site patient-info)) err-unauthorized)
    
    (map-set patients
      { patient-id: patient-id }
      (merge patient-info { status: new-status })
    )
    
    (ok true)
  )
)

;; Toggle trial active status
(define-public (toggle-trial-status)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set trial-active (not (var-get trial-active)))
    (ok (var-get trial-active))
  )
)


;; title: patient-data-controller
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

