;; Multi-Vendor Escrow Platform
;; Secure payment processing with enhanced buyer/seller protection

;; Constants
(define-constant CONTRACT_ADMIN tx-sender)
(define-constant ERR_UNAUTHORIZED_ACCESS (err u1001))
(define-constant ERR_INVALID_TRANSACTION_DATA (err u1002))
(define-constant ERR_TRANSACTION_NOT_FOUND (err u1003))
(define-constant ERR_TRANSACTION_ALREADY_COMPLETED (err u1004))
(define-constant ERR_VENDOR_NOT_APPROVED (err u1005))
(define-constant ERR_BUYER_PROTECTION_WINDOW_ACTIVE (err u1006))
(define-constant ERR_INVALID_INPUT_PARAMETERS (err u1007))
(define-constant ERR_INVALID_PRINCIPAL_ADDRESS (err u1008))
(define-constant ERR_INSUFFICIENT_CONTRACT_BALANCE (err u1009))
(define-constant ERR_REENTRANCY_GUARD_FAILED (err u1010))
(define-constant PROCESSING_FEE_BASIS_POINTS u200) ;; 2% = 200 basis points
(define-constant BUYER_PROTECTION_DURATION_BLOCKS u720) ;; ~5 days
(define-constant MINIMUM_TRANSACTION_AMOUNT u500000) ;; 0.5 STX
(define-constant MAXIMUM_TRANSACTION_AMOUNT u100000000000) ;; 100,000 STX
(define-constant MAX_DESCRIPTION_LENGTH u100)
(define-constant MAX_DISPUTE_REASON_LENGTH u200)
(define-constant BASIS_POINTS_DIVISOR u10000)

;; Data Variables
(define-data-var transaction-id-counter uint u1)
(define-data-var contract-commission-balance uint u0)
(define-data-var platform-operational bool true)
(define-data-var reentrancy-lock bool false)

;; Data Maps - Transaction Records
(define-map transaction-ledger
  { transaction-id: uint }
  {
    buyer-address: principal,
    vendor-address: principal,
    purchase-amount: uint,
    processing-fee-amount: uint,
    creation-block-height: uint,
    transaction-state: (string-ascii 20),
    buyer-accepted-delivery: bool,
    item-details: (string-ascii 100)
  })

;; Data Maps - Vendor Management
(define-map approved-vendors
  { vendor-address: principal }
  { is-approved: bool, merchant-reputation-score: uint, total-transactions: uint })

;; Data Maps - Dispute Tracking
(define-map transaction-disputes
  { transaction-id: uint }
  { dispute-description: (string-ascii 200), is-dispute-active: bool, dispute-timestamp: uint })

;; Private Helper Functions

(define-private (compute-processing-fee (amount uint))
  (/ (* amount PROCESSING_FEE_BASIS_POINTS) BASIS_POINTS_DIVISOR))

(define-private (verify-admin-authority)
  (is-eq tx-sender CONTRACT_ADMIN))

(define-private (check-vendor-approved (vendor-principal principal))
  (default-to false (get is-approved (map-get? approved-vendors { vendor-address: vendor-principal }))))

(define-private (verify-protection-window-active (block-height-created uint))
  (< stacks-block-height (+ block-height-created BUYER_PROTECTION_DURATION_BLOCKS)))

(define-private (validate-transaction-id (tid uint))
  (and 
    (> tid u0)
    (< tid (var-get transaction-id-counter))))

(define-private (validate-transaction-amount (amount uint))
  (and 
    (>= amount MINIMUM_TRANSACTION_AMOUNT)
    (<= amount MAXIMUM_TRANSACTION_AMOUNT)))

(define-private (validate-description-field (desc (string-ascii 100)))
  (and 
    (> (len desc) u0)
    (<= (len desc) MAX_DESCRIPTION_LENGTH)))

(define-private (validate-dispute-reason-field (reason (string-ascii 200)))
  (and 
    (> (len reason) u0)
    (<= (len reason) MAX_DISPUTE_REASON_LENGTH)))

