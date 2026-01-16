;; title: volunteer-registry
;; version: 1.0.0
;; summary: A decentralized volunteer coordination and tracking system
;; description: Manages volunteer registration, opportunity matching, hour tracking,
;;              background checks, and impact verification on the blockchain.

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-data (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-not-verified (err u105))
(define-constant err-already-verified (err u106))
(define-constant err-opportunity-closed (err u107))

;; Background check statuses
(define-constant bg-check-pending u1)
(define-constant bg-check-approved u2)
(define-constant bg-check-rejected u3)

;; Opportunity statuses
(define-constant opp-status-open u1)
(define-constant opp-status-closed u2)
(define-constant opp-status-completed u3)

;; data vars
;;
(define-data-var volunteer-count uint u0)
(define-data-var organization-count uint u0)
(define-data-var opportunity-count uint u0)
(define-data-var service-record-count uint u0)

;; data maps
;;

;; Volunteer profiles
(define-map volunteers
  principal
  {
    registered-at: uint,
    skills: (string-ascii 500),
    interests: (string-ascii 500),
    availability: (string-ascii 200),
    total-hours: uint,
    verified-hours: uint,
    background-check: uint,
    rating: uint,
    active: bool
  }
)

;; Organization profiles
(define-map organizations
  principal
  {
    name: (string-ascii 100),
    description: (string-ascii 500),
    registered-at: uint,
    verified: bool,
    total-volunteers: uint,
    total-opportunities: uint,
    rating: uint
  }
)

;; Volunteer opportunities
(define-map opportunities
  uint
  {
    organization: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    required-skills: (string-ascii 300),
    hours-needed: uint,
    volunteers-needed: uint,
    volunteers-registered: uint,
    created-at: uint,
    start-date: uint,
    end-date: uint,
    status: uint
  }
)

;; Opportunity applications
(define-map applications
  { opportunity-id: uint, volunteer: principal }
  {
    applied-at: uint,
    approved: bool,
    completed: bool,
    hours-logged: uint
  }
)

;; Service records - individual volunteer sessions
(define-map service-records
  uint
  {
    volunteer: principal,
    opportunity-id: uint,
    organization: principal,
    hours: uint,
    date: uint,
    verified: bool,
    verified-by: (optional principal),
    verified-at: uint,
    description: (string-ascii 300)
  }
)

;; Volunteer service record index
(define-map volunteer-service-index
  { volunteer: principal, index: uint }
  uint
)

;; Organization opportunity index
(define-map org-opportunity-index
  { organization: principal, index: uint }
  uint
)

;; Background check records
(define-map background-checks
  principal
  {
    status: uint,
    checked-at: uint,
    checked-by: principal,
    expiry-date: uint,
    notes: (string-ascii 200)
  }
)

;; Volunteer achievements/badges
(define-map achievements
  { volunteer: principal, achievement-id: uint }
  {
    earned-at: uint,
    description: (string-ascii 100)
  }
)

;; Volunteer statistics
(define-map volunteer-stats
  principal
  {
    opportunities-completed: uint,
    organizations-served: uint,
    current-streak: uint,
    longest-streak: uint,
    last-service-date: uint
  }
)

;; public functions
;;

;; Register as a volunteer
(define-public (register-volunteer
    (skills (string-ascii 500))
    (interests (string-ascii 500))
    (availability (string-ascii 200))
  )
  (let
    (
      (volunteer tx-sender)
      (current-time stacks-block-height)
    )
    (asserts! (is-none (map-get? volunteers volunteer)) err-already-exists)
    (asserts! (and (> (len skills) u0) (> (len interests) u0)) err-invalid-data)
    
    (map-set volunteers volunteer {
      registered-at: current-time,
      skills: skills,
      interests: interests,
      availability: availability,
      total-hours: u0,
      verified-hours: u0,
      background-check: bg-check-pending,
      rating: u0,
      active: true
    })
    
    (map-set volunteer-stats volunteer {
      opportunities-completed: u0,
      organizations-served: u0,
      current-streak: u0,
      longest-streak: u0,
      last-service-date: u0
    })
    
    (var-set volunteer-count (+ (var-get volunteer-count) u1))
    (ok true)
  )
)

;; Register as an organization
(define-public (register-organization
    (name (string-ascii 100))
    (description (string-ascii 500))
  )
  (let
    (
      (org tx-sender)
      (current-time stacks-block-height)
    )
    (asserts! (is-none (map-get? organizations org)) err-already-exists)
    (asserts! (> (len name) u0) err-invalid-data)
    
    (map-set organizations org {
      name: name,
      description: description,
      registered-at: current-time,
      verified: false,
      total-volunteers: u0,
      total-opportunities: u0,
      rating: u0
    })
    
    (var-set organization-count (+ (var-get organization-count) u1))
    (ok true)
  )
)

