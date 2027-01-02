extends Node

## All color, typography, and surface design tokens for Deep March UI.
## Every UI file must reference these constants — no hardcoded values elsewhere.
## Registered as autoload "UITokens" in project.godot.

# General tokens, mirrored from the Figma design system (system-ui_design.md, Design Tokens).
# A token names a general role. A new feature uses an existing token.

# ─── Text, line and fill ──────────────────────────────────────────────────────
# Base: rgb(210, 218, 224) — slightly cool light grey, never pure white.

const TEXT_PRIMARY   := Color(0.824, 0.855, 0.878, 0.95)   # Names, active values
const TEXT_SECONDARY := Color(0.824, 0.855, 0.878, 0.70)   # Data readouts, button text
const TEXT_MUTED     := Color(0.824, 0.855, 0.878, 0.42)   # Labels, keys, hints
const BORDER         := Color(0.824, 0.855, 0.878, 0.16)   # Borders, dividers, thin lines
const FILL_SUBTLE    := Color(0.824, 0.855, 0.878, 0.06)   # Bar tracks, inactive cells, fields

# ─── Surfaces ─────────────────────────────────────────────────────────────────

const SURFACE        := Color(0.024, 0.047, 0.086, 0.94)   # Panels
const SURFACE_RAISED := Color(0.039, 0.071, 0.125, 0.96)   # Menus, tips, hover, active slots
const SURFACE_OPAQUE := Color(0.024, 0.047, 0.086, 1.00)   # Full-screen windows (map window)

# ─── Accent — mode identity ───────────────────────────────────────────────────

const ACCENT           := Color(0.133, 0.800, 0.659, 1.00)  # Pilot
const ACCENT_DIM       := Color(0.133, 0.800, 0.659, 0.42)
const ACCENT_FAINT     := Color(0.133, 0.800, 0.659, 0.12)
const ACCENT_HOVER     := Color(0.361, 0.878, 0.769, 1.00)  # Filled button under the mouse
const ACCENT_PRESSED   := Color(0.102, 0.612, 0.506, 1.00)  # Filled button held down
const TAC_ACCENT       := Color(0.165, 0.722, 0.800, 1.00)  # Tactical
const TAC_ACCENT_DIM   := Color(0.165, 0.722, 0.800, 0.42)
const TAC_ACCENT_FAINT := Color(0.165, 0.722, 0.800, 0.12)

# ─── Status ───────────────────────────────────────────────────────────────────

const STATUS_SUCCESS      := Color(0.239, 0.722, 0.416, 1.00)
const STATUS_WARNING      := Color(0.784, 0.604, 0.157, 1.00)
const STATUS_DANGER       := Color(0.831, 0.298, 0.220, 1.00)  # Also hostile
const STATUS_DANGER_DIM   := Color(0.831, 0.298, 0.220, 0.42)
const STATUS_DANGER_FAINT := Color(0.831, 0.298, 0.220, 0.12)

# ─── Spacing ──────────────────────────────────────────────────────────────────

const SPACE_2XS := 2
const SPACE_XS  := 4
const SPACE_SM  := 6
const SPACE_MD  := 8
const SPACE_LG  := 16
const SPACE_XL  := 20
const BORDER_PX := 1

# ─── Typography (text styles) ─────────────────────────────────────────────────

const SIZE_DISPLAY    := 24   # Display: Orbitron bold
const SIZE_TITLE      := 18   # Title: Orbitron bold
const SIZE_LABEL      := 12   # Label / Label Strong: Orbitron
const SIZE_DATA       := 14   # Data: Share Tech Mono
const SIZE_DATA_SMALL := 12   # Data Small: Share Tech Mono
const WEIGHT_STRONG   := 600
const WEIGHT_BOLD     := 700

# ─── System map (system-locations.md §8, Q3) ──────────────────────────────────

const MAP_WINDOW_FRACTION := 1.0    # Map window size, fraction of the screen (full screen, system-galaxy_map.md §4.1)
const MAP_FIT_FRACTION    := 0.92   # Outermost body / location sits at this fraction of the map half-size
const MAP_STAR_RADIUS     := 6.0    # Star disc radius, px
const MAP_DOT_RADIUS      := 3.5    # Location dot radius, px
const MAP_DOT_RADIUS_HOT  := 5.0    # Current / hovered location dot radius, px
const MAP_RING_RADIUS     := 9.0    # Current-location ring radius, px
const MAP_HIT_RADIUS      := 10.0   # Mouse pick radius around a location dot, px
const MAP_LINE_WIDTH      := 1.0    # Orbit, ring and overlay line width, px
const MAP_LIST_WIDTH      := 300.0  # Location list width, px (laid over the right side of the map)
const MAP_LIST_TOP        := 48.0   # Room above the list for the local map gate button, px
const MAP_BG_ALPHA        := 0.8    # Map window background opacity
const MAP_GESTURE_PAN_PX  := 20.0   # Pixels panned per unit of a trackpad two-finger gesture
const MAP_CANVAS_LAYER    := 7      # CanvasLayer of the map window: above the HUD (1), TacticalUI (5) and the warp view (6)
# Local map (system-local_map.md). Sizes in px unless the name says metres.
const LOCAL_MAP_START_HALF_M := 5000.0   # Half-height of the view on open, metres
const LOCAL_MAP_MIN_HALF_M   := 1000.0   # Closest zoom: half-height, metres
const LOCAL_MAP_ZOOM_STEP    := 1.25     # Zoom factor per wheel notch
const LOCAL_MAP_DRAG_PX      := 6.0      # Mouse travel that turns a click into a box select
const LOCAL_MAP_SCALE_BAR_PX := 120.0    # Longest scale bar
# Galaxy map interface (system-galaxy_map.md §11.1). Sizes in px.
const GALAXY_PANEL_W          := 240     # Right panel width
const GALAXY_NEARBY_ROWS      := 6       # NEARBY list length
const GALAXY_RECENT_ROWS      := 5       # RECENT list length
const GALAXY_OUT_OF_RANGE_ALPHA := 0.3   # Billboard alpha of a star out of jump range
const GALAXY_RING_R           := 7.0     # Hover ring; current system inner ring
const GALAXY_RING_OUTER_R     := 10.0    # Current system outer ring
const GALAXY_BRACKET_R        := 9.0     # Selected star: bracket corner distance from the star
const GALAXY_BRACKET_ARM      := 4.0     # Selected star: bracket arm length
const GALAXY_LABEL_GAP        := 12.0    # Star name offset right of the star
const GALAXY_RANGE_SEGMENTS   := 96      # Jump range circle segments (every other one drawn: dashes)
const GALAXY_HINT_TEXT := "Left drag: pan.  Right drag: turn.  Wheel: zoom.  M / Esc: close."
const STATION_CANVAS_LAYER := 6     # Station screen: covers the HUD (1) and TacticalUI (5); never open with the warp view
const WARP_CANVAS_LAYER   := 6      # Warp view: covers the HUD (1) and TacticalUI (5); below the map window (7)