(define-private (validate-principal-not-contract (principal-address principal))
  (not (is-eq principal-address (as-contract tx-sender))))

(define-private (validate-amount-positive (amount uint))
  (and 
    (> amount u0)
    (<= amount MAXIMUM_TRANSACTION_AMOUNT)))

(define-private (enable-reentrancy-guard)
  (begin
    (asserts! (not (var-get reentrancy-lock)) ERR_REENTRANCY_GUARD_FAILED)
    (var-set reentrancy-lock true)
    (ok u0)))

(define-private (disable-reentrancy-guard)
  (begin
    (var-set reentrancy-lock false)))

;; Public Transaction Functions

(define-public (initiate-vendor-transaction (vendor-principal principal) (purchase-amount uint) (item-description (string-ascii 100)))
  (let (
    (new-transaction-id (var-get transaction-id-counter))
    (vendor-address vendor-principal)
    (transaction-amount purchase-amount)
    (item-info item-description)
  )
    (asserts! (var-get platform-operational) ERR_UNAUTHORIZED_ACCESS)
    (asserts! (validate-principal-not-contract vendor-address) ERR_INVALID_PRINCIPAL_ADDRESS)
    (asserts! (validate-transaction-amount transaction-amount) ERR_INVALID_TRANSACTION_DATA)
    (asserts! (validate-description-field item-info) ERR_INVALID_INPUT_PARAMETERS)
    (asserts! (check-vendor-approved vendor-address) ERR_VENDOR_NOT_APPROVED)
    (asserts! (not (is-eq tx-sender vendor-address)) ERR_INVALID_TRANSACTION_DATA)
    (try! (enable-reentrancy-guard))
    
    (let (
      (computed-fee (compute-processing-fee transaction-amount))
      (total-settlement-amount (+ transaction-amount computed-fee))
    )
      (match (stx-transfer? total-settlement-amount tx-sender (as-contract tx-sender))
        success (begin
          (map-set transaction-ledger
            { transaction-id: new-transaction-id }
            {
              buyer-address: tx-sender,
              vendor-address: vendor-address,
              purchase-amount: transaction-amount,
              processing-fee-amount: computed-fee,
              creation-block-height: stacks-block-height,
              transaction-state: "pending",
              buyer-accepted-delivery: false,
              item-details: item-info
            })
          
          (var-set transaction-id-counter (+ new-transaction-id u1))
          (disable-reentrancy-guard)
          (ok new-transaction-id))
        error (begin
          (disable-reentrancy-guard)
          (err error))))))

(define-public (confirm-purchase-delivery (transaction-id uint))
  (let (
    (tid transaction-id)
  )
    (asserts! (var-get platform-operational) ERR_UNAUTHORIZED_ACCESS)
    (asserts! (validate-transaction-id tid) ERR_INVALID_INPUT_PARAMETERS)
    (try! (enable-reentrancy-guard))
    
    (let (
      (tx-record (unwrap! (map-get? transaction-ledger { transaction-id: tid }) ERR_TRANSACTION_NOT_FOUND))
    )
      (asserts! (is-eq tx-sender (get buyer-address tx-record)) ERR_UNAUTHORIZED_ACCESS)
      (asserts! (is-eq (get transaction-state tx-record) "pending") ERR_TRANSACTION_ALREADY_COMPLETED)
      
      (match (as-contract (stx-transfer? (get purchase-amount tx-record) tx-sender (get vendor-address tx-record)))
        success (begin
          (map-set transaction-ledger
            { transaction-id: tid }
            (merge tx-record { 
              transaction-state: "completed",
              buyer-accepted-delivery: true
            }))
          
          (var-set contract-commission-balance (+ (var-get contract-commission-balance) (get processing-fee-amount tx-record)))
          (disable-reentrancy-guard)
          (ok true))
        error (begin
          (disable-reentrancy-guard)
          (err error))))))

