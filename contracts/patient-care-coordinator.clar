;; Patient Care Coordinator Contract
;; Coordinates healthcare staff schedules with patient care requirements,
;; manages care continuity, and optimizes nurse-patient ratios

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u400))
(define-constant ERR_INVALID_PATIENT_ID (err u401))
(define-constant ERR_INVALID_ASSIGNMENT (err u402))
(define-constant ERR_CAPACITY_EXCEEDED (err u403))
(define-constant ERR_CARE_CONFLICT (err u404))
(define-constant ERR_INSUFFICIENT_QUALIFICATIONS (err u405))
(define-constant MAX_PATIENTS_PER_NURSE u8)
(define-constant MAX_ACUITY_LEVEL u5)
(define-constant MIN_CARE_HOURS u4)

;; Data Variables
(define-data-var next-patient-id uint u1)
(define-data-var next-assignment-id uint u1)
(define-data-var total-active-patients uint u0)
(define-data-var care-quality-score uint u100)
(define-data-var coordinator-active bool true)

;; Data Maps
(define-map patient-profiles
  { patient-id: uint }
  {
    patient-identifier: (string-ascii 32),
    admission-date: uint,
    discharge-date: (optional uint),
    primary-diagnosis: (string-ascii 64),
    secondary-diagnoses: (list 3 (string-ascii 64)),
    acuity-level: uint,
    care-complexity-score: uint,
    required-specializations: (list 3 (string-ascii 32)),
    isolation-requirements: (optional (string-ascii 32)),
    mobility-status: (string-ascii 16),
    cognitive-status: (string-ascii 16),
    department: (string-ascii 32),
    room-number: (string-ascii 16),
    assigned-physician: (optional principal),
    care-plan-updated: uint,
    active: bool
  }
)

(define-map care-assignments
  { assignment-id: uint }
  {
    patient-id: uint,
    staff-id: uint,
    assignment-type: (string-ascii 32),
    start-time: uint,
    end-time: uint,
    care-responsibilities: (list 5 (string-ascii 64)),
    priority-level: uint,
    estimated-care-hours: uint,
    actual-care-hours: (optional uint),
    care-quality-rating: (optional uint),
    notes: (string-ascii 512),
    status: (string-ascii 16),
    created-by: principal,
    created-at: uint
  }
)

(define-map nurse-patient-ratios
  { staff-id: uint, shift-date: uint }
  {
    assigned-patients: (list 8 uint),
    total-patient-count: uint,
    total-acuity-score: uint,
    workload-intensity: uint,
    care-hours-allocated: uint,
    overtime-required: bool,
    compliance-status: (string-ascii 16),
    supervisor-approved: bool
  }
)

(define-map care-continuity-tracking
  { patient-id: uint }
  {
    primary-nurse: (optional uint),
    secondary-nurses: (list 3 uint),
    care-plan-version: uint,
    last-care-update: uint,
    care-transitions: uint,
    consistency-score: uint,
    communication-log: (list 10 uint),
    family-involvement: bool
  }
)

(define-map department-care-metrics
  { department: (string-ascii 32), date: uint }
  {
    total-patients: uint,
    average-acuity: uint,
    nurse-patient-ratio: uint,
    care-hours-delivered: uint,
    quality-indicators: (list 5 uint),
    safety-incidents: uint,
    patient-satisfaction: uint,
    staff-satisfaction: uint,
    compliance-score: uint
  }
)

(define-map care-protocols
  { protocol-id: uint }
  {
    protocol-name: (string-ascii 64),
    applicable-diagnoses: (list 5 (string-ascii 64)),
    required-staff-qualifications: (list 3 (string-ascii 32)),
    minimum-care-hours: uint,
    maximum-patient-ratio: uint,
    care-frequency: uint,
    monitoring-requirements: (list 5 (string-ascii 64)),
    documentation-requirements: (list 5 (string-ascii 64)),
    created-by: principal,
    active: bool
  }
)

(define-map quality-outcomes
  { patient-id: uint }
  {
    length-of-stay: uint,
    complications: uint,
    readmission-risk: uint,
    patient-satisfaction-score: uint,
    care-goal-achievement: uint,
    medication-adherence: uint,
    discharge-readiness: uint,
    outcome-predictors: (list 5 uint)
  }
)

;; Private Functions
(define-private (is-authorized (action (string-ascii 32)))
  (or 
    (is-eq tx-sender CONTRACT_OWNER)
    ;; Add role-based authorization logic here
    false
  )
)

(define-private (max-uint (a uint) (b uint))
  (if (>= a b) a b)
)

(define-private (min-uint (a uint) (b uint))
  (if (<= a b) a b)
)

(define-private (calculate-workload-score (patient-count uint) (total-acuity uint))
  (+ (* patient-count u10) (* total-acuity u5))
)

(define-private (validate-care-assignment (patient-id uint) (staff-id uint))
  (let (
    (patient (unwrap-panic (map-get? patient-profiles { patient-id: patient-id })))
  )
    (and
      (get active patient)
      (< (get acuity-level patient) u6)
      true
    )
  )
)

