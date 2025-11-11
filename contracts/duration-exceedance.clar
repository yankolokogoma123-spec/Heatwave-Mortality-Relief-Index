;; title: duration-exceedance
;; version: 1.0.0
;; summary: Heat threshold monitoring and hourly exceedance tracking
;; description: Counts hourly exceedances vs city-specific thresholds and tracks cumulative heat stress-hours

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-city-not-found (err u201))
(define-constant err-invalid-threshold (err u202))
(define-constant err-period-not-found (err u203))
(define-constant err-invalid-temperature (err u204))
(define-constant err-period-already-exists (err u205))
(define-constant err-unauthorized (err u206))
(define-constant err-period-not-active (err u207))

;; Default thresholds (in Celsius * 10)
(define-constant default-critical-threshold 320) ;; 32C WBGT
(define-constant default-warning-threshold 280)  ;; 28C WBGT

;; data vars
(define-data-var total-cities uint u0)
(define-data-var total-periods uint u0)
(define-data-var monitoring-enabled bool true)

;; data maps

;; City-specific threshold configuration
(define-map city-thresholds
  { city-id: (string-ascii 32) }
  {
    critical-threshold: int,
    warning-threshold: int,
    location: (string-ascii 64),
    population: uint,
    active: bool,
    registered-at: uint
  }
)

;; Monitoring periods (e.g., summer seasons)
(define-map monitoring-periods
  { period-id: uint }
  {
    city-id: (string-ascii 32),
    start-timestamp: uint,
    end-timestamp: uint,
    active: bool,
    season: (string-ascii 16)
  }
)

;; Hourly exceedance records
(define-map hourly-exceedances
  { period-id: uint, hour-timestamp: uint }
  {
    temperature: int,
    threshold-exceeded: bool,
    exceedance-amount: int,
    recorded-at: uint
  }
)

;; Cumulative heat stress-hours per period
(define-map period-cumulative
  { period-id: uint }
  {
    total-exceedance-hours: uint,
    cumulative-stress-hours: int,
    max-temperature: int,
    critical-breaches: uint,
    warning-breaches: uint,
    last-updated: uint
  }
)

;; Daily summaries
(define-map daily-summaries
  { period-id: uint, day-timestamp: uint }
  {
    exceedance-hours: uint,
    avg-temperature: int,
    max-temperature: int,
    stress-hours-accumulated: int
  }
)

;; Authorized reporters
(define-map authorized-reporters principal bool)

;; public functions

;; Register a new city with custom thresholds
(define-public (register-city
  (city-id (string-ascii 32))
  (critical-threshold int)
  (warning-threshold int)
  (location (string-ascii 64))
  (population uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> critical-threshold warning-threshold) err-invalid-threshold)
    (asserts! (is-none (map-get? city-thresholds { city-id: city-id })) (err u208))
    (map-set city-thresholds
      { city-id: city-id }
      {
        critical-threshold: critical-threshold,
        warning-threshold: warning-threshold,
        location: location,
        population: population,
        active: true,
        registered-at: stacks-block-height
      }
    )
    (var-set total-cities (+ (var-get total-cities) u1))
    (ok true)
  )
)

;; Create new monitoring period
(define-public (create-monitoring-period
  (city-id (string-ascii 32))
  (start-timestamp uint)
  (end-timestamp uint)
  (season (string-ascii 16)))
  (let
    (
      (period-id (+ (var-get total-periods) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? city-thresholds { city-id: city-id })) err-city-not-found)
    (asserts! (< start-timestamp end-timestamp) (err u209))
    
    (map-set monitoring-periods
      { period-id: period-id }
      {
        city-id: city-id,
        start-timestamp: start-timestamp,
        end-timestamp: end-timestamp,
        active: true,
        season: season
      }
    )
    
    ;; Initialize cumulative tracking
    (map-set period-cumulative
      { period-id: period-id }
      {
        total-exceedance-hours: u0,
        cumulative-stress-hours: 0,
        max-temperature: 0,
        critical-breaches: u0,
        warning-breaches: u0,
        last-updated: stacks-block-height
      }
    )
    
    (var-set total-periods period-id)
    (ok period-id)
  )
)

;; Authorize a reporter
(define-public (authorize-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-reporters reporter true))
  )
)

