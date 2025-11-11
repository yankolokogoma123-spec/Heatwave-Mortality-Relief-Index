;; title: met-oracle
;; version: 1.0.0
;; summary: Meteorological oracle for WBGT data ingestion and quality control
;; description: Oracle contract that ingests wet-bulb globe temperature (WBGT) from stations and ERA5 reanalysis with quality control

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized-source (err u101))
(define-constant err-invalid-temperature (err u102))
(define-constant err-invalid-timestamp (err u103))
(define-constant err-duplicate-reading (err u104))
(define-constant err-qc-failed (err u105))
(define-constant err-station-not-found (err u106))
(define-constant err-reading-not-found (err u107))

;; Temperature bounds (in Celsius * 10 for precision)
(define-constant min-valid-temp -100) ;; -10C
(define-constant max-valid-temp 600)  ;; 60C

;; Quality control flags
(define-constant qc-pass u0)
(define-constant qc-suspect u1)
(define-constant qc-fail u2)

;; data vars
(define-data-var reading-counter uint u0)
(define-data-var total-stations uint u0)

;; data maps
;; Authorized data sources
(define-map authorized-sources principal bool)

;; Station metadata
(define-map stations
  { station-id: (string-ascii 32) }
  {
    location: (string-ascii 64),
    latitude: int,
    longitude: int,
    elevation: uint,
    active: bool,
    registered-at: uint
  }
)

;; WBGT readings with quality control
(define-map wbgt-readings
  { reading-id: uint }
  {
    station-id: (string-ascii 32),
    temperature: int,
    timestamp: uint,
    source-type: (string-ascii 16),
    qc-flag: uint,
    submitter: principal,
    stacks-block-height: uint
  }
)

;; Index: station + timestamp to reading-id
(define-map reading-index
  { station-id: (string-ascii 32), timestamp: uint }
  uint
)

;; Hourly aggregated data
(define-map hourly-aggregates
  { station-id: (string-ascii 32), hour-timestamp: uint }
  {
    avg-temperature: int,
    max-temperature: int,
    min-temperature: int,
    reading-count: uint,
    qc-passed: uint
  }
)

;; public functions

;; Register a new weather station
(define-public (register-station
  (station-id (string-ascii 32))
  (location (string-ascii 64))
  (latitude int)
  (longitude int)
  (elevation uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? stations { station-id: station-id })) (err u108))
    (map-set stations
      { station-id: station-id }
      {
        location: location,
        latitude: latitude,
        longitude: longitude,
        elevation: elevation,
        active: true,
        registered-at: stacks-block-height
      }
    )
    (var-set total-stations (+ (var-get total-stations) u1))
    (ok true)
  )
)

;; Authorize a data source
(define-public (authorize-source (source principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-sources source true))
  )
)

;; Revoke data source authorization
(define-public (revoke-source (source principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-sources source))
  )
)

;; Submit WBGT reading
(define-public (submit-reading
  (station-id (string-ascii 32))
  (temperature int)
  (timestamp uint)
  (source-type (string-ascii 16)))
  (let
    (
      (reading-id (+ (var-get reading-counter) u1))
      (qc-result (quality-check temperature timestamp))
    )
    ;; Verify authorization
    (asserts! (default-to false (map-get? authorized-sources tx-sender)) err-unauthorized-source)
    ;; Verify station exists
    (asserts! (is-some (map-get? stations { station-id: station-id })) err-station-not-found)
    ;; Check for duplicate
    (asserts! (is-none (map-get? reading-index { station-id: station-id, timestamp: timestamp })) err-duplicate-reading)
    ;; Validate temperature range
    (asserts! (and (>= temperature min-valid-temp) (<= temperature max-valid-temp)) err-invalid-temperature)
    ;; QC check
    (asserts! (not (is-eq qc-result qc-fail)) err-qc-failed)
    
    ;; Store reading
    (map-set wbgt-readings
      { reading-id: reading-id }
      {
        station-id: station-id,
        temperature: temperature,
        timestamp: timestamp,
        source-type: source-type,
        qc-flag: qc-result,
        submitter: tx-sender,
        stacks-block-height: stacks-block-height
      }
    )
    
    ;; Update index
    (map-set reading-index { station-id: station-id, timestamp: timestamp } reading-id)
    
    ;; Update counter
    (var-set reading-counter reading-id)
    
    ;; Update hourly aggregate
    (update-hourly-aggregate station-id temperature timestamp qc-result)
    
    (ok reading-id)
  )
)

;; Deactivate station
(define-public (deactivate-station (station-id (string-ascii 32)))
  (let
    (
      (station-data (unwrap! (map-get? stations { station-id: station-id }) err-station-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set stations
      { station-id: station-id }
      (merge station-data { active: false })
    ))
  )
)

;; read only functions

;; Get reading by ID
(define-read-only (get-reading (reading-id uint))
  (ok (map-get? wbgt-readings { reading-id: reading-id }))
)

;; Get reading by station and timestamp
(define-read-only (get-reading-by-timestamp (station-id (string-ascii 32)) (timestamp uint))
  (match (map-get? reading-index { station-id: station-id, timestamp: timestamp })
    reading-id (ok (map-get? wbgt-readings { reading-id: reading-id }))
    (ok none)
  )
)

;; Get station info
(define-read-only (get-station (station-id (string-ascii 32)))
  (ok (map-get? stations { station-id: station-id }))
)

;; Get hourly aggregate
(define-read-only (get-hourly-aggregate (station-id (string-ascii 32)) (hour-timestamp uint))
  (ok (map-get? hourly-aggregates { station-id: station-id, hour-timestamp: hour-timestamp }))
)

;; Check if source is authorized
(define-read-only (is-authorized (source principal))
  (ok (default-to false (map-get? authorized-sources source)))
)

;; Get total readings count
(define-read-only (get-total-readings)
  (ok (var-get reading-counter))
)

;; Get total stations count
(define-read-only (get-total-stations)
  (ok (var-get total-stations))
)

;; private functions

;; Quality control check
(define-private (quality-check (temperature int) (timestamp uint))
  (if (or (< temperature min-valid-temp) (> temperature max-valid-temp))
    qc-fail
    (if (> temperature 500) ;; 50C suspicious threshold
      qc-suspect
      qc-pass
    )
  )
)

;; Update hourly aggregate statistics
(define-private (update-hourly-aggregate (station-id (string-ascii 32)) (temperature int) (timestamp uint) (qc-flag uint))
  (let
    (
      (hour-timestamp (/ timestamp u3600))
      (current-agg (default-to
        { avg-temperature: temperature, max-temperature: temperature, min-temperature: temperature, reading-count: u0, qc-passed: u0 }
        (map-get? hourly-aggregates { station-id: station-id, hour-timestamp: hour-timestamp })
      ))
      (new-count (+ (get reading-count current-agg) u1))
      (qc-increment (if (is-eq qc-flag qc-pass) u1 u0))
    )
    (map-set hourly-aggregates
      { station-id: station-id, hour-timestamp: hour-timestamp }
      {
        avg-temperature: (/ (+ (* (get avg-temperature current-agg) (to-int (get reading-count current-agg))) temperature) (to-int new-count)),
        max-temperature: (if (> temperature (get max-temperature current-agg)) temperature (get max-temperature current-agg)),
        min-temperature: (if (< temperature (get min-temperature current-agg)) temperature (get min-temperature current-agg)),
        reading-count: new-count,
        qc-passed: (+ (get qc-passed current-agg) qc-increment)
      }
    )
    true
  )
)