# ─── Pips, selection and arrival banner (system-ui_design.md, Q6) ───────────

const GROUP_PATH_WIDTH    := 1.5               # F4: path line width, px
const GROUP_PATH_DOT_RADIUS := 3.0             # F4: waypoint dot radius, px
const GROUP_PATH_DEST_RADIUS := 6.0            # F4: destination ring radius, px
const WARP_FORMING_TEXT   := "WARP: FORMING UP"   # HUD warp panel while the fleet forms up before a warp
const WARP_CHARGING_TEXT  := "WARP: CHARGING"
const WARP_INTERRUPTED_TEXT := "WARP INTERRUPTED: %s"   # F5: header after warp_interrupted (own ship)
const WARP_REJECTED_TEXT  := "WARP REJECTED: %s"        # F5: header after warp_request_rejected
const WARP_MSG_SEC        := 3.0                        # How long the message stays
## Warp interrupt / rejection reason (system-warp_transition.md §3, §4, §4.1) → header text.
const WARP_REASON_TEXT := {
	"damage": "DAMAGE", "power": "NO POWER", "input": "CANCELLED",
	"combat": "IN COMBAT", "busy": "DRIVE BUSY", "unknown_location": "UNKNOWN DESTINATION",
	"same_location": "ALREADY HERE", "out_of_range": "OUT OF RANGE", "full": "DESTINATION FULL",
	"not_owner": "NOT YOUR SHIP", "not_in_transit": "NOT IN TRANSIT", "docked": "DOCKED",
	"no_credits": "NOT ENOUGH CREDITS FOR THE TOLL", "gate_too_far": "GATE TOO FAR", "gate_opening": "GATE OPENING", "gate_unknown": "GATE NOT FOUND",
	"no_gate": "NO GATE HERE", "disrupted": "SYSTEMS DISRUPTED", "jammed": "JAMMED",
}

# ─── Common jump gates (system-sites_gate.md §3, §7) ─────────────────────────
const GATE_TEXT_PROMPT    := "%s  GATE → %s · %s"            # Near prompt: key, destination, toll part
const GATE_TEXT_NO_TOLL   := "NO TOLL"
const GATE_TEXT_TOLL      := "TOLL %d CR"
const GATE_TEXT_TOLL_PAY  := "TOLL %d CR · FLY THROUGH TO PAY"   # Near prompt: the toll is paid by flying through
const GATE_TEXT_WAKE      := "%s  WAKE ANCIENT GATE"             # Near prompt at an ancient gate, not woken: key
const GATE_TEXT_ANCIENT   := "%s  ANCIENT GATE · %d GATES"        # Near prompt, woken: key, known gates
const GATE_TEXT_FLY       := "FLY THROUGH"                         # Galaxy map gate mode: the button
const GATE_TEXT_NAMED     := "%s  %s"                              # Galaxy map gate mode row: code, system (visited only)
const GATE_TEXT_NO_GATES  := "NO KNOWN GATES"
const GATE_MENU_AREA      := Rect2(0.06, 0.20, 0.46, 0.64)   # Gate menu zoom: screen share (x, y, w, h) the known gates are fitted into
const GATE_TEXT_VIA       := "VIA GATE"                       # Galaxy map: the selected star is a found gate partner
const GATE_TEXT_GO        := "FLY THROUGH THE GATE TO %s"     # Toast after VIA GATE

# ─── Tethers and disruption (system-tethers_and_disruption.md §10) ────────────
const TETHER_PANEL_WIDTH  := 180.0
const TETHER_PANEL_LEFT   := 176.0               # Right of the mode tag
const TETHER_PANEL_TOP    := 16.0
const TETHER_NAME         := {"grapple": "CABLE TENSION", "tractor": "TRACTOR LOCKED"}
const TETHER_END_TEXT     := {"released": "TETHER RELEASED", "broken": "CABLE BROKE", "cut": "CABLE CUT",
	"bounced": "HOOK BOUNCED OFF SHIELD", "no_power": "TETHER: NO POWER", "lost": "TETHER LOST", "warp": "TETHER LOST",
	"out_of_range": "OUT OF TRACTOR RANGE", "no_target": "NO TARGET SELECTED",
	"sensors": "TRACTOR: SYSTEMS DOWN"}
const SYSTEM_STATE_TEXT   := "%s  %s"            # system, state
const PART_LOST_TEXT      := "%s DESTROYED"      # part category: toast when a part of the own ship breaks (phase-damage_resolution.md §Part damage)
const JAM_TEXT            := "JAMMED  LEVEL %d"  # system-jamming.md §7: tether panel line while the own ship is jammed
const TARGET_TEXT         := "TARGET  %s"        # tether panel line: the selected target
const JAM_UNKNOWN         := TEXT_MUTED          # Unknown pip: a masked ship or a decoy
const JAM_BEARING_LENGTH  := 10.0                # Radar edge mark toward a running jammer, px
const JAM_BEARING_WIDTH   := 2.0

# ─── Ship interactions (system-ship_interactions.md §4) ─────────────────────
const INTERACTION_PANEL_WIDTH := 360.0
const INTERACTION_PANEL_TOP   := 72.0           # Top centre, below the arrival banner area
const INTERACTION_TIME        := "%d S TO ANSWER"
const INTERACTION_GOODS_LINE  := "%d  %s"       # units, good (TermsCargoShare)
const INTERACTION_RESULT      := {"timeout": "NO ANSWER", "shot": "YOU FIRED", "warp": "WARP CHARGE",
	"refused": "REFUSED", "paid": "DONE"}       # Toast for generic results; else the result id upper case

