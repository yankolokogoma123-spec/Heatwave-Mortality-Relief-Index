;; title: relief-payouts
;; version: 1.0.0
;; summary: Automated relief payout calculation and distribution
;; description: Payout curve based on cumulative heat stress-hours with automated beneficiary payments

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-beneficiary-not-found (err u301))
(define-constant err-insufficient-pool (err u302))
(define-constant err-already-paid (err u303))
(define-constant err-threshold-not-met (err u304))
(define-constant err-invalid-payout (err u305))
(define-constant err-pool-not-found (err u306))
(define-constant err-beneficiary-exists (err u307))
(define-constant err-zero-amount (err u308))
(define-constant err-unauthorized (err u309))

;; Payout tier thresholds (stress-hours)
(define-constant tier-1-threshold u24)   ;; 24 hours
(define-constant tier-2-threshold u48)   ;; 48 hours
(define-constant tier-3-threshold u72)   ;; 72 hours
(define-constant tier-4-threshold u120)  ;; 120 hours

;; Payout amounts (in microSTX)
(define-constant tier-1-payout u100000000)  ;; 100 STX
(define-constant tier-2-payout u250000000)  ;; 250 STX
(define-constant tier-3-payout u500000000)  ;; 500 STX
(define-constant tier-4-payout u1000000000) ;; 1000 STX

;; Max payout per beneficiary per period
(define-constant max-payout-per-beneficiary u1000000000) ;; 1000 STX

;; data vars
(define-data-var total-beneficiaries uint u0)
(define-data-var total-payouts-distributed uint u0)
(define-data-var total-amount-distributed uint u0)
(define-data-var payout-counter uint u0)

;; data maps

;; Beneficiary registration
(define-map beneficiaries
  { beneficiary: principal }
  {
    name: (string-ascii 64),
    city-id: (string-ascii 32),
    registered-at: uint,
    active: bool,
    total-received: uint
  }
)

;; Payout pools for periods
(define-map payout-pools
  { period-id: uint }
  {
    total-funded: uint,
    total-claimed: uint,
    remaining-balance: uint,
    active: bool,
    created-at: uint
  }
)

;; Payout records
(define-map payouts
  { payout-id: uint }
  {
    period-id: uint,
    beneficiary: principal,
    amount: uint,
    stress-hours: uint,
    tier: uint,
    paid-at: uint,
    stacks-block-height: uint
  }
)

;; Track if beneficiary has been paid for a period
(define-map period-beneficiary-paid
  { period-id: uint, beneficiary: principal }
  bool
)

;; Payout curves (custom per period)
(define-map payout-curves
  { period-id: uint, tier: uint }
  {
    threshold: uint,
    amount: uint
  }
)

;; Authorized payout processors
(define-map authorized-processors principal bool)

;; public functions

;; Register a beneficiary
(define-public (register-beneficiary
  (beneficiary principal)
  (name (string-ascii 64))
  (city-id (string-ascii 32)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? beneficiaries { beneficiary: beneficiary })) err-beneficiary-exists)
    (map-set beneficiaries
      { beneficiary: beneficiary }
      {
        name: name,
        city-id: city-id,
        registered-at: stacks-block-height,
        active: true,
        total-received: u0
      }
    )
    (var-set total-beneficiaries (+ (var-get total-beneficiaries) u1))
    (ok true)
  )
)

;; Fund a payout pool for a period
(define-public (fund-pool (period-id uint) (amount uint))
  (let
    (
      (current-pool (default-to
        { total-funded: u0, total-claimed: u0, remaining-balance: u0, active: true, created-at: stacks-block-height }
        (map-get? payout-pools { period-id: period-id })
      ))
    )
    (asserts! (> amount u0) err-zero-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set payout-pools
      { period-id: period-id }
      {
        total-funded: (+ (get total-funded current-pool) amount),
        total-claimed: (get total-claimed current-pool),
        remaining-balance: (+ (get remaining-balance current-pool) amount),
        active: true,
        created-at: (get created-at current-pool)
      }
    )
    (ok true)
  )
)

;; Authorize payout processor
(define-public (authorize-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-processors processor true))
  )
)

;; Configure payout curve for a period
(define-public (set-payout-tier
  (period-id uint)
  (tier uint)
  (threshold uint)
  (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-zero-amount)
    (ok (map-set payout-curves
      { period-id: period-id, tier: tier }
      { threshold: threshold, amount: amount }
    ))
  )
)

