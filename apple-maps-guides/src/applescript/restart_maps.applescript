-- restart_maps.applescript
-- Quit Maps if running, then relaunch it and wait until its window is ready.
-- Called at the entry point of the apple-maps-guides skill so every session
-- starts from a clean UI state.

on run argv
	my restartMaps()
	return "ok"
end run

on restartMaps()
	-- Quit Maps if running.
	try
		tell application "System Events"
			if (exists (process "Maps")) then
				tell application "Maps" to quit
			end if
		end tell
	end try
	-- Wait until the process is fully gone (max ~5s).
	repeat with i from 1 to 25
		try
			tell application "System Events"
				if not (exists (process "Maps")) then exit repeat
			end tell
		end try
		delay 0.2
	end repeat
	delay 0.3
	-- Relaunch.
	tell application "Maps" to activate
	-- Wait for a window (max ~10s).
	repeat with i from 1 to 50
		try
			tell application "System Events"
				tell process "Maps"
					if (exists window 1) then exit repeat
				end tell
			end tell
		end try
		delay 0.2
	end repeat
	delay 0.5
end restartMaps