# ─── Dock panel (system-docking.md §12) ──────────────────────────────────────
const DOCK_LANE_WIDTH     := 1.5                                   # Lane line width, UI px
const DOCK_MARKER_RADIUS  := 5.0                                   # Wait point marker radius, UI px
const DOCK_PANEL_LEFT     := 16.0                                  # Text panel, under the warp panel (top left)
const DOCK_PANEL_TOP      := 164.0
const DOCK_PANEL_WIDTH    := 280.0
const DOCK_TEXT_NO_STATION := "NO STATION IN RANGE"
const DOCK_TEXT_FREE      := "DOCK %s"                              # Refusal / cancel toast
const DOCK_TEXT_PROMPT    := "%s  DOCK · %s"                        # Key, station name
const DOCK_TEXT_BERTH     := "BERTH %d"
const DOCK_TEXT_FAR_SIDE  := " · FAR SIDE"
const DOCK_TEXT_DONE_UNDOCK := "UNDOCKED"
const DOCK_ARROW_INSET    := 48.0                                  # Edge arrow distance from the screen edge, UI px
const DOCK_ARROW_SIZE     := 18.0
const DOCK_TEXT_HEAD      := "DOCKING  %s · BERTH %d · %s"
const DOCK_TEXT_RUNWAY    := "TO RUNWAY"
const DOCK_TEXT_WAITING   := "WAITING · %d AHEAD"
const DOCK_TEXT_APPROACH  := "DOCKING  APPROACH"
const DOCK_TEXT_DIST      := "DIST %.0f M"
const DOCK_TEXT_SPEED     := "SPEED %.1f M/S"
const DOCK_TEXT_LIMIT     := "LIMIT %.1f M/S"
const DOCK_TEXT_NO_LIMIT  := "LIMIT —"
const DOCK_TEXT_AUTOPILOT := "AUTOPILOT · THRUST TO CANCEL"
const DOCK_TEXT_UNDOCKING := "UNDOCKING"
const DOCK_TEXT_DOCKED    := "DOCKED  %s"
const DOCK_TEXT_FLEET     := "FLEET DOCKED: %d"
const DOCK_TEXT_UNDOCK    := "G  UNDOCK"
const DOCK_TEXT_UNDOCK_WAIT := "UNDOCK: WAITING FOR LANE"
# Carrier bays (system-carrier_docking.md §3 rule 9, phase C3)
const DOCK_TEXT_BAY       := "BAY %d"                               # Bay assigned toast
const DOCK_TEXT_BAY_HEAD  := "DOCKING  %s · BAY %d · %s"            # Carrier, bay, largest class
const DOCK_TEXT_BAY_HOLD  := "HOLDING · %d AHEAD"
const DOCK_TEXT_BAY_CHASE := "MATCHING CARRIER"
const DOCK_TEXT_REL_SPEED := "REL SPEED %.1f M/S"
const STATION_TEXT_CARRIER := "CARRIER"
const STATION_TEXT_HANGAR := "HANGAR"

# ─── Arena match (system-arena.md §10, §14) ──────────────────────────────────
const ARENA_HUD_TOP        := 8.0
const ARENA_PANEL_W        := 420.0                 # Respawn panel, UI px
const ARENA_SCORE_COL_W    := 50.0
const ARENA_SCORE_NAME_W   := 110.0
const ARENA_TEXT_HUD_TEAMS := "%s %d    %s    %d %s"
const ARENA_TEXT_HUD_FREE  := "YOU %d    %s    BEST %d"
const ARENA_TEXT_DESTROYED := "DESTROYED"
const ARENA_TEXT_DESTROYED_BY := "DESTROYED BY %s"
const ARENA_TEXT_RESPAWN_IN := "RESPAWN IN %d"
const ARENA_TEXT_SPAWN     := "SPAWN"
const ARENA_HANGAR_DESIGN  := Vector2(1440.0, 900.0)  # Loadout screen: Figma frame, scaled into the window
const ARENA_HANGAR_SIDE_W  := 300.0                   # Loadout screen: weapons column
const ARENA_HANGAR_PARTS_W := 431.0                   # Loadout screen: parts column
const ARENA_DRAWER_W       := 440.0                   # Hull and item drawer
const ARENA_POPUP_W        := 536.0                   # Load loadout window
const ARENA_ROW_H          := 53.0                    # Drawer row without a picture
const ARENA_SLOT_PX        := Vector2(72.0, 64.0)     # Module slot tile
const ARENA_SCRIM          := Color(0.0, 0.0, 0.0, 0.55)
const ARENA_TEXT_LOADOUT_OF := "ARENA LOADOUT - %s"
const ARENA_TEXT_SIZES     := "SIZES: %s"
const ARENA_TEXT_STARTS_IN := "MATCH STARTS IN %d"
const ARENA_TEXT_MAIN_MENU := "MAIN MENU"
const MENU_TITLE := "DEEP MARCH"
const MENU_TEXT_GAME := "MAIN GAME"
const MENU_TEXT_ARENA := "COMBAT ARENA"
const MENU_TEXT_STUDIO := "DATA STUDIO"
const MENU_TEXT_QUIT := "QUIT"
const MENU_BUTTON_SIZE := Vector2(140, 22)
const ARENA_TEXT_HULL_STATS := "Energy %s / s      Mass %s t"
const ARENA_DEATH_DELAY_SEC := 5.0   # from death to the loadout screen
const ARENA_TEXT_LOADOUT   := "LOADOUT"
const ARENA_TEXT_DEFAULT_HULL := "THIS HULL FLIES ITS DEFAULT LOADOUT"
const ARENA_TEXT_OVER      := "MATCH OVER - %s"
const ARENA_TEXT_PLACE     := "%s    %s"            # arena, duration
const ARENA_TEXT_TEAM_WINS := "TEAM %s WINS"
const ARENA_TEXT_WINS      := "%s WINS"
const ARENA_TEXT_DRAW      := "DRAW"
const ARENA_TEXT_TEAM_HEAD := "TEAM %s  -  %d"
const ARENA_TEXT_PILOTS    := "PILOTS"
const ARENA_SCORE_COLS     := ["PILOT", "KILLS", "DEATHS", "SCORE"]
const ARENA_TEXT_REMATCH   := "REMATCH"
const ARENA_TEXT_NOT_ADMIN := "THE ADMIN STARTS THE REMATCH"
const ARENA_TEXT_TO_SETUP  := "ARENA SETUP"
const ARENA_SETUP_COL_W    := 300.0
const ARENA_SETUP_WIDE_W   := 320.0                 # Columns of the simple match setup screen
const ARENA_VALUE_W        := 64.0                  # Stepper value
const ARENA_NAME_W         := 220.0                 # Preset name field
const ARENA_TEXT_SETUP     := "MATCH SETUP"
const ARENA_TEXT_ADVANCED  := "ADVANCED OPTIONS"
const ARENA_TEXT_DEFAULT_PRESET := "Preset name"

