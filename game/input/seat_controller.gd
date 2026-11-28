class_name SeatController
extends RefCounted
## Who commands one tank. The duel asks every seat's controller once per sim tick and hands the answers to
## `Match.step`. This is the one hook for bots (roadmap 1.6): a bot controller subclasses this, reads the match state
## and returns the same [TankCommand] a player would.
##
## Contract: [method command_for] is called exactly once per tick, in tank id order, with the match **before** the
## tick is stepped; null means "no command" (the sim keeps the previous throttle / steer / aim and does not fire).


## The command for tank [param tank_id] for the coming tick, or null for none. Base class: none.
func command_for(_match: Match, _tank_id: int) -> TankCommand:
	return null
