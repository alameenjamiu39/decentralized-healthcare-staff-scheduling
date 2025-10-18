;; Staff Scheduling Optimizer Contract
;; Optimizes healthcare staff scheduling and shift assignments,
;; balances coverage requirements, and manages overtime costs

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_INVALID_STAFF_ID (err u301))
(define-constant ERR_INVALID_SHIFT (err u302))
(define-constant ERR_SCHEDULE_CONFLICT (err u303))
(define-constant ERR_INSUFFICIENT_COVERAGE (err u304))
(define-constant ERR_OVERTIME_EXCEEDED (err u305))
(define-constant MAX_HOURS_PER_WEEK u60)
(define-constant MIN_STAFF_PER_SHIFT u2)
(define-constant MAX_CONSECUTIVE_SHIFTS u3)

;; Data Variables
(define-data-var next-staff-id uint u1)
(define-data-var next-shift-id uint u1)
(define-data-var next-schedule-id uint u1)
(define-data-var total-schedules uint u0)
(define-data-var system-active bool true)

;; Data Maps
(define-map staff-profiles
  { staff-id: uint }
  {
    name: (string-ascii 64),
    role: (string-ascii 32),
    department: (string-ascii 32),
    specializations: (list 5 (string-ascii 32)),
    certification-level: uint,
    base-hourly-rate: uint,
    max-hours-per-week: uint,
    preferred-shifts: (list 10 uint),
    availability-score: uint,
    performance-rating: uint,
    hire-date: uint,
    active: bool
  }
)

(define-map shift-templates
  { shift-id: uint }
  {
    shift-name: (string-ascii 32),
    department: (string-ascii 32),
    start-time: uint,
    end-time: uint,
    required-staff-count: uint,
    required-roles: (list 5 (string-ascii 32)),
    shift-type: (string-ascii 16),
    priority-level: uint,
    base-pay-rate: uint,
    overtime-multiplier: uint,
    created-by: principal,
    active: bool
  }
)

(define-map weekly-schedules
  { schedule-id: uint }
  {
    week-start-date: uint,
    department: (string-ascii 32),
    total-shifts: uint,
    total-hours: uint,
    coverage-percentage: uint,
    overtime-hours: uint,
    cost-estimate: uint,
    created-by: principal,
    created-at: uint,
    status: (string-ascii 16),
    approved-by: (optional principal)
  }
)

(define-map shift-assignments
  { schedule-id: uint, shift-id: uint, staff-id: uint }
  {
    assignment-date: uint,
    shift-start: uint,
    shift-end: uint,
    hourly-rate: uint,
    is-overtime: bool,
    assignment-type: (string-ascii 16),
    notes: (string-ascii 256),
    confirmed: bool,
    completed: bool
  }
)

(define-map department-requirements
  { department: (string-ascii 32) }
  {
    min-staff-per-shift: uint,
    max-overtime-ratio: uint,
    required-certifications: (list 5 (string-ascii 32)),
    budget-per-week: uint,
    priority-score: uint,
    compliance-requirements: (list 5 (string-ascii 64))
  }
)

(define-map staff-availability
  { staff-id: uint, date: uint }
  {
    available-start: uint,
    available-end: uint,
    preferred: bool,
    unavailable-reason: (optional (string-ascii 128)),
    overtime-eligible: bool,
    requested-off: bool
  }
)