# ─── Station screen (system-docking.md §12.3) ────────────────────────────────
const STATION_WINDOW_W    := 720.0                                 # Window size, UI px
const STATION_WINDOW_H    := 460.0
const STATION_TAB_OVERVIEW := "OVERVIEW"
const STATION_TEXT_SOON   := "NOT AVAILABLE YET"
const STATION_TEXT_SERVICES := "SERVICES"
const STATION_TEXT_NO_SERVICES := "NONE"
const STATION_BUTTON_UNDOCK := "UNDOCK"
# Station view (system-docking.md §12.3).
const STATION_COLUMN_W     := 230.0                 # Left column of the overview mode, UI px
const PREVIEW_TINT         := Color(0.133, 0.800, 0.659, 0.55)   # Ship preview: the highlighted part
const PREVIEW_MARKER       := STATUS_WARNING                      # Ship preview: hardpoint marker
const PREVIEW_MARKER_DIM   := Color(0.784, 0.604, 0.157, 0.60)
const PREVIEW_MARKER_PX    := 10.0                    # Ship preview: hardpoint marker radius
const PREVIEW_MARKER_LINE_PX := 2.5
const PREVIEW_AIM_PX       := 22.0                    # Ship preview: length of the pointing line
const PREVIEW_MARKER_HIT_PX := 20.0                   # Click and hover distance of a marker
const STATION_OUTLINE_IDLE := ACCENT_DIM            # Faint outline of every clickable module
const STATION_OUTLINE_HOVER := ACCENT               # Bright outline of the hovered module
const STATION_OUTLINE_PX   := 3.0                   # Outline width, render px
const STATION_OUTLINE_HOVER_PX := 7.0               # Hovered module outline width, render px
const STATION_HOVER_OFFSET := Vector2(14.0, 10.0)   # Hover name offset from the cursor, UI px
const STATION_MODE_TAG     := "DOCKED"
const STATION_TEXT_DIRECTORY := "DIRECTORY"
const STATION_BUTTON_OVERVIEW := "OVERVIEW  F"
const STATION_BUTTON_BACK  := "BACK  ESC"
const STATION_TAB_INFO     := "INFO"
const STATION_INFO_ROLE    := "ROLE  %s"
const STATION_INFO_CONDITION := "CONDITION  %s"
const STATION_INFO_WORKING := "WORKING"
const STATION_INFO_NOT_WORKING := "NOT WORKING"
const STATION_INFO_FUNCTIONS := "FUNCTIONS  %s"
const STATION_INFO_PRODUCTION := "PRODUCTION"
const STATION_INFO_LINE    := "%s  →  %s"           # inputs → outputs per cycle
const STATION_INFO_PERSONNEL := "PERSONNEL  NONE YET"
## Service function id → tab name. An id not listed shows its own name in capitals.
const STATION_SERVICE_NAMES := {
	"repair": "REPAIR", "refuel": "REFUEL", "market": "MARKET", "storage": "STORAGE",
	"construction": "SHIPYARD", "ore_processing": "REFINE", "manufacturing": "MANUFACTURING",
	"survey": "SURVEY", "outfitting": "FLEET", "habitat": "CREW",
}
## Dock refusal / end reason (system-docking.md §7.1, §8.1, §8.3) -> header text.
const DOCK_REASON_TEXT := {
	"unknown_station": "UNKNOWN STATION", "too_far": "TOO FAR", "unknown_size_class": "UNKNOWN SHIP SIZE",
	"no_landing_dock": "NO LANDING DOCK", "no_berth": "NO BERTH FOR THIS SHIP", "no_ship": "NO SHIP",
	"docked": "ALREADY DOCKED", "cancelled": "CANCELLED", "timeout": "TIMED OUT", "destroyed": "SHIP DESTROYED",
	"lost": "SHIP LOST", "berth_lost": "BERTH LOST",
	"too_large": "SHIP TOO LARGE", "carrier_on_carrier": "CARRIERS DO NOT DOCK", "not_friendly": "NOT FRIENDLY",
}
# ─── Economy (system-economy.md §10) ─────────────────────────────────────────
const ECON_TEXT_CREDITS   := "CREDITS %s"
const ECON_TEXT_HOLD      := "HOLD %s / %s VU"
const ECON_TEXT_HOLD_MASS := "+%s MASS"
const ECON_TEXT_NONE      := "—"
const ECON_COLS := ["GOOD", "STOCK", "SUPPLY", "DEMAND", "BUY", "SELL", "HELD"]
const ECON_COL_WIDTHS := [150.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0]   # UI px
const ECON_ROW_HEIGHT     := 36.0
const ECON_ICON_PX        := 32.0   # good picture in a market row
const ECON_BUTTON_BUY     := "BUY"
const ECON_BUTTON_SELL    := "SELL"
const ECON_BUTTON_MAX     := "MAX"
const ECON_TEXT_AMOUNT    := "AMOUNT"
const ECON_TEXT_NO_ROWS   := "NO MARKET DATA"
const ECON_TEXT_ESTIMATE  := "BUY %s CR · SELL %s CR (ESTIMATE)"
const ECON_TEXT_BLOCKED   := "%s: %s"
const ECON_TEXT_ENTER_AMOUNT := "ENTER AMOUNT"
const ECON_TEXT_NOT_ENOUGH_HELD := "ONLY %d HELD"
const ECON_TEXT_NOT_ENOUGH_STOCK := "ONLY %d IN STOCK"
const ECON_TEXT_BOUGHT    := "BOUGHT %d %s · %s CR"
const ECON_TEXT_SOLD      := "SOLD %d %s · %s CR"
const ECON_TEXT_PENDING   := "WORKING"
const ECON_TEXT_WAITING   := "TRADE BLOCKED WHILE UNDOCKING"
## Economy refusal reason (system-economy.md §9.2) -> text.
const ECONOMY_REASON_TEXT := {
	"bad_request": "BAD REQUEST", "not_docked": "NOT DOCKED", "not_owner": "NOT YOUR SHIP",
	"no_market": "NO MARKET HERE", "bad_amount": "BAD AMOUNT", "no_stock": "NO STOCK",
	"hold_full": "HOLD FULL", "no_credits": "NO CREDITS", "no_cargo": "NOTHING TO SELL",
	"station_full": "STATION FULL", "no_service": "SERVICE NOT WORKING", "busy": "SHIP IS UNDOCKING",
	"not_stored": "SHIP NOT STORED HERE",
}
# ─── Refine and shipyard tabs (system-mining.md §7, §8) ──────────────────────
const REFINE_TEXT_FEE      := "REFINE FEE  %d CR PER UNIT"
const REFINE_TEXT_HOLD     := "%s HOLD"
const REFINE_TEXT_STORAGE  := "STATION STORAGE"
const REFINE_TEXT_UNITS    := "UNITS"
const REFINE_TEXT_NO_ORE   := "NO ORE IN YOUR HOLDS OR IN STATION STORAGE"
const REFINE_BUTTON        := "REFINE  %d CR"
const REFINE_TEXT_RESULT   := "OUTPUT"
const REFINE_TEXT_LINE     := "+%d  %s"
const REFINE_TEXT_TO_STORAGE := "  (%d TO STORAGE)"
const REFINE_TEXT_DONE     := "REFINED %d UNITS · %d CR"
const REFINE_REASON_TEXT   := {"no_cargo": "NO ORE", "not_for_sale": "NOT FOR SALE", "no_berth": "NO BERTH FOR THIS SHIP"}
const SHIPYARD_BUTTON_BUY  := "BUY"
const SHIPYARD_TEXT_HOLD   := "HOLD"
const SHIPYARD_TEXT_PRICE  := "PRICE"
const SHIPYARD_TEXT_DELIVERY := "Default fit. Delivered to this station. Leaves the bay with your ship."
const SHIPYARD_TEXT_BOUGHT := "BOUGHT %s · %d CR"
# ─── Crew and boarding (system-crew/system-crew_and_boarding.md §7) ──────────
const CREW_TEXT_SAILORS    := "SAILORS"
const CREW_TEXT_MARINES    := "MARINES"
const CREW_TEXT_COUNT      := "%d / %d"
const CREW_TEXT_REQUIRED   := "NEEDS %d TO FLY AND FIGHT"
const CREW_TEXT_PRICES     := "HIRE  SAILOR %d CR · MARINE %d CR  ·  DISMISS PAYS NOTHING"
const CREW_BUTTON_HIRE     := "HIRE"
const CREW_BUTTON_DISMISS  := "DISMISS"
const CREW_TEXT_DONE       := "CREW %s · %d CR"
const PILOT_TEXT_ROW       := "PILOT  %s · %s"
const PILOT_TEXT_NONE      := "NO PILOT · STAYS DOCKED"
const PILOT_TEXT_YOU       := "PILOT  YOU"
const PILOT_TEXT_POOL      := "SPARE PILOTS  %s"
const PILOT_BUTTON         := "PILOT…"
const PILOT_MENU_HIRE      := "HIRE %s · %d CR"
const PILOT_MENU_TAKE      := "%s · %s"
const PILOT_MENU_REMOVE    := "SEND TO SPARE"
const PILOT_TEXT_DONE      := "PILOT CHANGED · %d CR"
const PILOT_TEXT_MARK      := "COMMAND · %s · %s"
const CREW_REASON_TEXT     := {"no_pilot": "A SHIP WITH NO PILOT STAYS DOCKED", "you_fly": "YOU ARE THE PILOT", "pilot_aboard": "THE PILOT STAYS ABOARD", "no_crew": "NO CREW ABOARD", "not_found": "NO SUCH PILOT", "not_hireable": "CANNOT HIRE THAT LEVEL", "full": "NO ROOM ABOARD", "none": "NOBODY TO DISMISS"}
const BOARD_PANEL_WIDTH    := 220.0
const BOARD_PANEL_TOP      := 132.0              # Under the tether panel
const BOARD_TEXT_CREW      := "CREW %d/%d  MARINES %d/%d"
const BOARD_TEXT_HINT      := "B  BOARD"
const BOARD_TEXT_FIGHT     := "BOARDING %s"
const BOARD_TEXT_SIDES     := "US %d  ·  THEM %d"
const BOARD_TEXT_WON       := "SHIP TAKEN · CHOOSE"
const BOARD_BUTTON_RECALL  := "RECALL"
const BOARD_TERMS_SHIP     := "SHIP  %s"
const BOARD_TERMS_SURVIVORS := "SURRENDERED  %d"
const BOARD_TERMS_CARGO    := "CARGO  %d CR"
const BOARD_TERMS_PRIZE    := "PRIZE CREW  %d / %d NEEDED"
## boarding_ended result -> toast text (the own ship is the boarder or the boarded ship).
const BOARD_END_TEXT       := {"repelled": "BOARDERS REPELLED", "recalled": "BOARDERS RECALLED", "cut": "BOARDERS LOST: CABLE GONE",
	"lost": "BOARDING ENDED", "left": "BOARDERS RETURNED", "take_cargo": "CARGO TAKEN", "take_crew": "CREW TAKEN",
	"capture": "SHIP CAPTURED", "no_link": "BOARD: NO GRAPPLE ATTACHED", "shielded": "BOARD: SHIELD IS UP",
	"moving": "BOARD: TARGET ENGINES WORK", "no_crew": "BOARD: NO CREW TO SEND", "busy": "BOARD: ALREADY BOARDING",
	"bad_party": "BOARD: NO CREW TO SEND", "not_boardable": "BOARD: CANNOT BOARD THAT"}
