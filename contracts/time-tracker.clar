;; Teleworking Productivity Time Tracker Contract
;; Tracks remote work hours, productivity metrics, and team collaboration for distributed teams

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-INVALID-SESSION (err u400))
(define-constant ERR-SESSION-ALREADY-ACTIVE (err u409))
(define-constant ERR-NO-ACTIVE-SESSION (err u404))
(define-constant ERR-INVALID-MILESTONE (err u410))
(define-constant ERR-PRIVACY-DENIED (err u403))
(define-constant ERR-INVALID-TEAM (err u420))

;; Data Variables
(define-data-var platform-active bool true)
(define-data-var total-users uint u0)
(define-data-var total-teams uint u0)

;; Data Maps

;; User work sessions tracking
(define-map user-sessions
  { user: principal }
  {
    active-session: bool,
    session-start: uint,
    total-hours: uint,
    productive-hours: uint,
    idle-time: uint,
    privacy-level: uint ;; 0=public, 1=team-only, 2=private
  }
)

;; Project milestone tracking
(define-map project-milestones
  { project-id: uint, milestone-id: uint }
  {
    creator: principal,
    title: (string-ascii 100),
    completed: bool,
    completion-time: uint,
    team-id: uint,
    difficulty-score: uint
  }
)

;; Team information and metrics
(define-map teams
  { team-id: uint }
  {
    name: (string-ascii 50),
    leader: principal,
    member-count: uint,
    total-productivity: uint,
    collaboration-score: uint,
    active: bool
  }
)

;; User team membership
(define-map team-members
  { user: principal, team-id: uint }
  {
    role: (string-ascii 20), ;; "member", "lead", "admin"
    join-date: uint,
    contribution-score: uint,
    active: bool
  }
)

;; Daily productivity metrics
(define-map daily-metrics
  { user: principal, date: uint }
  {
    work-hours: uint,
    productive-percentage: uint,
    tasks-completed: uint,
    collaboration-points: uint
  }
)

;; Work session details
(define-map session-details
  { user: principal, session-id: uint }
  {
    start-time: uint,
    end-time: uint,
    project-id: uint,
    productivity-score: uint,
    break-time: uint
  }
)

;; Privacy settings
(define-map user-privacy
  { user: principal }
  {
    share-hours: bool,
    share-productivity: bool,
    share-projects: bool,
    team-visibility: bool
  }
)

;; Public Functions

;; Initialize user profile with privacy settings
(define-public (initialize-user (privacy-level uint))
  (begin
    (asserts! (<= privacy-level u2) ERR-INVALID-SESSION)
    (map-set user-sessions
      { user: tx-sender }
      {
        active-session: false,
        session-start: u0,
        total-hours: u0,
        productive-hours: u0,
        idle-time: u0,
        privacy-level: privacy-level
      }
    )
    (map-set user-privacy
      { user: tx-sender }
      {
        share-hours: (if (< privacy-level u2) true false),
        share-productivity: (if (< privacy-level u1) true false),
        share-projects: (if (< privacy-level u2) true false),
        team-visibility: true
      }
    )
    (var-set total-users (+ (var-get total-users) u1))
    (ok true)
  )
)

;; Start a new work session
(define-public (start-work-session (project-id uint))
  (let (
    (user-data (default-to 
      {
        active-session: false,
        session-start: u0,
        total-hours: u0,
        productive-hours: u0,
        idle-time: u0,
        privacy-level: u1
      }
      (map-get? user-sessions { user: tx-sender })
    ))
  )
    (asserts! (not (get active-session user-data)) ERR-SESSION-ALREADY-ACTIVE)
    (map-set user-sessions
      { user: tx-sender }
      (merge user-data {
        active-session: true,
        session-start: block-height
      })
    )
    (ok block-height)
  )
)

;; End current work session and calculate productivity
(define-public (end-work-session (productivity-score uint))
  (let (
    (user-data (unwrap! (map-get? user-sessions { user: tx-sender }) ERR-NO-ACTIVE-SESSION))
    (session-duration (- block-height (get session-start user-data)))
    (productive-time (/ (* session-duration productivity-score) u100))
  )
    (asserts! (get active-session user-data) ERR-NO-ACTIVE-SESSION)
    (asserts! (<= productivity-score u100) ERR-INVALID-SESSION)
    
    (map-set user-sessions
      { user: tx-sender }
      (merge user-data {
        active-session: false,
        session-start: u0,
        total-hours: (+ (get total-hours user-data) session-duration),
        productive-hours: (+ (get productive-hours user-data) productive-time),
        idle-time: (+ (get idle-time user-data) (- session-duration productive-time))
      })
    )
    
    ;; Record daily metrics
    (map-set daily-metrics
      { user: tx-sender, date: block-height }
      {
        work-hours: session-duration,
        productive-percentage: productivity-score,
        tasks-completed: u1,
        collaboration-points: u0
      }
    )
    
    (ok session-duration)
  )
)