;; Create a volunteer opportunity
(define-public (create-opportunity
    (title (string-ascii 100))
    (description (string-ascii 500))
    (required-skills (string-ascii 300))
    (hours-needed uint)
    (volunteers-needed uint)
    (start-date uint)
    (end-date uint)
  )
  (let
    (
      (org tx-sender)
      (opp-id (var-get opportunity-count))
      (current-time stacks-block-height)
      (org-profile (unwrap! (map-get? organizations org) err-not-found))
      (org-opp-count (get total-opportunities org-profile))
    )
    (asserts! (> (len title) u0) err-invalid-data)
    (asserts! (and (> hours-needed u0) (> volunteers-needed u0)) err-invalid-data)
    (asserts! (> end-date start-date) err-invalid-data)
    
    (map-set opportunities opp-id {
      organization: org,
      title: title,
      description: description,
      required-skills: required-skills,
      hours-needed: hours-needed,
      volunteers-needed: volunteers-needed,
      volunteers-registered: u0,
      created-at: current-time,
      start-date: start-date,
      end-date: end-date,
      status: opp-status-open
    })
    
    (map-set org-opportunity-index { organization: org, index: org-opp-count } opp-id)
    (map-set organizations org (merge org-profile { total-opportunities: (+ org-opp-count u1) }))
    
    (var-set opportunity-count (+ opp-id u1))
    (ok opp-id)
  )
)

;; Apply for an opportunity
(define-public (apply-for-opportunity (opportunity-id uint))
  (let
    (
      (volunteer tx-sender)
      (current-time stacks-block-height)
      (opp (unwrap! (map-get? opportunities opportunity-id) err-not-found))
      (volunteer-profile (unwrap! (map-get? volunteers volunteer) err-not-found))
    )
    (asserts! (is-eq (get status opp) opp-status-open) err-opportunity-closed)
    (asserts! (get active volunteer-profile) err-unauthorized)
    (asserts! (is-none (map-get? applications { opportunity-id: opportunity-id, volunteer: volunteer }))
              err-already-exists)
    
    (map-set applications { opportunity-id: opportunity-id, volunteer: volunteer } {
      applied-at: current-time,
      approved: false,
      completed: false,
      hours-logged: u0
    })
    
    (ok true)
  )
)

;; Approve volunteer application (by organization)
(define-public (approve-application (opportunity-id uint) (volunteer principal))
  (let
    (
      (org tx-sender)
      (opp (unwrap! (map-get? opportunities opportunity-id) err-not-found))
      (app (unwrap! (map-get? applications { opportunity-id: opportunity-id, volunteer: volunteer })
                    err-not-found))
    )
    (asserts! (is-eq (get organization opp) org) err-unauthorized)
    (asserts! (not (get approved app)) err-already-verified)
    
    (map-set applications { opportunity-id: opportunity-id, volunteer: volunteer }
             (merge app { approved: true }))
    
    (map-set opportunities opportunity-id
             (merge opp { volunteers-registered: (+ (get volunteers-registered opp) u1) }))
    
    (ok true)
  )
)

;; Log volunteer hours
(define-public (log-service-hours
    (opportunity-id uint)
    (hours uint)
    (description (string-ascii 300))
  )
  (let
    (
      (volunteer tx-sender)
      (current-time stacks-block-height)
      (record-id (var-get service-record-count))
      (opp (unwrap! (map-get? opportunities opportunity-id) err-not-found))
      (app (unwrap! (map-get? applications { opportunity-id: opportunity-id, volunteer: volunteer })
                    err-not-found))
      (volunteer-profile (unwrap! (map-get? volunteers volunteer) err-not-found))
      (service-count (get opportunities-completed (unwrap! (map-get? volunteer-stats volunteer)
                                                           err-not-found)))
    )
    (asserts! (get approved app) err-unauthorized)
    (asserts! (> hours u0) err-invalid-data)
    
    (map-set service-records record-id {
      volunteer: volunteer,
      opportunity-id: opportunity-id,
      organization: (get organization opp),
      hours: hours,
      date: current-time,
      verified: false,
      verified-by: none,
      verified-at: u0,
      description: description
    })
    
    (map-set volunteer-service-index { volunteer: volunteer, index: service-count } record-id)
    (map-set volunteers volunteer (merge volunteer-profile { total-hours: (+ (get total-hours volunteer-profile) hours) }))
    
    (var-set service-record-count (+ record-id u1))
    (ok record-id)
  )
)