# ─── Fleet tab and loadout screen (system-loadout.md §9) ─────────────────────
const FLEET_SIDE_W     := 220.0   # weapons column, UI px
const FLEET_PARTS_W    := 270.0   # parts and picker column, UI px
const FLEET_THUMB_PX   := 64.0    # ship picture in a fleet row
const FLEET_SLOT_PX    := 40.0    # module slot button
const FLEET_TEXT_LOADOUT := "LOADOUT"
const FLEET_TEXT_HOLD    := "HOLD"
const FLEET_TEXT_HOLD_HEAD := "%s HOLD  %s / %s"
const FLEET_TEXT_STORAGE := "STATION STORAGE"
const FLEET_TEXT_TO_HOLD := "TO HOLD"
const FLEET_TEXT_TO_STORAGE := "TO STORAGE"
const FLEET_TEXT_NO_ITEMS := "NO ITEMS"
const MARKET_TEXT_GOODS  := "GOODS"
const MARKET_TEXT_ITEMS  := "ITEMS"
const MARKET_TEXT_ITEM_ROW := "%s  x%d"
const MARKET_TEXT_SELL_ITEM := "SELL %d CR"
const MARKET_TEXT_CONTRACTS := "CONTRACTS"
const MARKET_TEXT_PRICES := "PRICES"
const ECON_TEXT_SHORT    := "  ▲ SHORT %d"
const CONTRACT_BUTTON_ACCEPT := "ACCEPT"
const CONTRACT_TEXT_TITLE := "%d %s"
const CONTRACT_TEXT_DEST := "TO %s"
const CONTRACT_TEXT_ACTIVE := "ON BOARD"
const CONTRACT_TEXT_OPEN := "AVAILABLE"
const CONTRACT_STATS := ["REWARD", "DEPOSIT", "SPACE", "TIME LEFT"]
const CONTRACT_TEXT_MIN := "%d MIN"
const ECON_TEXT_CR       := "%d CR"
const ECON_TEXT_VU       := "%s VU"
const ECON_TEXT_EACH     := "%s VU EACH"
const ECON_TEXT_VS_BASE  := "%+d%%"
const ECON_TEXT_STOCK    := "STOCK"
const ECON_TEXT_OF       := "%d / %d"
const ECON_TEXT_BEST_SALE := "BEST SALE SEEN: %d CR AT %s (%+d PER UNIT)"
const ECON_TEXT_NO_SALE  := "NO SALE SEEN AT ANOTHER STATION"
const ECON_PRICE_NEAR    := 0.05    # share of the base price that still counts as normal
const ECON_DETAIL_W      := 300.0   # detail panel of the selected good, UI px
const ECON_DETAIL_ICON_PX := 72.0
const ECON_CARD_ICON_PX  := 40.0
const ECON_STAT_W        := 84.0
const ECON_PRICE_GRID_COLS := 3
const PRICE_TEXT_ROUTES  := "BEST ROUTES SEEN"
const PRICE_TEXT_STATIONS := "STATIONS SEEN"
const PRICE_TEXT_ROUTE   := "BUY %d AT %s  ·  SELL %d AT %s"
const PRICE_TEXT_PROFIT  := "PER UNIT"
const PRICE_TEXT_NO_ROUTE := "NO PROFIT SEEN YET. DOCK AT MORE STATIONS TO COMPARE PRICES."
const PRICE_TEXT_LEGEND  := "BUY / SELL"
const CONTRACT_TEXT_NONE := "NO OFFERS"
const CONTRACT_TEXT_TAKEN := "CONTRACT ACCEPTED"
const CONTRACT_TEXT_DONE := "DELIVERY PAID"
const PRICE_TEXT_AGE     := "%d MIN AGO"
const FLEET_TEXT_BACK    := "BACK TO FLEET"
const FLEET_TEXT_CANCEL  := "BACK TO PARTS"
const FLEET_TEXT_WEAPONS := "WEAPONS"
const FLEET_TEXT_PARTS   := "PARTS"
const FLEET_TEXT_OWNED   := "OWNED"
const FLEET_TEXT_SALE    := "FOR SALE"
const FLEET_TEXT_EMPTY   := "EMPTY"
const FLEET_TEXT_NONE    := "NOTHING FITS"
const FLEET_TEXT_SWAP    := "SWAP"
const FLEET_TEXT_FIT     := "FIT"
const FLEET_TEXT_BUY     := "BUY + FIT %d CR"
const FLEET_TEXT_REMOVE  := "REMOVE"
const FLEET_TEXT_NOT_FLOWN := "ONLY THE SHIP THAT YOU FLY CAN BE FITTED"
const FLEET_TEXT_ENERGY  := "ENERGY / S  +%s  −%s  = %s"   # made, constant draw, balance
const FLEET_TEXT_ROW     := "%s · HULL %d · MASS %d · CARGO %d · SPEED %d"
const SHIP_MENU_KEY       := KEY_I
const SHIP_MENU_SIZE      := Vector2(640.0, 320.0)   # UI px
const SHIP_MENU_WEAPONS_W := 150.0
const SHIP_MENU_PARTS_W   := 210.0
const SHIP_TEXT_TITLE     := "SHIP  ·  I / ESC TO CLOSE"
const SHIP_TEXT_MODULES   := "MODULES"
const SHIP_TEXT_ON        := "ON"
const SHIP_TEXT_OFF       := "OFF"
const SHIP_TEXT_PASSIVE   := "NO POWER"
const FLEET_REASON_TEXT := {
	"not_stored": "NOT IN STORAGE", "no_contract": "OFFER IS GONE", "contract_failed": "CONTRACT FAILED: DEPOSIT LOST", "not_for_sale": "NOT FOR SALE", "not_fittable": "THIS SHIP CANNOT BE FITTED",
	"wrong_part": "WRONG PART", "wrong_category": "WRONG CATEGORY", "too_large": "TOO LARGE", "wrong_size": "WRONG SIZE",
	"cargo_full": "TOO MUCH CARGO", "unknown_place": "NO SUCH SLOT",
	"unknown_item": "UNKNOWN ITEM", "no_core": "NO CORE",
}
const ECON_REPAIR_COLS := ["SHIP", "HULL", "COST"]
const ECON_REPAIR_COL_WIDTHS := [220.0, 80.0, 100.0]   # UI px
const ECON_BUTTON_REPAIR_ALL := "REPAIR ALL"
const ECON_TEXT_HULL_PCT     := "%d%%"
const ECON_TEXT_COST         := "%d CR"
const ECON_TEXT_REPAIR_TOTAL := "TOTAL %d CR"
const ECON_TEXT_NOTHING_TO_REPAIR := "NOTHING TO REPAIR"
const ECON_TEXT_REPAIRED     := "REPAIRED %d SHIP(S) · %d CR"
const ECON_TEXT_REPAIR_WAITING := "REPAIR BLOCKED WHILE UNDOCKING"
# ─── Toasts (system-ui_design.md, Toasts) ───────────────────────────────────
const MINING_HOLD_FULL   := "HOLD FULL"
const MINING_TOO_HARD    := "ROCK TOO HARD: MINING TIER %d NEEDED"
const WEAPON_RELOADING   := "RLD"                 # Weapon slot and ship menu while a weapon reloads
## Status of a Tactical mining order (`work_order_changed`): [tone, text]. %s = ship name, %d = ore units.
const WORK_ORDER := {
	&"mining": [&"info", "%s: MINING"], &"transport": [&"info", "%s: ORE TRANSPORT"], &"unload": [&"info", "%s: UNLOAD TRIP"],
	&"unloaded": [&"success", "%s: %d ORE IN STATION STORAGE"], &"done": [&"info", "%s: TRIP DONE"],
	&"hold_full": [&"warning", "%s: HOLD FULL"], &"no_ore": [&"warning", "%s: NO MORE ORE"],
	&"no_refinery": [&"warning", "%s: NO REFINERY HERE"], &"lost": [&"warning", "%s: SHIP TO FOLLOW IS LOST"],
}
const TOAST_SEC          := 4.0
const TOAST_COOLDOWN_SEC := 5.0
const TOAST_MAX          := 3
const TOAST_BOTTOM       := 150.0   # Offset from the screen bottom, above Weapon Systems
const TOAST_COLORS := {&"info": ACCENT, &"success": STATUS_SUCCESS, &"warning": STATUS_WARNING, &"danger": STATUS_DANGER}

