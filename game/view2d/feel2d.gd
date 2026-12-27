extends RefCounted
## How strong a blow feels in the flat picture: every number of it, and nothing else. "Weaker" or "longer" is one change here. None of it
## touches the game: the server, the time and the place of a body are what they are, only the picture shakes, stops and glows.
## The two switches are "shake" and "flashes" of view/settings.gd.

# The shake of the picture. How strong each thing is said where it happens, from 0.0 to 1.0: a blow at the player's own hero is 0.5, the light and the
# wave 0.6, the crate 1.0 (view/game_view.gd); what only the flat picture shakes from is below.
const SHAKE := 4.0 # pixels of the picture to a side at strength 1.0; 0.0 for no shake at all
const SHAKE_MOST := 3.0 # and never more than these
const SHAKE_FADES := 2.2 # of the strength in a second
const SHAKE_STEP := 0.04 # seconds from one jerk to the next
const SHAKES := {"mine": 0.3, "others": 0.2, "block": 0.35, "leap": 0.5} # the hero's own blow, that of somebody else, one he has blocked, a foe that comes down

# The still frame: whoever strikes and whoever is struck stay as they are for a moment. The player's own hero goes on, only his blade waits.
const STOP := 0.06 # seconds
const STOP_APART := 0.3 # seconds from one to the next for the same body, or a crowd around it would hold it still
const STOP_LAG := 8.0 # pixels it may be behind its place
const STOP_BACK := 80.0 # pixels a second it catches up with

# When a blow is drawn by frames (motion2d.gd), whatever shows it waits for the frame that lands: the flash, the still frame, the number, the shake.
const LATE := 0.1 # seconds after the server has told of it, and never more

# The body that is struck goes white. No body more often than three times a second.
const FLASH := 0.08 # seconds, and the still frame before them
const FLASH_APART := 0.34 # seconds from the beginning of one to the next

# And is thrown away from the blow and comes back.
const FLY := {"hit": 5.0, "block": 2.0} # pixels; a larger body goes less far
const FLY_TIME := 0.2 # seconds there and back
const FLY_LEAST := 0.4 # of it for the largest

# Dust on the floor: [how many pieces, how many pixels they go].
const DUST := {"blow": [5, 7.0], "roll": [6, 9.0], "leap": [12, 20.0], "cargo": [16, 28.0]}
const DUST_LASTS := 0.45 # seconds
const DUST_SEEN := 0.6 # how much is seen of it at first
const DUST_MOST := 16 # clouds at one time: then the oldest goes

# The lamps of view/decor.gd.
const LIGHT := 0.12 # how much a lamp of strength 1.0 adds to what is right under it
const LIGHT_FAR := 0.8 # of the way its light goes in the 3D window
const FLICKER := 0.35 # the part of it that comes and goes
const FLICKERS := [5.1, 8.3] # how fast, in radians a second: about once a second each