(define-map scheduling-metrics
  { period: uint }
  {
    total-shifts-scheduled: uint,
    fill-rate: uint,
    overtime-percentage: uint,
    average-cost-per-shift: uint,
    staff-satisfaction-score: uint,
    coverage-quality-score: uint,
    compliance-score: uint,
    last-updated: uint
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

(define-private (calculate-overtime-cost (base-rate uint) (overtime-hours uint) (multiplier uint))
  (/ (* base-rate overtime-hours multiplier) u100)
)

(define-private (validate-shift-assignment (staff-id uint) (shift-id uint) (date uint))
  (let (
    (staff (unwrap-panic (map-get? staff-profiles { staff-id: staff-id })))
    (shift (unwrap-panic (map-get? shift-templates { shift-id: shift-id })))
  )
    (and
      (get active staff)
      (get active shift)
      ;; Add more validation logic
      true
    )
  )
)

(define-private (calculate-coverage-score (required-staff uint) (assigned-staff uint))
  (if (> required-staff u0)
    (min-uint u100 (/ (* assigned-staff u100) required-staff))
    u0
  )
)

(define-private (update-scheduling-metrics (period uint))
  (let (
    (current-metrics (default-to 
      { total-shifts-scheduled: u0, fill-rate: u0, overtime-percentage: u0,
        average-cost-per-shift: u0, staff-satisfaction-score: u0,
        coverage-quality-score: u0, compliance-score: u0, last-updated: block-height }
      (map-get? scheduling-metrics { period: period })
    ))
  )
    (map-set scheduling-metrics { period: period }
      (merge current-metrics { last-updated: block-height })
    )
  )
)

;; Public Functions
(define-public (add-staff-member (name (string-ascii 64)) (role (string-ascii 32)) 
                               (department (string-ascii 32)) (specializations (list 5 (string-ascii 32)))
                               (certification-level uint) (base-hourly-rate uint) 
                               (max-hours-per-week uint))
  (let (
    (staff-id (var-get next-staff-id))
  )
    (asserts! (is-authorized "add-staff") ERR_UNAUTHORIZED)
    (asserts! (var-get system-active) (err u999))
    (asserts! (<= max-hours-per-week MAX_HOURS_PER_WEEK) (err u400))
    
    (map-set staff-profiles { staff-id: staff-id }
      {
        name: name,
        role: role,
        department: department,
        specializations: specializations,
        certification-level: certification-level,
        base-hourly-rate: base-hourly-rate,
        max-hours-per-week: max-hours-per-week,
        preferred-shifts: (list),
        availability-score: u100,
        performance-rating: u100,
        hire-date: block-height,
        active: true
      }
    )
    (var-set next-staff-id (+ staff-id u1))
    (ok staff-id)
  )
)

(define-public (create-shift-template (shift-name (string-ascii 32)) (department (string-ascii 32))
                                     (start-time uint) (end-time uint) (required-staff-count uint)
                                     (required-roles (list 5 (string-ascii 32))) (shift-type (string-ascii 16))
                                     (priority-level uint) (base-pay-rate uint))
  (let (
    (shift-id (var-get next-shift-id))
  )
    (asserts! (is-authorized "create-shift") ERR_UNAUTHORIZED)
    (asserts! (< start-time end-time) ERR_INVALID_SHIFT)
    (asserts! (>= required-staff-count MIN_STAFF_PER_SHIFT) ERR_INSUFFICIENT_COVERAGE)
    
    (map-set shift-templates { shift-id: shift-id }
      {
        shift-name: shift-name,
        department: department,
        start-time: start-time,
        end-time: end-time,
        required-staff-count: required-staff-count,
        required-roles: required-roles,
        shift-type: shift-type,
        priority-level: priority-level,
        base-pay-rate: base-pay-rate,
        overtime-multiplier: u150,
        created-by: tx-sender,
        active: true
      }
    )
    (var-set next-shift-id (+ shift-id u1))
    (ok shift-id)
  )
)

(define-public (create-weekly-schedule (week-start-date uint) (department (string-ascii 32)))
  (let (
    (schedule-id (var-get next-schedule-id))
  )
    (asserts! (is-authorized "create-schedule") ERR_UNAUTHORIZED)
    
    (map-set weekly-schedules { schedule-id: schedule-id }
      {
        week-start-date: week-start-date,
        department: department,
        total-shifts: u0,
        total-hours: u0,
        coverage-percentage: u0,
        overtime-hours: u0,
        cost-estimate: u0,
        created-by: tx-sender,
        created-at: block-height,
        status: "draft",
        approved-by: none
      }
    )
    (var-set next-schedule-id (+ schedule-id u1))
    (var-set total-schedules (+ (var-get total-schedules) u1))
    (ok schedule-id)
  )
)

(define-public (assign-staff-to-shift (schedule-id uint) (shift-id uint) (staff-id uint)
                                     (assignment-date uint) (hourly-rate uint) 
                                     (assignment-type (string-ascii 16)))
  (let (
    (shift (unwrap! (map-get? shift-templates { shift-id: shift-id }) ERR_INVALID_SHIFT))
    (staff (unwrap! (map-get? staff-profiles { staff-id: staff-id }) ERR_INVALID_STAFF_ID))
  )
    (asserts! (is-authorized "assign-staff") ERR_UNAUTHORIZED)
    (asserts! (validate-shift-assignment staff-id shift-id assignment-date) ERR_SCHEDULE_CONFLICT)
    
    (map-set shift-assignments 
      { schedule-id: schedule-id, shift-id: shift-id, staff-id: staff-id }
      {
        assignment-date: assignment-date,
        shift-start: (get start-time shift),
        shift-end: (get end-time shift),
        hourly-rate: hourly-rate,
        is-overtime: false,
        assignment-type: assignment-type,
        notes: "",
        confirmed: false,
        completed: false
      }
    )
    (ok true)
  )
)

(define-public (set-staff-availability (staff-id uint) (date uint) (available-start uint) 
                                      (available-end uint) (preferred bool))
  (begin
    (asserts! (is-some (map-get? staff-profiles { staff-id: staff-id })) ERR_INVALID_STAFF_ID)
    (asserts! (< available-start available-end) (err u400))
    
    (map-set staff-availability { staff-id: staff-id, date: date }
      {
        available-start: available-start,
        available-end: available-end,
        preferred: preferred,
        unavailable-reason: none,
        overtime-eligible: true,
        requested-off: false
      }
    )
    (ok true)
  )
)

(define-public (approve-schedule (schedule-id uint))
  (let (
    (schedule (unwrap! (map-get? weekly-schedules { schedule-id: schedule-id }) (err u404)))
  )
    (asserts! (is-authorized "approve-schedule") ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status schedule) "draft") (err u401))
    
    (map-set weekly-schedules { schedule-id: schedule-id }
      (merge schedule {
        status: "approved",
        approved-by: (some tx-sender)
      })
    )
    (update-scheduling-metrics (get week-start-date schedule))
    (ok true)
  )
)