const BANNER_FADE_IN_SEC  := 0.6    # Arrival banner fade in
const BANNER_HOLD_SEC     := 3.0    # Arrival banner full-opacity hold
const BANNER_FADE_OUT_SEC := 1.0    # Arrival banner fade out
const BANNER_TOP_MARGIN   := 40.0   # Arrival banner offset from the top, UI px

# ─── Station builder (system-stations.md §13.6) ──────────────────────────────
# Sizes are logical UI px (the root window is scaled by UI_SCALE). World sizes are metres.

const BUILDER_LEFT_W        := 196    # Module list panel width
const BUILDER_RIGHT_W       := 196    # Station panel width
const BUILDER_TOP_H         := 44     # Top bar height
const BUILDER_BOTTOM_H      := 18     # Key hint strip height
const BUILDER_NAME_MIN_W    := 90     # Station id field, smallest width
const BUILDER_GLOW_SCALE    := 0.25   # Faction glow strength factor in the builder view
const BUILDER_ROW_H         := 38     # Module list row height
const BUILDER_THUMB_W       := 30     # Module thumbnail size, px
const BUILDER_THUMB_PAD     := 4      # Space around the drawn footprint, px
const BUILDER_THUMB_SOCKET  := 1.6    # Socket dot radius in a thumbnail, px
const BUILDER_BAR_H         := 8      # Capacity bar height
const BUILDER_BAR_WARN      := 0.66   # Capacity bar turns amber above this share
const BUILDER_BAR_CRIT      := 0.85   # Capacity bar turns red above this share
const BUILDER_LOG_LINES     := 8      # Lines kept in the log panel
const BUILDER_TIP_OFFSET    := Vector2(16.0, -28.0)   # Reason tip offset from the cursor, screen px
const BUILDER_DEFAULT_ID    := "independent_station_b"
const BUILDER_ROLES: Array[String] = ["all", "core", "structure", "dock", "hangar", "habitat", "industry", "power", "defense", "yard"]
const BUILDER_GRID_MAJOR_EVERY := 5      # Major grid line every N cells
const BUILDER_GRID_LINE_PX  := 1.0       # Grid line width, screen px
const BUILDER_GRID_CELLS    := 120       # Grid plane size, cells per side
const BUILDER_GRID_Y        := -2.0      # Grid plane height (m), under the modules
const BUILDER_LANE_INSET_M  := 2.0       # Lane quad is this much smaller than its cell (m)
const BUILDER_THUMB_FILL_ALPHA := 0.35  # Thumbnail footprint fill
const BUILDER_GHOST_ALPHA   := 0.55
const BUILDER_DIM_ALPHA     := 0.5       # Module list row that does not fit the free capacity
const BUILDER_PREVIEW_ALPHA := 0.45      # Capacity bar preview of a valid ghost
const BUILDER_KEYCAP_PAD    := 2         # Key hint cap padding, px
const BUILDER_DOT_HEIGHT_M  := 0.2       # Linked socket dot height (m)
# Plan view light: nearly straight down, no shadows, even ambient, no hull shine.
const BUILDER_SUN_ROT_DEG   := Vector3(-80.0, 20.0, 0.0)
const BUILDER_SUN_ENERGY    := 0.4
const BUILDER_AMBIENT_ENERGY := 0.5
const BUILDER_HULL_SURFACE  := Vector4(0.9, 0.0, 0.0, 1.0)   # roughness, metallic, clearcoat, clearcoat roughness
const BUILDER_RING_INNER_M  := 3.0       # Socket ring radii (m)
const BUILDER_RING_OUTER_M  := 4.5
const BUILDER_DOT_RADIUS_M  := 3.0       # Linked socket dot radius (m)
const BUILDER_CAM_HEIGHT    := 600.0     # Plan camera height (m); far plane is twice this
const BUILDER_ZOOM_STEP     := 1.12      # Camera size factor per wheel notch
const BUILDER_ZOOM_MIN      := 20.0      # Smallest camera size (m)
const BUILDER_ZOOM_MAX      := 4000.0    # Largest camera size (m)
const BUILDER_FIT_PAD_CELLS := 3.0       # Empty cells around the station on Fit
const BUILDER_START_SIZE    := 600.0     # Camera size at start (m), before the first Fit
## Reason code -> tip text. `over_capacity` gets its numbers added by the builder.
const BUILDER_REASON_TEXT := {
	"ok": "Place here", "first_must_be_core": "The first module is a core", "core_exists": "A station has one core",
	"too_many_modules": "Too many modules", "over_capacity": "Over capacity", "too_far": "Too far from the core",
	"overlap": "Overlaps another module", "berth_blocked": "Blocks a dock lane", "no_link": "No matching socket here",
	"wrong_faction": "Wrong faction", "bad_cell": "Bad cell", "is_core": "The core cannot be removed",
	"disconnects": "Would cut off other modules", "bad_index": "Nothing there", "no_ghost": "Nothing to place",
}

