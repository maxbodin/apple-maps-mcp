-- add_to_guide.applescript
-- Adds a place to an existing Guide in the macOS Maps app.
--
-- Args: <placeQuery> <guideName>
--
-- Flow:
--   1. Open the Guides / Library popover (click "Guides" in the sidebar).
--   2. Click the guide row whose name matches <guideName>.
--   3. Click the "+" button (description "Ajouter à la liste") to open the
--      "Enregistrer dans Guides" search sheet.
--   4. Type <placeQuery> in the search field, wait for results.
--   5. Click the "ajouter" button of the first search result.
--   6. Click "OK" to dismiss the sheet.
--   7. Close popovers, place cards and the sidebar.

use framework "Foundation"
use scripting additions

on run argv
	if (count of argv) < 2 then error "add_to_guide: usage: <placeQuery> <guideName>"
	set placeQuery to item 1 of argv as text
	set guideName to item 2 of argv as text
	if placeQuery is "" then error "add_to_guide: empty place query"
	if guideName is "" then error "add_to_guide: empty guide name"

	try
		my ensureMapsFront()
		my openGuidesSection()
		my openGuideByName(guideName)
		my clickAddToList()
		my waitForLabel("Enregistrer dans Guides", 20)
		my typeSearchAndAddFirst(placeQuery)
		my clickOK()
		my closeAll()
	on error errMsg number errNum
		try
			my closeAll()
		end try
		error errMsg number errNum
	end try
	return "ok:" & placeQuery & " -> " & guideName
end run

---------------------------------------------------------------------- entry helpers

-- Activate Maps, wait for window 1, and ensure the sidebar is visible.
on ensureMapsFront()
	tell application "Maps" to activate
	tell application "System Events"
		tell process "Maps"
			set frontmost to true
		end tell
		repeat with i from 1 to 30
			try
				if (exists window 1 of process "Maps") then exit repeat
			end try
			delay 0.01
		end repeat
	end tell
	my showSidebar()
end ensureMapsFront

-- Click "Show Sidebar" in the View menu. No-op if already shown.
on showSidebar()
	set showItems to {"Show Sidebar", "Afficher la barre latérale", "Mostrar barra lateral", "Seitenleiste einblenden"}
	set viewMenus to {"View", "Présentation", "Affichage", "Vista", "Darstellung"}
	tell application "System Events"
		tell process "Maps"
			repeat with vm in viewMenus
				repeat with si in showItems
					try
						click menu item si of menu 1 of menu bar item vm of menu bar 1
						return
					end try
				end repeat
			end repeat
		end tell
	end tell
end showSidebar

-- Click the "Guides" entry in the sidebar to open the Library popover.
on openGuidesSection()
	set sidebarLabels to {"Guides", "Itinéraires", "Repères", "Guías", "Führer"}
	tell application "System Events"
		tell process "Maps"
			set hit to missing value
			try
				set els to entire contents of window 1
				repeat with e in els
					try
						set d to description of e
						if d is not missing value then
							set ds to d as text
							if sidebarLabels contains ds then
								set hit to contents of e
								exit repeat
							end if
						end if
					end try
				end repeat
			end try
			if hit is not missing value then
				my clickElement(hit)
				delay 2
			end if
		end tell
	end tell
end openGuidesSection

---------------------------------------------------------------------- add flow

-- Click the guide row whose description starts with "<guideName>, ".
on openGuideByName(guideName)
	set prefix to guideName & ","
	tell application "System Events"
		tell process "Maps"
			set target to missing value
			repeat with attempt from 1 to 10
				try
					set els to entire contents of window 1
					repeat with e in els
						try
							set r to role of e
						on error
							set r to ""
						end try
						if r is "AXButton" then
							try
								set d to description of e
								if d is not missing value then
									set ds to d as text
									if (length of ds) > (length of prefix) then
										if (text 1 thru (length of prefix) of ds) is prefix then
											set target to contents of e
											exit repeat
										end if
									end if
								end if
							end try
						end if
					end repeat
				end try
				if target is not missing value then exit repeat
				delay 1
			end repeat
			if target is missing value then
				error "add_to_guide: guide row not found for '" & guideName & "'"
			end if
			my clickElement(target)
		end tell
	end tell
end openGuideByName