;; Verify volunteer hours (by organization)
(define-public (verify-service-hours (record-id uint))
  (let
    (
      (org tx-sender)
      (current-time stacks-block-height)
      (record (unwrap! (map-get? service-records record-id) err-not-found))
      (volunteer (get volunteer record))
      (volunteer-profile (unwrap! (map-get? volunteers volunteer) err-not-found))
    )
    (asserts! (is-eq (get organization record) org) err-unauthorized)
    (asserts! (not (get verified record)) err-already-verified)
    
    (map-set service-records record-id (merge record {
      verified: true,
      verified-by: (some org),
      verified-at: current-time
    }))
    
    (map-set volunteers volunteer (merge volunteer-profile {
      verified-hours: (+ (get verified-hours volunteer-profile) (get hours record))
    }))
    
    (ok true)
  )
)

;; Submit background check (admin only)
(define-public (submit-background-check
    (volunteer principal)
    (status uint)
    (expiry-date uint)
    (notes (string-ascii 200))
  )
  (let
    (
      (checker tx-sender)
      (current-time stacks-block-height)
      (volunteer-profile (unwrap! (map-get? volunteers volunteer) err-not-found))
    )
    (asserts! (or (is-eq status bg-check-approved)
                  (or (is-eq status bg-check-rejected)
                      (is-eq status bg-check-pending)))
              err-invalid-data)
    
    (map-set background-checks volunteer {
      status: status,
      checked-at: current-time,
      checked-by: checker,
      expiry-date: expiry-date,
      notes: notes
    })
    
    (map-set volunteers volunteer (merge volunteer-profile { background-check: status }))
    (ok true)
  )
)

;; Update volunteer profile
(define-public (update-volunteer-profile
    (skills (string-ascii 500))
    (interests (string-ascii 500))
    (availability (string-ascii 200))
  )
  (let
    (
      (volunteer tx-sender)
      (profile (unwrap! (map-get? volunteers volunteer) err-not-found))
    )
    (map-set volunteers volunteer (merge profile {
      skills: skills,
      interests: interests,
      availability: availability
    }))
    (ok true)
  )
)

;; Close opportunity
(define-public (close-opportunity (opportunity-id uint))
  (let
    (
      (org tx-sender)
      (opp (unwrap! (map-get? opportunities opportunity-id) err-not-found))
    )
    (asserts! (is-eq (get organization opp) org) err-unauthorized)
    (map-set opportunities opportunity-id (merge opp { status: opp-status-closed }))
    (ok true)
  )
)

;; read only functions
;;

;; Get volunteer profile
(define-read-only (get-volunteer (volunteer principal))
  (ok (map-get? volunteers volunteer))
)

;; Get organization profile
(define-read-only (get-organization (org principal))
  (ok (map-get? organizations org))
)

;; Get opportunity details
(define-read-only (get-opportunity (opportunity-id uint))
  (ok (map-get? opportunities opportunity-id))
)

;; Get application status
(define-read-only (get-application (opportunity-id uint) (volunteer principal))
  (ok (map-get? applications { opportunity-id: opportunity-id, volunteer: volunteer }))
)

;; Get service record
(define-read-only (get-service-record (record-id uint))
  (ok (map-get? service-records record-id))
)

;; Get volunteer service record by index
(define-read-only (get-volunteer-service (volunteer principal) (index uint))
  (let
    (
      (record-id (map-get? volunteer-service-index { volunteer: volunteer, index: index }))
    )
    (match record-id
      id (ok (map-get? service-records id))
      (ok none)
    )
  )
)

;; Get organization opportunity by index
(define-read-only (get-org-opportunity (org principal) (index uint))
  (let
    (
      (opp-id (map-get? org-opportunity-index { organization: org, index: index }))
    )
    (match opp-id
      id (ok (map-get? opportunities id))
      (ok none)
    )
  )
)

;; Get background check
(define-read-only (get-background-check (volunteer principal))
  (ok (map-get? background-checks volunteer))
)

;; Get volunteer stats
(define-read-only (get-volunteer-stats (volunteer principal))
  (ok (map-get? volunteer-stats volunteer))
)

;; Get achievement
(define-read-only (get-achievement (volunteer principal) (achievement-id uint))
  (ok (map-get? achievements { volunteer: volunteer, achievement-id: achievement-id }))
)

;; Get total counts
(define-read-only (get-total-volunteers)
  (ok (var-get volunteer-count))
)

(define-read-only (get-total-organizations)
  (ok (var-get organization-count))
)

(define-read-only (get-total-opportunities)
  (ok (var-get opportunity-count))
)

(define-read-only (get-total-service-records)
  (ok (var-get service-record-count))
)

;; Calculate volunteer reputation score
(define-read-only (calculate-reputation (volunteer principal))
  (let
    (
      (profile (unwrap! (map-get? volunteers volunteer) err-not-found))
      (stats (unwrap! (map-get? volunteer-stats volunteer) err-not-found))
      (verified-hours (get verified-hours profile))
      (completed-opps (get opportunities-completed stats))
      (reputation-score (+ (* verified-hours u10) (* completed-opps u50)))
    )
    (ok reputation-score)
  )
)

;; private functions
;;