;; Create a new team
(define-public (create-team (name (string-ascii 50)))
  (let (
    (new-team-id (+ (var-get total-teams) u1))
  )
    (map-set teams
      { team-id: new-team-id }
      {
        name: name,
        leader: tx-sender,
        member-count: u1,
        total-productivity: u0,
        collaboration-score: u0,
        active: true
      }
    )
    (map-set team-members
      { user: tx-sender, team-id: new-team-id }
      {
        role: "lead",
        join-date: block-height,
        contribution-score: u0,
        active: true
      }
    )
    (var-set total-teams new-team-id)
    (ok new-team-id)
  )
)

;; Join an existing team
(define-public (join-team (team-id uint))
  (let (
    (team-data (unwrap! (map-get? teams { team-id: team-id }) ERR-INVALID-TEAM))
  )
    (asserts! (get active team-data) ERR-INVALID-TEAM)
    
    (map-set team-members
      { user: tx-sender, team-id: team-id }
      {
        role: "member",
        join-date: block-height,
        contribution-score: u0,
        active: true
      }
    )
    
    (map-set teams
      { team-id: team-id }
      (merge team-data {
        member-count: (+ (get member-count team-data) u1)
      })
    )
    
    (ok true)
  )
)

;; Log project milestone completion
(define-public (log-project-milestone (project-id uint) (milestone-id uint) (title (string-ascii 100)) (team-id uint) (difficulty uint))
  (begin
    (asserts! (<= difficulty u10) ERR-INVALID-MILESTONE)
    (asserts! (is-some (map-get? team-members { user: tx-sender, team-id: team-id })) ERR-NOT-AUTHORIZED)
    
    (map-set project-milestones
      { project-id: project-id, milestone-id: milestone-id }
      {
        creator: tx-sender,
        title: title,
        completed: true,
        completion-time: block-height,
        team-id: team-id,
        difficulty-score: difficulty
      }
    )
    
    ;; Update team collaboration score
    (let (
      (team-data (unwrap! (map-get? teams { team-id: team-id }) ERR-INVALID-TEAM))
    )
      (map-set teams
        { team-id: team-id }
        (merge team-data {
          collaboration-score: (+ (get collaboration-score team-data) difficulty)
        })
      )
    )
    
    (ok milestone-id)
  )
)

;; Update privacy settings
(define-public (update-privacy-settings (share-hours bool) (share-productivity bool) (share-projects bool))
  (begin
    (map-set user-privacy
      { user: tx-sender }
      {
        share-hours: share-hours,
        share-productivity: share-productivity,
        share-projects: share-projects,
        team-visibility: true
      }
    )
    (ok true)
  )
)

;; Read-Only Functions

;; Get user productivity metrics (respects privacy settings)
(define-read-only (get-user-productivity (user principal))
  (let (
    (user-data (map-get? user-sessions { user: user }))
    (privacy-settings (map-get? user-privacy { user: user }))
  )
    (match user-data
      data-found (
        match privacy-settings
          privacy-found (
            if (or (is-eq tx-sender user) (get share-productivity privacy-found))
              (ok data-found)
              ERR-PRIVACY-DENIED
          )
          ERR-PRIVACY-DENIED
      )
      (err u404)
    )
  )
)

;; Get project milestone status
(define-read-only (get-project-milestone (project-id uint) (milestone-id uint))
  (ok (map-get? project-milestones { project-id: project-id, milestone-id: milestone-id }))
)

;; Get team information
(define-read-only (get-team-info (team-id uint))
  (ok (map-get? teams { team-id: team-id }))
)

;; Calculate team collaboration score
(define-read-only (get-team-collaboration-score (team-id uint))
  (match (map-get? teams { team-id: team-id })
    team-data (
      ok {
        team-id: team-id,
        collaboration-score: (get collaboration-score team-data),
        member-count: (get member-count team-data),
        average-score: (if (> (get member-count team-data) u0)
                        (/ (get collaboration-score team-data) (get member-count team-data))
                        u0)
      }
    )
    (err u404)
  )
)

;; Get user's team membership status
(define-read-only (get-team-membership (user principal) (team-id uint))
  (ok (map-get? team-members { user: user, team-id: team-id }))
)

;; Get daily productivity metrics
(define-read-only (get-daily-metrics (user principal) (date uint))
  (let (
    (privacy-settings (map-get? user-privacy { user: user }))
  )
    (match privacy-settings
      privacy-found (
        if (or (is-eq tx-sender user) (get share-hours privacy-found))
          (ok (map-get? daily-metrics { user: user, date: date }))
          ERR-PRIVACY-DENIED
      )
      ERR-PRIVACY-DENIED
    )
  )
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  (ok {
    total-users: (var-get total-users),
    total-teams: (var-get total-teams),
    platform-active: (var-get platform-active)
  })
)

;; Check if user has active session
(define-read-only (has-active-session (user principal))
  (match (map-get? user-sessions { user: user })
    session-data (ok (get active-session session-data))
    (ok false)
  )
)


;; title: time-tracker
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