(define-public (set-department-requirements (department (string-ascii 32)) (min-staff-per-shift uint)
                                           (max-overtime-ratio uint) (budget-per-week uint)
                                           (required-certifications (list 5 (string-ascii 32))))
  (begin
    (asserts! (is-authorized "set-requirements") ERR_UNAUTHORIZED)
    
    (map-set department-requirements { department: department }
      {
        min-staff-per-shift: min-staff-per-shift,
        max-overtime-ratio: max-overtime-ratio,
        required-certifications: required-certifications,
        budget-per-week: budget-per-week,
        priority-score: u100,
        compliance-requirements: (list)
      }
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-staff-profile (staff-id uint))
  (map-get? staff-profiles { staff-id: staff-id })
)

(define-read-only (get-shift-template (shift-id uint))
  (map-get? shift-templates { shift-id: shift-id })
)

(define-read-only (get-weekly-schedule (schedule-id uint))
  (map-get? weekly-schedules { schedule-id: schedule-id })
)

(define-read-only (get-shift-assignment (schedule-id uint) (shift-id uint) (staff-id uint))
  (map-get? shift-assignments { schedule-id: schedule-id, shift-id: shift-id, staff-id: staff-id })
)

(define-read-only (get-staff-availability (staff-id uint) (date uint))
  (map-get? staff-availability { staff-id: staff-id, date: date })
)

(define-read-only (get-department-requirements (department (string-ascii 32)))
  (map-get? department-requirements { department: department })
)

(define-read-only (get-scheduling-metrics (period uint))
  (map-get? scheduling-metrics { period: period })
)

(define-read-only (get-system-stats)
  {
    total-staff: (var-get next-staff-id),
    total-shift-templates: (var-get next-shift-id),
    total-schedules: (var-get total-schedules),
    system-active: (var-get system-active),
    contract-owner: CONTRACT_OWNER
  }
)

(define-read-only (calculate-shift-cost (shift-id uint) (staff-count uint) (overtime-hours uint))
  (match (map-get? shift-templates { shift-id: shift-id })
    shift 
      (let (
        (base-cost (* (get base-pay-rate shift) staff-count))
        (overtime-cost (calculate-overtime-cost (get base-pay-rate shift) overtime-hours (get overtime-multiplier shift)))
      )
        (+ base-cost overtime-cost)
      )
    u0
  )
)