# ─── Font Paths ────────────────────────────────────────────────────────────────
# Place Orbitron-Regular.ttf and ShareTechMono-Regular.ttf in assets/fonts/.
# Both are Google Fonts (OFL licensed). Download from fonts.google.com.

# ─── Scale ─────────────────────────────────────────────────────────────────────
# Global UI scale (root content_scale_factor). The 3D view keeps full resolution.
const UI_SCALE := 2.0

const _FONT_LABEL_PATH := "res://assets/fonts/Orbitron-VariableFont_wght.ttf"
const _FONT_DATA_PATH  := "res://assets/fonts/ShareTechMono-Regular.ttf"

var _font_label_cache: Font = null
var _font_data_cache: Font  = null


func _ready() -> void:
	get_tree().root.content_scale_factor = UI_SCALE


func get_font_label() -> Font:
	if _font_label_cache != null:
		return _font_label_cache
	if ResourceLoader.exists(_FONT_LABEL_PATH):
		_font_label_cache = load(_FONT_LABEL_PATH) as Font
	return _font_label_cache


func get_font_data() -> Font:
	if _font_data_cache != null:
		return _font_data_cache
	if ResourceLoader.exists(_FONT_DATA_PATH):
		_font_data_cache = load(_FONT_DATA_PATH) as Font
	return _font_data_cache


## Apply label-font override to a Label node. No-op if font not yet imported.
func apply_font_label(label: Control, size: int) -> void:
	var font := get_font_label()
	if font:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)


## Apply label-font with explicit weight (e.g. 700 for bold). Uses FontVariation
## to drive the variable font's wght axis. No-op if font not yet imported.
func apply_font_label_weight(label: Control, size: int, weight: int) -> void:
	var base := get_font_label()
	if base:
		var fv := FontVariation.new()
		fv.base_font = base
		fv.variation_opentype = {"wght": weight}
		label.add_theme_font_override("font", fv)
	label.add_theme_font_size_override("font_size", size)


## Apply data-font override to a Label node. No-op if font not yet imported.
func apply_font_data(label: Control, size: int) -> void:
	var font := get_font_data()
	if font:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)


# ─── Shared widget styles (Figma atoms Panel, Button) ─────────────────────────