-- Click the "+" button (description "Ajouter à la liste"). In the in-guide
-- view this opens the search sheet.
on clickAddToList()
	tell application "System Events"
		tell process "Maps"
			set candidate to missing value
			repeat with attempt from 1 to 10
				try
					set els to entire contents of window 1
					repeat with e in els
						try
							set r to role of e
						on error
							set r to ""
						end try
						if r is "AXButton" then
							try
								set d to description of e
								if d is not missing value and (d as text) is "Ajouter à la liste" then
									set candidate to contents of e
									exit repeat
								end if
							end try
						end if
					end repeat
				end try
				if candidate is not missing value then exit repeat
				delay 1
			end repeat
			if candidate is missing value then
				error "add_to_guide: '+' (Ajouter à la liste) button not found"
			end if
			my clickElement(candidate)
		end tell
	end tell
end clickAddToList

-- Locate the search field, type the query, wait for results, then click the
-- first (topmost) result.
on typeSearchAndAddFirst(placeQuery)
	set tf to my findSearchTextField()
	if tf is missing value then
		error "add_to_guide: search text field not found"
	end if
	tell application "System Events"
		tell process "Maps"
			try
				set focused of tf to true
			end try
			try
				click tf
			end try
			try
				keystroke "a" using {command down}
				key code 51 -- delete
			end try
		end tell
	end tell
	my pasteText(placeQuery)
	delay 2

	set sawAnyRows to false
	repeat with attempt from 1 to 80
		if (my countResultButtons()) > 0 then
			set sawAnyRows to true
			try
				my clickFirstAjouter(placeQuery)
				return
			on error
				delay 0.2
			end try
		end if
		delay 0.2
	end repeat

	if sawAnyRows then
		error "add_to_guide: could not click a stable 'ajouter' result for '" & placeQuery & "'"
	else
		error "add_to_guide: no search result with 'ajouter' button for '" & placeQuery & "'"
	end if
end typeSearchAndAddFirst

-- Re-enumerate the front window, collect every "ajouter" AXButton sorted
-- by vertical position, and click the topmost one. This avoids using any
-- cached element reference (which can yield -10000 if Maps re-rendered the
-- result list between collection and click).
on clickFirstAjouter(placeQuery)
	set btns to {}
	tell application "System Events"
		tell process "Maps"
			repeat with attempt from 1 to 5
				set btns to {}
				try
					set els to entire contents of window 1
					repeat with e in els
						try
							set r to role of e
						on error
							set r to ""
						end try
						if r is "AXButton" then
							try
								set d to description of e
								if d is not missing value and (d as text) is "ajouter" then
									try
										set p to position of e
										set end of btns to {contents of e, item 2 of p}
									end try
								end if
							end try
						end if
					end repeat
				end try
				if (count of btns) = 0 then
					delay 1
				else
					set btns to my sortByY(btns)
					set targetBtn to item 1 of item 1 of btns
					try
						my clickElement(targetBtn)
						return
					on error
						delay 1
					end try
				end if
			end repeat
			error "add_to_guide: could not click 'ajouter' button for '" & placeQuery & "'"
		end tell
	end tell
end clickFirstAjouter

-- In-place insertion sort of {{ref, y}, ...} by y ascending.
on sortByY(lst)
	set n to count of lst
	if n ≤ 1 then return lst
	set out to lst
	repeat with i from 2 to n
		set cur to item i of out
		set j to i - 1
		repeat while j ≥ 1 and (item 2 of (item j of out)) > (item 2 of cur)
			set item (j + 1) of out to item j of out
			set j to j - 1
		end repeat
		set item (j + 1) of out to cur
	end repeat
	return out
end sortByY

-- Count the "ajouter" AXButtons currently visible in the front window. Used
-- to poll until search results have rendered.
on countResultButtons()
	set n to 0
	tell application "System Events"
		tell process "Maps"
			try
				set els to entire contents of window 1
				repeat with e in els
					try
						set r to role of e
					on error
						set r to ""
					end try
					if r is "AXButton" then
						try
							set d to description of e
							if d is not missing value and (d as text) is "ajouter" then
								set n to n + 1
							end if
						end try
					end if
				end repeat
			end try
		end tell
	end tell
	return n
end countResultButtons