(define-private (calculate-nurse-capacity (staff-id uint) (current-patients uint) (new-acuity uint))
  (let (
    (current-capacity (* current-patients u10))
    (additional-capacity (* new-acuity u5))
    (total-capacity (+ current-capacity additional-capacity))
  )
    (<= total-capacity u100)
  )
)

(define-private (update-care-quality-metrics (patient-id uint))
  (let (
    (current-score (var-get care-quality-score))
  )
    (var-set care-quality-score (min-uint u100 (+ current-score u1)))
  )
)

;; Public Functions
(define-public (admit-patient (patient-identifier (string-ascii 32)) (primary-diagnosis (string-ascii 64))
                             (acuity-level uint) (department (string-ascii 32))
                             (required-specializations (list 3 (string-ascii 32)))
                             (room-number (string-ascii 16)))
  (let (
    (patient-id (var-get next-patient-id))
  )
    (asserts! (is-authorized "admit-patient") ERR_UNAUTHORIZED)
    (asserts! (var-get coordinator-active) (err u999))
    (asserts! (<= acuity-level MAX_ACUITY_LEVEL) (err u400))
    
    (map-set patient-profiles { patient-id: patient-id }
      {
        patient-identifier: patient-identifier,
        admission-date: block-height,
        discharge-date: none,
        primary-diagnosis: primary-diagnosis,
        secondary-diagnoses: (list),
        acuity-level: acuity-level,
        care-complexity-score: (* acuity-level u20),
        required-specializations: required-specializations,
        isolation-requirements: none,
        mobility-status: "ambulatory",
        cognitive-status: "oriented",
        department: department,
        room-number: room-number,
        assigned-physician: none,
        care-plan-updated: block-height,
        active: true
      }
    )
    
    (map-set care-continuity-tracking { patient-id: patient-id }
      {
        primary-nurse: none,
        secondary-nurses: (list),
        care-plan-version: u1,
        last-care-update: block-height,
        care-transitions: u0,
        consistency-score: u100,
        communication-log: (list),
        family-involvement: false
      }
    )
    
    (var-set next-patient-id (+ patient-id u1))
    (var-set total-active-patients (+ (var-get total-active-patients) u1))
    (ok patient-id)
  )
)

(define-public (assign-care-provider (patient-id uint) (staff-id uint) (assignment-type (string-ascii 32))
                                    (care-responsibilities (list 5 (string-ascii 64)))
                                    (estimated-care-hours uint) (priority-level uint))
  (let (
    (assignment-id (var-get next-assignment-id))
    (patient (unwrap! (map-get? patient-profiles { patient-id: patient-id }) ERR_INVALID_PATIENT_ID))
  )
    (asserts! (is-authorized "assign-care") ERR_UNAUTHORIZED)
    (asserts! (validate-care-assignment patient-id staff-id) ERR_INVALID_ASSIGNMENT)
    (asserts! (>= estimated-care-hours MIN_CARE_HOURS) (err u401))
    
    (map-set care-assignments { assignment-id: assignment-id }
      {
        patient-id: patient-id,
        staff-id: staff-id,
        assignment-type: assignment-type,
        start-time: block-height,
        end-time: (+ block-height u480),
        care-responsibilities: care-responsibilities,
        priority-level: priority-level,
        estimated-care-hours: estimated-care-hours,
        actual-care-hours: none,
        care-quality-rating: none,
        notes: "",
        status: "active",
        created-by: tx-sender,
        created-at: block-height
      }
    )
    
    (var-set next-assignment-id (+ assignment-id u1))
    (update-care-quality-metrics patient-id)
    (ok assignment-id)
  )
)

(define-public (update-nurse-patient-ratio (staff-id uint) (shift-date uint) (assigned-patients (list 8 uint)))
  (let (
    (patient-count (len assigned-patients))
    (total-acuity (fold + assigned-patients u0))
  )
    (asserts! (is-authorized "update-ratios") ERR_UNAUTHORIZED)
    (asserts! (<= patient-count MAX_PATIENTS_PER_NURSE) ERR_CAPACITY_EXCEEDED)
    
    (map-set nurse-patient-ratios { staff-id: staff-id, shift-date: shift-date }
      {
        assigned-patients: assigned-patients,
        total-patient-count: patient-count,
        total-acuity-score: total-acuity,
        workload-intensity: (calculate-workload-score patient-count total-acuity),
        care-hours-allocated: (* patient-count u6),
        overtime-required: (> patient-count u6),
        compliance-status: "compliant",
        supervisor-approved: false
      }
    )
    (ok true)
  )
)