;; Record hourly temperature and check for exceedance
(define-public (record-hourly-temperature
  (period-id uint)
  (hour-timestamp uint)
  (temperature int))
  (let
    (
      (period (unwrap! (map-get? monitoring-periods { period-id: period-id }) err-period-not-found))
      (city-id (get city-id period))
      (thresholds (unwrap! (map-get? city-thresholds { city-id: city-id }) err-city-not-found))
      (critical-threshold (get critical-threshold thresholds))
      (exceeded (>= temperature critical-threshold))
      (exceedance-amt (if exceeded (- temperature critical-threshold) 0))
    )
    ;; Verify authorization
    (asserts! (or (is-eq tx-sender contract-owner) (default-to false (map-get? authorized-reporters tx-sender))) err-unauthorized)
    ;; Verify period is active
    (asserts! (get active period) err-period-not-active)
    ;; Verify timestamp is within period
    (asserts! (and (>= hour-timestamp (get start-timestamp period)) (<= hour-timestamp (get end-timestamp period))) (err u210))
    
    ;; Record hourly exceedance
    (map-set hourly-exceedances
      { period-id: period-id, hour-timestamp: hour-timestamp }
      {
        temperature: temperature,
        threshold-exceeded: exceeded,
        exceedance-amount: exceedance-amt,
        recorded-at: stacks-block-height
      }
    )
    
    ;; Update cumulative if exceeded
    (if exceeded
      (update-cumulative-stress period-id temperature exceedance-amt thresholds)
      true
    )
    
    ;; Update daily summary
    (update-daily-summary period-id hour-timestamp temperature exceeded)
    
    (ok exceeded)
  )
)

;; Close monitoring period
(define-public (close-period (period-id uint))
  (let
    (
      (period (unwrap! (map-get? monitoring-periods { period-id: period-id }) err-period-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set monitoring-periods
      { period-id: period-id }
      (merge period { active: false })
    ))
  )
)

;; Toggle monitoring system
(define-public (set-monitoring-enabled (enabled bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set monitoring-enabled enabled))
  )
)

;; read only functions

;; Get city thresholds
(define-read-only (get-city-thresholds (city-id (string-ascii 32)))
  (ok (map-get? city-thresholds { city-id: city-id }))
)

;; Get monitoring period
(define-read-only (get-period (period-id uint))
  (ok (map-get? monitoring-periods { period-id: period-id }))
)

;; Get cumulative stress for period
(define-read-only (get-cumulative-stress (period-id uint))
  (ok (map-get? period-cumulative { period-id: period-id }))
)

;; Get hourly exceedance
(define-read-only (get-hourly-exceedance (period-id uint) (hour-timestamp uint))
  (ok (map-get? hourly-exceedances { period-id: period-id, hour-timestamp: hour-timestamp }))
)

;; Get daily summary
(define-read-only (get-daily-summary (period-id uint) (day-timestamp uint))
  (ok (map-get? daily-summaries { period-id: period-id, day-timestamp: day-timestamp }))
)

;; Check if threshold is breached for period
(define-read-only (is-threshold-breached (period-id uint) (threshold-hours uint))
  (match (map-get? period-cumulative { period-id: period-id })
    cumulative (ok (>= (get total-exceedance-hours cumulative) threshold-hours))
    (ok false)
  )
)

;; Get total cities
(define-read-only (get-total-cities)
  (ok (var-get total-cities))
)

;; Get total periods
(define-read-only (get-total-periods)
  (ok (var-get total-periods))
)

;; Check if monitoring is enabled
(define-read-only (is-monitoring-enabled)
  (ok (var-get monitoring-enabled))
)

;; private functions

;; Update cumulative stress hours
(define-private (update-cumulative-stress (period-id uint) (temperature int) (exceedance-amt int) (thresholds (tuple (critical-threshold int) (warning-threshold int) (location (string-ascii 64)) (population uint) (active bool) (registered-at uint))))
  (let
    (
      (current (unwrap-panic (map-get? period-cumulative { period-id: period-id })))
      (is-critical (>= temperature (get critical-threshold thresholds)))
      (is-warning (and (>= temperature (get warning-threshold thresholds)) (< temperature (get critical-threshold thresholds))))
    )
    (map-set period-cumulative
      { period-id: period-id }
      {
        total-exceedance-hours: (+ (get total-exceedance-hours current) u1),
        cumulative-stress-hours: (+ (get cumulative-stress-hours current) exceedance-amt),
        max-temperature: (if (> temperature (get max-temperature current)) temperature (get max-temperature current)),
        critical-breaches: (if is-critical (+ (get critical-breaches current) u1) (get critical-breaches current)),
        warning-breaches: (if is-warning (+ (get warning-breaches current) u1) (get warning-breaches current)),
        last-updated: stacks-block-height
      }
    )
    true
  )
)

;; Update daily summary
(define-private (update-daily-summary (period-id uint) (hour-timestamp uint) (temperature int) (exceeded bool))
  (let
    (
      (day-timestamp (/ hour-timestamp u86400))
      (current (default-to
        { exceedance-hours: u0, avg-temperature: temperature, max-temperature: temperature, stress-hours-accumulated: 0 }
        (map-get? daily-summaries { period-id: period-id, day-timestamp: day-timestamp })
      ))
      (hours-count (if exceeded (+ (get exceedance-hours current) u1) (get exceedance-hours current)))
    )
    (map-set daily-summaries
      { period-id: period-id, day-timestamp: day-timestamp }
      {
        exceedance-hours: hours-count,
        avg-temperature: temperature,
        max-temperature: (if (> temperature (get max-temperature current)) temperature (get max-temperature current)),
        stress-hours-accumulated: (if exceeded (+ (get stress-hours-accumulated current) 1) (get stress-hours-accumulated current))
      }
    )
    true
  )
)

