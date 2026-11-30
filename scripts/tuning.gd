class_name T
## Every handling value lives here so they can be tuned together.
## Units: plane units (u) and seconds. The road plane is 620 x 400 u.

# --- Driving -------------------------------------------------------------
static var MAX_SPEED := 180.0          # top forward speed (u/s)
static var ACCEL := 620.0             # throttle acceleration at rest (u/s^2)
static var ACCEL_TAPER := 0.55         # accel fades by this fraction near top speed
static var BRAKE := 900.0             # braking deceleration (u/s^2)
static var REVERSE_MAX := 55.0         # reverse speed cap (u/s)
static var REVERSE_ACCEL := 400.0
static var COAST_DRAG := 1.0           # exponential speed decay off-throttle (1/s)
static var GRIP := 22.0                # lateral slip decay when not drifting (1/s)
static var STEER_RATE := 2.5           # heading turn rate at speed (rad/s)
static var STEER_FULL_SPEED := 55.0    # steering reaches full rate at this speed
static var STEER_DEADZONE := 0.3
static var STEER_RAMP := 0.12          # steering eases in over this time (s) instead of snapping

# --- Drift ---------------------------------------------------------------
static var DRIFT_MIN_SPEED := 55.0     # forward speed needed to enter a drift
static var DRIFT_EXIT_SPEED := 35.0    # drift ends below this speed
static var DRIFT_ENTRY_KICK_DEG := 5.0 # instant nose swing on entry (snappy entry)
static var DRIFT_TURN_RATE := 3.2      # heading rotation while drifting, neutral steer (rad/s)
static var DRIFT_TURN_TIGHT := 4.0     # ... steering into the drift
static var DRIFT_TURN_WIDE := 2.3      # ... counter-steering
static var DRIFT_GRIP := 9.0           # how fast travel direction chases the nose (1/s)
static var DRIFT_SPEED_FRAC := 1.0     # throttle holds drift speed at this fraction of MAX
static var DRIFT_ACCEL := 380.0
static var DRIFT_FLIP_STEER := 0.6     # steering this hard against the drift flips it to the other side
static var DRIFT_FLIP_KICK_DEG := 8.0  # nose swing when the drift flips
static var DRIFT_BUILD_DELAY := 0.35   # speed only starts building after holding a drift this long (s)
static var DRIFT_BUILD := 45.0         # while drifting on throttle, speed keeps building (u/s^2)...
static var DRIFT_MAX_FRAC := 1.15      # ...up to this fraction of MAX_SPEED (drifting is the fast way round)
static var OVERSPEED_DRAG := 0.9       # how fast extra drift speed bleeds off when grip driving (1/s)
static var DRIFT_DRAG := 0.5           # off-throttle decay while drifting (1/s)

# --- Hop -----------------------------------------------------------------
static var HOP_TIME := 0.33            # fixed airtime (s); 40 ticks
static var HOP_HEIGHT := 22.0          # apex height (u)
static var HOP_CURVE_DEG := 12.0       # total airborne turn toward drift side
static var AIR_ALIGN := 0.12            # per-tick nose-to-travel alignment while airborne
static var JUMP_BUFFER_TICKS := 7      # fresh press remembered this many ticks
static var COYOTE_TICKS := 6           # drift-hop still allowed this many ticks after losing road
static var LAND_ASSIST := 6.0          # a landing this close to road is nudged onto it instead of falling (u)
static var HOP_ALONG_NOSE := true      # the hop launches where the kart points, not along the slide

# --- Feel extras ---------------------------------------------------------
static var TURBO_MULT := 1.10          # mini-turbo speed cap multiplier
static var TURBO_TIME := 0.35          # mini-turbo duration (s)
static var BOOST_MULT := 1.35          # boost strips: speed burst for speed sections
static var BOOST_TIME := 0.6
static var TURBO_DRIFT_TIME := 0.45    # a drift held this long charges a turbo for the next landing
static var AIR_NUDGE_DEG := 2.5        # extra airborne steer (steer without Drift); 0 disables
static var DRIFT_RECOVER_TIME := 0.10  # grip blends back over this time after a drift ends

# --- Footprint and collision --------------------------------------------
static var KART_HALF_LEN := 6.0
static var KART_HALF_WID := 4.0
static var KART_HIT_R := 3.0           # three circles along the kart for hazards
static var EDGE_TOLERANCE := 2.0       # road support grace (u)
static var SUBSTEP_DIST := 3.0         # max travel per collision substep (u)
static var CONE_R := 3.5
static var CONE_H := 8.0
static var CONE_REACH := 5.5           # kart-centre distance that clips a cone
static var SPIKE_H := 6.0
static var KERB_H := 3.0
static var SWEEPER_R := 7.0
static var SWEEPER_H := 9.0
static var ARM_HALF_WID := 2.5         # rotating sweeper arm half thickness

# --- Fail / retry ----------------------------------------------------------
static var CRASH_DELAY := 0.28
static var FALL_DELAY := 0.34