;; Process payout for beneficiary
(define-public (process-payout
  (period-id uint)
  (beneficiary principal)
  (stress-hours uint))
  (let
    (
      (beneficiary-data (unwrap! (map-get? beneficiaries { beneficiary: beneficiary }) err-beneficiary-not-found))
      (pool (unwrap! (map-get? payout-pools { period-id: period-id }) err-pool-not-found))
      (already-paid (default-to false (map-get? period-beneficiary-paid { period-id: period-id, beneficiary: beneficiary })))
      (payout-amount (calculate-payout-amount period-id stress-hours))
      (payout-tier (calculate-tier stress-hours))
      (payout-id (+ (var-get payout-counter) u1))
    )
    ;; Verify authorization
    (asserts! (or (is-eq tx-sender contract-owner) (default-to false (map-get? authorized-processors tx-sender))) err-unauthorized)
    ;; Verify not already paid
    (asserts! (not already-paid) err-already-paid)
    ;; Verify pool has sufficient balance
    (asserts! (>= (get remaining-balance pool) payout-amount) err-insufficient-pool)
    ;; Verify beneficiary is active
    (asserts! (get active beneficiary-data) (err u310))
    ;; Verify threshold is met
    (asserts! (>= stress-hours tier-1-threshold) err-threshold-not-met)
    
    ;; Transfer payout
    (try! (as-contract (stx-transfer? payout-amount tx-sender beneficiary)))
    
    ;; Record payout
    (map-set payouts
      { payout-id: payout-id }
      {
        period-id: period-id,
        beneficiary: beneficiary,
        amount: payout-amount,
        stress-hours: stress-hours,
        tier: payout-tier,
        paid-at: stacks-block-height,
        stacks-block-height: stacks-block-height
      }
    )
    
    ;; Mark as paid
    (map-set period-beneficiary-paid { period-id: period-id, beneficiary: beneficiary } true)
    
    ;; Update pool balance
    (map-set payout-pools
      { period-id: period-id }
      {
        total-funded: (get total-funded pool),
        total-claimed: (+ (get total-claimed pool) payout-amount),
        remaining-balance: (- (get remaining-balance pool) payout-amount),
        active: (get active pool),
        created-at: (get created-at pool)
      }
    )
    
    ;; Update beneficiary stats
    (map-set beneficiaries
      { beneficiary: beneficiary }
      (merge beneficiary-data { total-received: (+ (get total-received beneficiary-data) payout-amount) })
    )
    
    ;; Update global stats
    (var-set payout-counter payout-id)
    (var-set total-payouts-distributed (+ (var-get total-payouts-distributed) u1))
    (var-set total-amount-distributed (+ (var-get total-amount-distributed) payout-amount))
    
    (ok payout-amount)
  )
)

;; Deactivate beneficiary
(define-public (deactivate-beneficiary (beneficiary principal))
  (let
    (
      (beneficiary-data (unwrap! (map-get? beneficiaries { beneficiary: beneficiary }) err-beneficiary-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set beneficiaries
      { beneficiary: beneficiary }
      (merge beneficiary-data { active: false })
    ))
  )
)

;; Close payout pool
(define-public (close-pool (period-id uint))
  (let
    (
      (pool (unwrap! (map-get? payout-pools { period-id: period-id }) err-pool-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set payout-pools
      { period-id: period-id }
      (merge pool { active: false })
    ))
  )
)

;; read only functions

;; Get beneficiary info
(define-read-only (get-beneficiary (beneficiary principal))
  (ok (map-get? beneficiaries { beneficiary: beneficiary }))
)

;; Get payout pool
(define-read-only (get-pool (period-id uint))
  (ok (map-get? payout-pools { period-id: period-id }))
)

;; Get payout record
(define-read-only (get-payout (payout-id uint))
  (ok (map-get? payouts { payout-id: payout-id }))
)

;; Check if beneficiary has been paid for period
(define-read-only (has-been-paid (period-id uint) (beneficiary principal))
  (ok (default-to false (map-get? period-beneficiary-paid { period-id: period-id, beneficiary: beneficiary })))
)

;; Calculate payout amount for stress-hours
(define-read-only (calculate-payout-amount (period-id uint) (stress-hours uint))
  (if (>= stress-hours tier-4-threshold)
    tier-4-payout
    (if (>= stress-hours tier-3-threshold)
      tier-3-payout
      (if (>= stress-hours tier-2-threshold)
        tier-2-payout
        (if (>= stress-hours tier-1-threshold)
          tier-1-payout
          u0
        )
      )
    )
  )
)

;; Get payout tier for stress-hours
(define-read-only (calculate-tier (stress-hours uint))
  (if (>= stress-hours tier-4-threshold)
    u4
    (if (>= stress-hours tier-3-threshold)
      u3
      (if (>= stress-hours tier-2-threshold)
        u2
        (if (>= stress-hours tier-1-threshold)
          u1
          u0
        )
      )
    )
  )
)

;; Get total beneficiaries
(define-read-only (get-total-beneficiaries)
  (ok (var-get total-beneficiaries))
)

;; Get total payouts distributed
(define-read-only (get-total-payouts)
  (ok (var-get total-payouts-distributed))
)

;; Get total amount distributed
(define-read-only (get-total-amount-distributed)
  (ok (var-get total-amount-distributed))
)

;; private functions

