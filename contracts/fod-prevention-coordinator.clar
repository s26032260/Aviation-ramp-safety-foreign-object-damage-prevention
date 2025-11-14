;; title: fod-prevention-coordinator
;; version: 1.0.0
;; summary: Airport operations platform conducting FOD walks, removing debris, and preventing aircraft engine damage
;; description: Conduct FOD inspections, remove debris, train personnel, track findings, and prevent aircraft damage

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-not-removed (err u105))

;; Severity levels
(define-constant severity-low u1)
(define-constant severity-medium u2)
(define-constant severity-high u3)
(define-constant severity-critical u4)

;; Data Variables
(define-data-var inspection-counter uint u0)
(define-data-var finding-counter uint u0)
(define-data-var inspector-counter uint u0)
(define-data-var training-counter uint u0)
(define-data-var contract-admin principal contract-owner)

;; Data Maps

;; Inspector profiles
(define-map inspectors
  { inspector: principal }
  {
    inspector-id: uint,
    name: (string-ascii 100),
    employee-id: (string-ascii 50),
    total-inspections: uint,
    total-findings: uint,
    training-current: bool,
    last-training-date: uint,
    registered-at: uint
  }
)

;; FOD walk inspections
(define-map inspections
  { inspection-id: uint }
  {
    inspector: principal,
    zone: (string-ascii 100),
    inspection-date: uint,
    weather-conditions: (string-ascii 100),
    findings-count: uint,
    duration-minutes: uint,
    notes: (string-ascii 256),
    completed: bool
  }
)

;; FOD findings (debris discoveries)
(define-map findings
  { finding-id: uint }
  {
    inspection-id: uint,
    inspector: principal,
    debris-type: (string-ascii 100),
    location: (string-ascii 200),
    severity: uint,
    size-description: (string-ascii 100),
    discovered-at: uint,
    removed: bool,
    removal-verified-at: uint,
    removed-by: (optional principal)
  }
)

;; Training records
(define-map training-records
  { training-id: uint }
  {
    inspector: principal,
    training-type: (string-ascii 100),
    completion-date: uint,
    instructor: (string-ascii 100),
    score: uint,
    certification-valid-until: uint
  }
)

;; Zone risk assessments
(define-map zone-risks
  { zone: (string-ascii 100) }
  {
    total-findings: uint,
    critical-findings: uint,
    last-inspection: uint,
    risk-level: uint
  }
)

;; Inspector authorization
(define-map authorized-inspectors
  { inspector: principal }
  { authorized: bool }
)

;; Public Functions

;; Register a new inspector
(define-public (register-inspector (name (string-ascii 100)) (employee-id (string-ascii 50)))
  (let
    (
      (inspector-id (+ (var-get inspector-counter) u1))
      (inspector tx-sender)
    )
    (asserts! (is-none (map-get? inspectors { inspector: inspector })) err-already-exists)
    (map-set inspectors
      { inspector: inspector }
      {
        inspector-id: inspector-id,
        name: name,
        employee-id: employee-id,
        total-inspections: u0,
        total-findings: u0,
        training-current: false,
        last-training-date: u0,
        registered-at: block-height
      }
    )
    (map-set authorized-inspectors { inspector: inspector } { authorized: true })
    (var-set inspector-counter inspector-id)
    (ok inspector-id)
  )
)

;; Record a completed FOD walk inspection
(define-public (record-inspection
    (zone (string-ascii 100))
    (weather-conditions (string-ascii 100))
    (duration-minutes uint)
    (notes (string-ascii 256))
  )
  (let
    (
      (inspection-id (+ (var-get inspection-counter) u1))
      (inspector tx-sender)
      (inspector-data (unwrap! (map-get? inspectors { inspector: inspector }) err-not-found))
      (zone-data (default-to
        { total-findings: u0, critical-findings: u0, last-inspection: u0, risk-level: u0 }
        (map-get? zone-risks { zone: zone })
      ))
    )
    (asserts! (is-authorized inspector) err-unauthorized)
    (map-set inspections
      { inspection-id: inspection-id }
      {
        inspector: inspector,
        zone: zone,
        inspection-date: block-height,
        weather-conditions: weather-conditions,
        findings-count: u0,
        duration-minutes: duration-minutes,
        notes: notes,
        completed: true
      }
    )
    (map-set inspectors
      { inspector: inspector }
      (merge inspector-data {
        total-inspections: (+ (get total-inspections inspector-data) u1)
      })
    )
    (map-set zone-risks
      { zone: zone }
      (merge zone-data { last-inspection: block-height })
    )
    (var-set inspection-counter inspection-id)
    (ok inspection-id)
  )
)

