class_name IdleController
extends SeatController
## Target practice: the tank never gets a command, so it stands still and does not fire.


func command_for(_match: Match, _tank_id: int) -> TankCommand:
	return null