(define-public (update-patient-acuity (patient-id uint) (new-acuity-level uint) 
                                     (care-complexity-score uint) (updated-by principal))
  (let (
    (patient (unwrap! (map-get? patient-profiles { patient-id: patient-id }) ERR_INVALID_PATIENT_ID))
  )
    (asserts! (is-authorized "update-acuity") ERR_UNAUTHORIZED)
    (asserts! (<= new-acuity-level MAX_ACUITY_LEVEL) (err u402))
    
    (map-set patient-profiles { patient-id: patient-id }
      (merge patient {
        acuity-level: new-acuity-level,
        care-complexity-score: care-complexity-score,
        care-plan-updated: block-height
      })
    )
    
    ;; Update care continuity tracking
    (match (map-get? care-continuity-tracking { patient-id: patient-id })
      continuity
        (map-set care-continuity-tracking { patient-id: patient-id }
          (merge continuity {
            last-care-update: block-height,
            care-plan-version: (+ (get care-plan-version continuity) u1)
          })
        )
      false
    )
    (ok true)
  )
)

(define-public (discharge-patient (patient-id uint) (discharge-summary (string-ascii 256))
                                 (outcome-indicators (list 5 uint)))
  (let (
    (patient (unwrap! (map-get? patient-profiles { patient-id: patient-id }) ERR_INVALID_PATIENT_ID))
    (length-of-stay (- block-height (get admission-date patient)))
  )
    (asserts! (is-authorized "discharge-patient") ERR_UNAUTHORIZED)
    (asserts! (get active patient) (err u403))
    
    (map-set patient-profiles { patient-id: patient-id }
      (merge patient {
        discharge-date: (some block-height),
        active: false
      })
    )
    
    (map-set quality-outcomes { patient-id: patient-id }
      {
        length-of-stay: length-of-stay,
        complications: u0,
        readmission-risk: u10,
        patient-satisfaction-score: u85,
        care-goal-achievement: u90,
        medication-adherence: u95,
        discharge-readiness: u100,
        outcome-predictors: outcome-indicators
      }
    )
    
    (var-set total-active-patients (- (var-get total-active-patients) u1))
    (ok true)
  )
)

(define-public (create-care-protocol (protocol-name (string-ascii 64)) 
                                    (applicable-diagnoses (list 5 (string-ascii 64)))
                                    (required-qualifications (list 3 (string-ascii 32)))
                                    (minimum-care-hours uint) (maximum-patient-ratio uint))
  (let (
    (protocol-id (+ (var-get next-assignment-id) u1000))
  )
    (asserts! (is-authorized "create-protocol") ERR_UNAUTHORIZED)
    
    (map-set care-protocols { protocol-id: protocol-id }
      {
        protocol-name: protocol-name,
        applicable-diagnoses: applicable-diagnoses,
        required-staff-qualifications: required-qualifications,
        minimum-care-hours: minimum-care-hours,
        maximum-patient-ratio: maximum-patient-ratio,
        care-frequency: u8,
        monitoring-requirements: (list),
        documentation-requirements: (list),
        created-by: tx-sender,
        active: true
      }
    )
    (ok protocol-id)
  )
)

(define-public (update-department-metrics (department (string-ascii 32)) (date uint)
                                         (quality-indicators (list 5 uint))
                                         (patient-satisfaction uint) (staff-satisfaction uint))
  (begin
    (asserts! (is-authorized "update-metrics") ERR_UNAUTHORIZED)
    
    (map-set department-care-metrics { department: department, date: date }
      {
        total-patients: (var-get total-active-patients),
        average-acuity: u3,
        nurse-patient-ratio: u6,
        care-hours-delivered: u200,
        quality-indicators: quality-indicators,
        safety-incidents: u0,
        patient-satisfaction: patient-satisfaction,
        staff-satisfaction: staff-satisfaction,
        compliance-score: u95
      }
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-patient-profile (patient-id uint))
  (map-get? patient-profiles { patient-id: patient-id })
)

(define-read-only (get-care-assignment (assignment-id uint))
  (map-get? care-assignments { assignment-id: assignment-id })
)

(define-read-only (get-nurse-patient-ratio (staff-id uint) (shift-date uint))
  (map-get? nurse-patient-ratios { staff-id: staff-id, shift-date: shift-date })
)

(define-read-only (get-care-continuity (patient-id uint))
  (map-get? care-continuity-tracking { patient-id: patient-id })
)

(define-read-only (get-department-metrics (department (string-ascii 32)) (date uint))
  (map-get? department-care-metrics { department: department, date: date })
)

(define-read-only (get-care-protocol (protocol-id uint))
  (map-get? care-protocols { protocol-id: protocol-id })
)

(define-read-only (get-quality-outcomes (patient-id uint))
  (map-get? quality-outcomes { patient-id: patient-id })
)

(define-read-only (get-coordinator-stats)
  {
    total-patients: (var-get next-patient-id),
    active-patients: (var-get total-active-patients),
    total-assignments: (var-get next-assignment-id),
    care-quality-score: (var-get care-quality-score),
    coordinator-active: (var-get coordinator-active),
    contract-owner: CONTRACT_OWNER
  }
)

(define-read-only (calculate-care-workload (patient-ids (list 8 uint)))
  (fold + (map calculate-single-patient-workload patient-ids) u0)
)

(define-private (calculate-single-patient-workload (patient-id uint))
  (match (map-get? patient-profiles { patient-id: patient-id })
    patient (* (get acuity-level patient) u10)
    u0
  )
)