(define-public (auto-release-escrow-funds (transaction-id uint))
  (let (
    (tid transaction-id)
  )
    (asserts! (var-get platform-operational) ERR_UNAUTHORIZED_ACCESS)
    (asserts! (validate-transaction-id tid) ERR_INVALID_INPUT_PARAMETERS)
    (try! (enable-reentrancy-guard))
    
    (let (
      (tx-record (unwrap! (map-get? transaction-ledger { transaction-id: tid }) ERR_TRANSACTION_NOT_FOUND))
    )
      (asserts! (is-eq (get transaction-state tx-record) "pending") ERR_TRANSACTION_ALREADY_COMPLETED)
      (asserts! (not (verify-protection-window-active (get creation-block-height tx-record))) ERR_BUYER_PROTECTION_WINDOW_ACTIVE)
      
      (match (as-contract (stx-transfer? (get purchase-amount tx-record) tx-sender (get vendor-address tx-record)))
        success (begin
          (map-set transaction-ledger
            { transaction-id: tid }
            (merge tx-record { transaction-state: "auto-released" }))
          
          (var-set contract-commission-balance (+ (var-get contract-commission-balance) (get processing-fee-amount tx-record)))
          (disable-reentrancy-guard)
          (ok true))
        error (begin
          (disable-reentrancy-guard)
          (err error))))))

(define-public (file-transaction-dispute (transaction-id uint) (dispute-reason (string-ascii 200)))
  (let (
    (tid transaction-id)
    (reason-text dispute-reason)
  )
    (asserts! (var-get platform-operational) ERR_UNAUTHORIZED_ACCESS)
    (asserts! (validate-transaction-id tid) ERR_INVALID_INPUT_PARAMETERS)
    (asserts! (validate-dispute-reason-field reason-text) ERR_INVALID_INPUT_PARAMETERS)
    (try! (enable-reentrancy-guard))
    
    (let (
      (tx-record (unwrap! (map-get? transaction-ledger { transaction-id: tid }) ERR_TRANSACTION_NOT_FOUND))
    )
      (asserts! (is-eq tx-sender (get buyer-address tx-record)) ERR_UNAUTHORIZED_ACCESS)
      (asserts! (is-eq (get transaction-state tx-record) "pending") ERR_TRANSACTION_ALREADY_COMPLETED)
      (asserts! (verify-protection-window-active (get creation-block-height tx-record)) ERR_BUYER_PROTECTION_WINDOW_ACTIVE)
      
      (map-set transaction-disputes
        { transaction-id: tid }
        { dispute-description: reason-text, is-dispute-active: true, dispute-timestamp: stacks-block-height })
      
      (map-set transaction-ledger
        { transaction-id: tid }
        (merge tx-record { transaction-state: "under-review" }))
      
      (disable-reentrancy-guard)
      (ok true))))

(define-public (admin-resolve-transaction-dispute (transaction-id uint) (refund-to-buyer bool))
  (let (
    (tid transaction-id)
    (should-refund refund-to-buyer)
  )
    (asserts! (verify-admin-authority) ERR_UNAUTHORIZED_ACCESS)
    (asserts! (validate-transaction-id tid) ERR_INVALID_INPUT_PARAMETERS)
    (try! (enable-reentrancy-guard))
    
    (let (
      (tx-record (unwrap! (map-get? transaction-ledger { transaction-id: tid }) ERR_TRANSACTION_NOT_FOUND))
      (settlement-recipient (if should-refund (get buyer-address tx-record) (get vendor-address tx-record)))
    )
      (asserts! (is-eq (get transaction-state tx-record) "under-review") ERR_TRANSACTION_ALREADY_COMPLETED)
      
      (match (as-contract (stx-transfer? (get purchase-amount tx-record) tx-sender settlement-recipient))
        success (begin
          (map-set transaction-ledger
            { transaction-id: tid }
            (merge tx-record { transaction-state: "dispute-resolved" }))
          
          (map-set transaction-disputes
            { transaction-id: tid }
            { dispute-description: "", is-dispute-active: false, dispute-timestamp: u0 })
          
          (var-set contract-commission-balance (+ (var-get contract-commission-balance) (get processing-fee-amount tx-record)))
          (disable-reentrancy-guard)
          (ok true))
        error (begin
          (disable-reentrancy-guard)
          (err error))))))