;; Log a FOD finding (debris discovery)
(define-public (log-finding
    (inspection-id uint)
    (debris-type (string-ascii 100))
    (location (string-ascii 200))
    (severity uint)
    (size-description (string-ascii 100))
  )
  (let
    (
      (finding-id (+ (var-get finding-counter) u1))
      (inspector tx-sender)
      (inspector-data (unwrap! (map-get? inspectors { inspector: inspector }) err-not-found))
      (inspection-data (unwrap! (map-get? inspections { inspection-id: inspection-id }) err-not-found))
      (zone (get zone inspection-data))
      (zone-data (unwrap! (map-get? zone-risks { zone: zone }) err-not-found))
    )
    (asserts! (is-authorized inspector) err-unauthorized)
    (asserts! (is-eq (get inspector inspection-data) inspector) err-unauthorized)
    (asserts! (<= severity severity-critical) err-invalid-input)
    (map-set findings
      { finding-id: finding-id }
      {
        inspection-id: inspection-id,
        inspector: inspector,
        debris-type: debris-type,
        location: location,
        severity: severity,
        size-description: size-description,
        discovered-at: block-height,
        removed: false,
        removal-verified-at: u0,
        removed-by: none
      }
    )
    (map-set inspections
      { inspection-id: inspection-id }
      (merge inspection-data {
        findings-count: (+ (get findings-count inspection-data) u1)
      })
    )
    (map-set inspectors
      { inspector: inspector }
      (merge inspector-data {
        total-findings: (+ (get total-findings inspector-data) u1)
      })
    )
    (map-set zone-risks
      { zone: zone }
      (merge zone-data {
        total-findings: (+ (get total-findings zone-data) u1),
        critical-findings: (if (>= severity severity-high)
          (+ (get critical-findings zone-data) u1)
          (get critical-findings zone-data)
        )
      })
    )
    (var-set finding-counter finding-id)
    (ok finding-id)
  )
)

;; Verify debris removal
(define-public (verify-removal (finding-id uint))
  (let
    (
      (remover tx-sender)
      (finding-data (unwrap! (map-get? findings { finding-id: finding-id }) err-not-found))
    )
    (asserts! (is-authorized remover) err-unauthorized)
    (asserts! (not (get removed finding-data)) err-already-exists)
    (map-set findings
      { finding-id: finding-id }
      (merge finding-data {
        removed: true,
        removal-verified-at: block-height,
        removed-by: (some remover)
      })
    )
    (ok true)
  )
)

;; Complete FOD awareness training
(define-public (complete-training
    (training-type (string-ascii 100))
    (instructor (string-ascii 100))
    (score uint)
    (valid-months uint)
  )
  (let
    (
      (training-id (+ (var-get training-counter) u1))
      (inspector tx-sender)
      (inspector-data (unwrap! (map-get? inspectors { inspector: inspector }) err-not-found))
      (valid-until (+ block-height (* valid-months u4320))) ;; Approximate blocks per month
    )
    (asserts! (is-authorized inspector) err-unauthorized)
    (asserts! (<= score u100) err-invalid-input)
    (map-set training-records
      { training-id: training-id }
      {
        inspector: inspector,
        training-type: training-type,
        completion-date: block-height,
        instructor: instructor,
        score: score,
        certification-valid-until: valid-until
      }
    )
    (map-set inspectors
      { inspector: inspector }
      (merge inspector-data {
        training-current: true,
        last-training-date: block-height
      })
    )
    (var-set training-counter training-id)
    (ok training-id)
  )
)

;; Update zone risk level (admin only)
(define-public (update-zone-risk (zone (string-ascii 100)) (risk-level uint))
  (let
    (
      (zone-data (default-to
        { total-findings: u0, critical-findings: u0, last-inspection: u0, risk-level: u0 }
        (map-get? zone-risks { zone: zone })
      ))
    )
    (asserts! (is-eq tx-sender (var-get contract-admin)) err-owner-only)
    (asserts! (<= risk-level severity-critical) err-invalid-input)
    (map-set zone-risks
      { zone: zone }
      (merge zone-data { risk-level: risk-level })
    )
    (ok true)
  )
)

;; Update contract admin
(define-public (update-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) err-owner-only)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Read-Only Functions

;; Get inspector profile
(define-read-only (get-inspector (inspector principal))
  (map-get? inspectors { inspector: inspector })
)

;; Get inspection record
(define-read-only (get-inspection (inspection-id uint))
  (map-get? inspections { inspection-id: inspection-id })
)

;; Get finding details
(define-read-only (get-finding (finding-id uint))
  (map-get? findings { finding-id: finding-id })
)

;; Get training record
(define-read-only (get-training (training-id uint))
  (map-get? training-records { training-id: training-id })
)

;; Get zone risk assessment
(define-read-only (get-zone-risk (zone (string-ascii 100)))
  (map-get? zone-risks { zone: zone })
)

;; Calculate inspector effectiveness (findings per inspection)
(define-read-only (get-inspector-effectiveness (inspector principal))
  (match (map-get? inspectors { inspector: inspector })
    inspector-data
      (let
        (
          (total-inspections-count (get total-inspections inspector-data))
          (total-findings-count (get total-findings inspector-data))
        )
        (if (is-eq total-inspections-count u0)
          (ok u0)
          (ok (/ (* total-findings-count u100) total-inspections-count))
        )
      )
    err-not-found
  )
)

;; Check if finding is pending removal
(define-read-only (is-pending-removal (finding-id uint))
  (match (map-get? findings { finding-id: finding-id })
    finding-data (ok (not (get removed finding-data)))
    err-not-found
  )
)

;; Get total inspection count
(define-read-only (get-total-inspections)
  (ok (var-get inspection-counter))
)

;; Get total findings count
(define-read-only (get-total-findings)
  (ok (var-get finding-counter))
)

;; Get total inspectors count
(define-read-only (get-total-inspectors)
  (ok (var-get inspector-counter))
)

;; Get contract admin
(define-read-only (get-contract-admin)
  (ok (var-get contract-admin))
)

;; Private Functions

;; Check if inspector is authorized
(define-private (is-authorized (inspector principal))
  (default-to false (get authorized (map-get? authorized-inspectors { inspector: inspector })))
)