-- Paste text via the clipboard. `keystroke` fails with -10000 on non-ASCII
-- characters (e.g. German umlauts), so route everything through Cmd-V.
on pasteText(s)
	set prevClip to ""
	try
		set prevClip to the clipboard
	end try
	set the clipboard to s
	delay 0.1
	set pasted to false
	tell application "System Events"
		tell process "Maps"
			repeat with attempt from 1 to 3
				try
					keystroke "v" using {command down}
					set pasted to true
					exit repeat
				on error
					delay 0.5
				end try
			end repeat
		end tell
	end tell
	if pasted is false then
		error "add_to_guide: failed to paste query text"
	end if
	delay 0.1
	try
		set the clipboard to prevClip
	end try
end pasteText

-- Find the search field in the search sheet. Description is "Plans d'Apple"
-- before focus, "champ de recherche" after focus.
on findSearchTextField()
	tell application "System Events"
		tell process "Maps"
			try
				set els to entire contents of window 1
				repeat with e in els
					try
						set r to role of e
					on error
						set r to ""
					end try
					if r is "AXTextField" then
						try
							set d to description of e
							if d is not missing value then
								set ds to d as text
								if ds is "Plans d’Apple" or ds is "Plans d'Apple" or ds is "champ de recherche" then
									return contents of e
								end if
							end if
						end try
					end if
				end repeat
				-- Fallback: first text field anywhere in window.
				repeat with e in els
					try
						set r to role of e
					on error
						set r to ""
					end try
					if r is "AXTextField" then return contents of e
				end repeat
			end try
		end tell
	end tell
	return missing value
end findSearchTextField

-- Click the sheet's "OK" button to confirm and dismiss.
on clickOK()
	tell application "System Events"
		tell process "Maps"
			set okBtn to missing value
			repeat with attempt from 1 to 10
				try
					set els to entire contents of window 1
					repeat with e in els
						try
							set r to role of e
						on error
							set r to ""
						end try
						if r is "AXButton" then
							try
								set d to description of e
								if d is not missing value and (d as text) is "OK" then
									set okBtn to contents of e
									exit repeat
								end if
							end try
						end if
					end repeat
				end try
				if okBtn is not missing value then exit repeat
				delay 0.5
			end repeat
			if okBtn is missing value then
				error "add_to_guide: OK button not found"
			end if
			my clickElement(okBtn)
		end tell
	end tell
end clickOK

---------------------------------------------------------------------- cleanup

-- Close any popover, sheet or place card, then hide the sidebar.
on closeAll()
	tell application "System Events"
		tell process "Maps"
			set frontmost to true
			repeat 3 times
				try
					key code 53 -- Escape
				end try
			end repeat
			set hideItems to {"Hide Sidebar", "Masquer la barre latérale", "Ocultar barra lateral", "Seitenleiste ausblenden"}
			set viewMenus to {"View", "Présentation", "Affichage", "Vista", "Darstellung"}
			repeat with vm in viewMenus
				repeat with hi in hideItems
					try
						click menu item hi of menu 1 of menu bar item vm of menu bar 1
						return
					end try
				end repeat
			end repeat
		end tell
	end tell
end closeAll

---------------------------------------------------------------------- search helpers

-- Poll until a descendant of window 1 has description `desc`.
on waitForLabel(desc, maxIterations)
	tell application "System Events"
		tell process "Maps"
			repeat with i from 1 to maxIterations
				try
					set els to entire contents of window 1
					repeat with e in els
						try
							set d to description of e
							if d is not missing value and (d as text) is desc then
								return true
							end if
						end try
					end repeat
				end try
				delay 1
			end repeat
		end tell
	end tell
	error "add_to_guide: timed out waiting for label '" & desc & "'"
end waitForLabel

-- Click an element, falling back to AXPress. Raises if both attempts fail
-- so the caller surfaces the real underlying AppleEvent error instead of
-- silently doing nothing.
on clickElement(el)
	set lastErr to ""
	tell application "System Events"
		try
			click el
			return true
		on error errMsg
			set lastErr to errMsg
		end try
		try
			perform action "AXPress" of el
			return true
		on error errMsg
			set lastErr to errMsg
		end try
	end tell
	error "add_to_guide: clickElement failed: " & lastErr
end clickElement