;; Admin Management Functions

(define-public (register-approved-vendor (vendor-address principal))
  (let (
    (vendor vendor-address)
  )
    (asserts! (verify-admin-authority) ERR_UNAUTHORIZED_ACCESS)
    (asserts! (validate-principal-not-contract vendor) ERR_INVALID_PRINCIPAL_ADDRESS)
    (map-set approved-vendors
      { vendor-address: vendor }
      { is-approved: true, merchant-reputation-score: u100, total-transactions: u0 })
    (ok true)))

(define-public (deactivate-vendor-account (vendor-address principal))
  (let (
    (vendor vendor-address)
  )
    (asserts! (verify-admin-authority) ERR_UNAUTHORIZED_ACCESS)
    (asserts! (validate-principal-not-contract vendor) ERR_INVALID_PRINCIPAL_ADDRESS)
    (map-set approved-vendors
      { vendor-address: vendor }
      { is-approved: false, merchant-reputation-score: u0, total-transactions: u0 })
    (ok true)))

(define-public (update-vendor-reputation (vendor-address principal) (new-score uint))
  (let (
    (vendor vendor-address)
    (score new-score)
  )
    (asserts! (verify-admin-authority) ERR_UNAUTHORIZED_ACCESS)
    (asserts! (validate-principal-not-contract vendor) ERR_INVALID_PRINCIPAL_ADDRESS)
    (asserts! (check-vendor-approved vendor) ERR_VENDOR_NOT_APPROVED)
    (let (
      (vendor-record (unwrap! (map-get? approved-vendors { vendor-address: vendor }) ERR_VENDOR_NOT_APPROVED))
    )
      (map-set approved-vendors
        { vendor-address: vendor }
        (merge vendor-record { merchant-reputation-score: score }))
      (ok true))))

(define-public (toggle-platform-operations)
  (begin
    (asserts! (verify-admin-authority) ERR_UNAUTHORIZED_ACCESS)
    (var-set platform-operational (not (var-get platform-operational)))
    (ok true)))

(define-public (withdraw-platform-commission (withdrawal-amount uint))
  (let (
    (amount withdrawal-amount)
  )
    (asserts! (verify-admin-authority) ERR_UNAUTHORIZED_ACCESS)
    (asserts! (validate-amount-positive amount) ERR_INVALID_TRANSACTION_DATA)
    (asserts! (<= amount (var-get contract-commission-balance)) ERR_INSUFFICIENT_CONTRACT_BALANCE)
    (try! (enable-reentrancy-guard))
    
    (match (as-contract (stx-transfer? amount tx-sender CONTRACT_ADMIN))
      success (begin
        (var-set contract-commission-balance (- (var-get contract-commission-balance) amount))
        (disable-reentrancy-guard)
        (ok true))
      error (begin
        (disable-reentrancy-guard)
        (err error)))))

;; Read-Only Query Functions

(define-read-only (get-transaction-details (transaction-id uint))
  (if (validate-transaction-id transaction-id)
    (map-get? transaction-ledger { transaction-id: transaction-id })
    none))

(define-read-only (get-vendor-credentials (vendor-address principal))
  (if (validate-principal-not-contract vendor-address)
    (map-get? approved-vendors { vendor-address: vendor-address })
    none))

(define-read-only (get-dispute-details (transaction-id uint))
  (if (validate-transaction-id transaction-id)
    (map-get? transaction-disputes { transaction-id: transaction-id })
    none))

(define-read-only (get-platform-metrics)
  {
    total-transactions-processed: (var-get transaction-id-counter),
    accumulated-commission-balance: (var-get contract-commission-balance),
    platform-is-operational: (var-get platform-operational),
    current-protection-window-blocks: BUYER_PROTECTION_DURATION_BLOCKS
  })

(define-read-only (compute-fee-estimate (item-purchase-amount uint))
  (if (validate-transaction-amount item-purchase-amount)
    (some (compute-processing-fee item-purchase-amount))
    none))