## Square panel with a 1 px border. `active` gives the raised, accent-dim variant.
func panel_style(raised: bool = false, active: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = SURFACE_RAISED if raised or active else SURFACE
	sb.border_color = ACCENT_DIM if active else BORDER
	sb.set_border_width_all(BORDER_PX)
	return sb


func _button_box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(BORDER_PX)
	sb.content_margin_left = SPACE_MD
	sb.content_margin_right = SPACE_MD
	sb.content_margin_top = SPACE_SM
	sb.content_margin_bottom = SPACE_SM
	return sb


## Button states: default, hover, active, disabled. Call again when `active` changes.
func style_button(b: Button, active: bool = false, tactical: bool = false) -> void:
	var accent := TAC_ACCENT if tactical else ACCENT
	var on := _button_box(TAC_ACCENT_FAINT if tactical else ACCENT_FAINT, TAC_ACCENT_DIM if tactical else ACCENT_DIM)
	var idle := on if active else _button_box(SURFACE, BORDER)
	for state in ["normal", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, idle)
	b.add_theme_stylebox_override("hover", on if active else _button_box(SURFACE_RAISED, BORDER))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var fg := accent if active else TEXT_SECONDARY
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_hover_pressed_color", fg)
	b.add_theme_color_override("font_hover_color", accent if active else TEXT_PRIMARY)
	b.add_theme_color_override("font_disabled_color", accent if active else TEXT_MUTED)
	apply_font_label_weight(b, SIZE_LABEL, WEIGHT_STRONG)


## Button sizes -> [padding x, padding y]. MEDIUM is the size of `_button_box`.
const BUTTON_SMALL := Vector2i(SPACE_SM, SPACE_2XS)
const ICON_PX := 16   # an icon in a button
const ICON_DELETE := preload("res://assets/icons/material/delete.svg")
const ICON_EXPAND_MORE := preload("res://assets/icons/material/expand_more.svg")
const ICON_EXPAND_LESS := preload("res://assets/icons/material/expand_less.svg")
const ICON_OPEN := preload("res://assets/icons/material/open_in_new.svg")
const ICON_RESET := preload("res://assets/icons/material/restart_alt.svg")
const ICON_COPY := preload("res://assets/icons/material/content_copy.svg")
const ICON_CLOSE := preload("res://assets/icons/material/close.svg")


## The main action of a view: filled accent with dark text.
func style_primary(b: Button) -> void:
	style_button(b)
	var fills := {"normal": ACCENT, "hover": ACCENT_HOVER, "pressed": ACCENT_PRESSED, "disabled": ACCENT_DIM}
	for state: String in fills:
		b.add_theme_stylebox_override(state, _button_box(fills[state], fills[state]))
	for color: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(color, SURFACE_OPAQUE)


## A destructive action: danger border and text.
func style_danger(b: Button) -> void:
	style_button(b)
	var fills := {"normal": SURFACE, "hover": SURFACE_RAISED, "pressed": STATUS_DANGER_FAINT, "disabled": SURFACE}
	for state: String in fills:
		b.add_theme_stylebox_override(state, _button_box(fills[state], STATUS_DANGER))
	for color: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(color, STATUS_DANGER)


## A quiet action: words or an icon with no box.
func style_tertiary(b: Button, pad := Vector2i(SPACE_MD, SPACE_SM)) -> void:
	style_button(b)
	var fills := {"normal": Color.TRANSPARENT, "hover": SURFACE_RAISED, "pressed": ACCENT_FAINT, "disabled": Color.TRANSPARENT}
	for state: String in fills:
		var sb := _button_box(fills[state], Color.TRANSPARENT)
		sb.content_margin_left = pad.x
		sb.content_margin_right = pad.x
		sb.content_margin_top = pad.y
		sb.content_margin_bottom = pad.y
		b.add_theme_stylebox_override(state, sb)


## A small tertiary button with only an icon.
func style_icon_button(b: Button, icon: Texture2D) -> void:
	style_tertiary(b, BUTTON_SMALL)
	b.icon = icon
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", ICON_PX)
	b.add_theme_color_override("icon_normal_color", TEXT_SECONDARY)
	b.add_theme_color_override("icon_hover_color", TEXT_PRIMARY)
	b.add_theme_color_override("icon_pressed_color", ACCENT)
	b.add_theme_color_override("icon_disabled_color", TEXT_MUTED)


## One tab of a tab row: words with a line below, an accent line for the open one.
func style_tab(b: Button, open: bool) -> void:
	style_button(b, open)
	for state: String in ["normal", "pressed", "hover"]:
		var sb := _button_box(SURFACE_RAISED if state == "hover" else Color.TRANSPARENT, ACCENT if open else BORDER)
		sb.set_border_width_all(0)
		sb.border_width_bottom = 2 * BORDER_PX if open else BORDER_PX
		b.add_theme_stylebox_override(state, sb)


## A number field with no arrows, so that its box is as wide as the other fields.
func style_number(sb: SpinBox) -> void:
	style_field(sb.get_line_edit())
	for icon: String in ["updown", "up", "up_hover", "up_pressed", "up_disabled", "down", "down_hover", "down_pressed", "down_disabled"]:
		sb.add_theme_icon_override(icon, ImageTexture.new())
	for constant: String in ["buttons_width", "field_and_buttons_separation", "set_min_width_from_icons"]:
		sb.add_theme_constant_override(constant, 0)


## A flat list row: no box, one line below it. The caller adds the words.
func style_list_item(b: Button, selected: bool) -> void:
	for state: String in ["normal", "pressed", "hover"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = ACCENT_FAINT if selected else (SURFACE_RAISED if state == "hover" else Color.TRANSPARENT)
		sb.border_color = BORDER
		sb.border_width_bottom = BORDER_PX
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## Thin scrollbar with no track arrows.
func style_scroll(scroll: ScrollContainer) -> void:
	scroll.add_theme_constant_override("scrollbar_h_separation", SPACE_SM)
	var bar := scroll.get_v_scroll_bar()
	for entry: Array in [["scroll", FILL_SUBTLE], ["grabber", BORDER], ["grabber_highlight", TEXT_MUTED], ["grabber_pressed", TEXT_MUTED]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = entry[1]
		sb.content_margin_left = SPACE_2XS
		sb.content_margin_right = SPACE_2XS
		bar.add_theme_stylebox_override(entry[0], sb)


func style_field(edit: LineEdit) -> void:
	for state in ["normal", "read_only"]:
		edit.add_theme_stylebox_override(state, _button_box(FILL_SUBTLE, BORDER))
	edit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	edit.add_theme_color_override("font_color", TEXT_PRIMARY)
	edit.add_theme_color_override("font_uneditable_color", TEXT_MUTED)
	apply_font_data(edit, SIZE_DATA)


## The box of a field or a button with a value: accent border for a value that is set here, plain for a default.
func mark_field(box: Control, own: bool) -> void:
	for state: String in ["normal", "hover", "pressed"]:
		if box.has_theme_stylebox_override(state):
			var sb: StyleBoxFlat = box.get_theme_stylebox(state).duplicate()
			sb.border_color = ACCENT_DIM if own else BORDER
			box.add_theme_stylebox_override(state, sb)


## Checkbox row: no box of its own, the theme icon carries the state.
func style_check(box: CheckBox) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		box.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for color in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		box.add_theme_color_override(color, TEXT_SECONDARY)
	apply_font_data(box, SIZE_DATA)


## Popup menu (Figma ContextMenu), tactical accent.
func style_menu(menu: PopupMenu) -> void:
	var panel := panel_style(true)
	panel.set_content_margin_all(SPACE_XS)
	menu.add_theme_stylebox_override("panel", panel)
	var hover := StyleBoxFlat.new()
	hover.bg_color = TAC_ACCENT_FAINT
	menu.add_theme_stylebox_override("hover", hover)
	menu.add_theme_color_override("font_color", TEXT_SECONDARY)
	menu.add_theme_color_override("font_hover_color", TAC_ACCENT)
	menu.add_theme_color_override("font_disabled_color", TEXT_MUTED)
	var font := get_font_data()
	if font:
		menu.add_theme_font_override("font", font)
	menu.add_theme_font_size_override("font_size", SIZE_DATA)
