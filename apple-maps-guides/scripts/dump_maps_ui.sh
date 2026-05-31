#!/bin/bash
# dump_maps_ui.sh <label>
# Captures a snapshot of the current Maps UI tree (class + description for
# every element, plus the menu bar items) to /tmp/maps_ui_<label>.txt.
# Used to reverse-engineer the UI scripting targets by diffing snapshots
# taken before and after each manual user action.

set -e
label="${1:-snapshot}"
out="/tmp/maps_ui_${label}.txt"

osascript <<'EOF' > "$out"
on safe(x)
	try
		set s to x as text
		return s
	on error
		return "?"
	end try
end safe

tell application "System Events"
	if not (exists process "Maps") then
		return "Maps not running"
	end if
	tell process "Maps"
		set out to "=== WINDOWS ==="
		try
			repeat with w in windows
				set out to out & linefeed & "WIN: " & my safe(name of w)
			end repeat
		end try
		set out to out & linefeed & linefeed & "=== UI TREE (window 1) ==="
		try
			set els to entire contents of window 1
			repeat with e in els
				try
					set cls to (class of e) as text
					set nm to "?"
					try
						set v to name of e
						if v is not missing value then set nm to (v as text)
					end try
					set ds to "?"
					try
						set v to description of e
						if v is not missing value then set ds to (v as text)
					end try
					set vl to "?"
					try
						set v to value of e
						if v is not missing value then set vl to (v as text)
					end try
					set tt to "?"
					try
						set v to title of e
						if v is not missing value then set tt to (v as text)
					end try
					-- Only print elements with at least one non-empty label.
					if (nm is not "?" and nm is not "") or (ds is not "?" and ds is not "") or (vl is not "?" and vl is not "") or (tt is not "?" and tt is not "") then
						set out to out & linefeed & cls & " | n=" & nm & " | t=" & tt & " | d=" & ds & " | v=" & vl
					end if
				end try
			end repeat
		end try
		set out to out & linefeed & linefeed & "=== SHEETS / POPOVERS ==="
		try
			repeat with sh in (sheets of window 1)
				set out to out & linefeed & "SHEET: " & my safe(name of sh)
				try
					repeat with e in entire contents of sh
						try
							set ds to ""
							try
								set v to description of e
								if v is not missing value then set ds to (v as text)
							end try
							if ds is not "" then set out to out & linefeed & "  " & (class of e as text) & " | d=" & ds
						end try
					end repeat
				end try
			end repeat
		end try
		try
			repeat with w in windows
				if (name of w) is not (name of window 1) then
					set out to out & linefeed & "AUX WINDOW: " & my safe(name of w)
					try
						repeat with e in entire contents of w
							try
								set ds to ""
								try
									set v to description of e
									if v is not missing value then set ds to (v as text)
								end try
								if ds is not "" then set out to out & linefeed & "  " & (class of e as text) & " | d=" & ds
							end try
						end repeat
					end try
				end if
			end repeat
		end try
		set out to out & linefeed & linefeed & "=== MENU BAR ==="
		try
			repeat with mb in menu bar items of menu bar 1
				try
					set out to out & linefeed & "MENU: " & (name of mb)
				end try
			end repeat
		end try
		return out
	end tell
end tell
EOF

echo "snapshot saved to $out  ($(wc -l < "$out") lines)"
