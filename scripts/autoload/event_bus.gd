extends Node
## Global signal hub. Decouples systems: emit here, connect anywhere.
## Add signals as the game grows; keep them typed and documented.

signal turn_started(turn: int)
signal turn_ended(turn: int)
signal resources_changed(resources: Dictionary)
signal locale_changed(locale: String)
