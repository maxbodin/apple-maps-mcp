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
--   5. Click the first result's "ajouter" button.
--   6. Click "OK" to dismiss the sheet.
--   7. Close popovers, place cards and the sidebar.

on run argv
	if (count of argv) < 2 then error "add_to_guide: usage: <placeQuery> <guideName>"
	set placeQuery to item 1 of argv as text
	set guideName to item 2 of argv as text
	if placeQuery is "" then error "add_to_guide: empty place query"
	if guideName is "" then error "add_to_guide: empty guide name"

	my ensureMapsFront()
	my openGuidesSection()
	delay 0.01
	my openGuideByName(guideName)
	delay 0.02
	my clickAddToList()
	my waitForLabel("Enregistrer dans Guides", 20)
	my typeSearchAndAddFirst(placeQuery)
	delay 0.05
	my clickOK()
	delay 0.1
	my closeAll()
	return "ok:" & placeQuery & " -> " & guideName
end run

---------------------------------------------------------------------- entry helpers

-- Activate Maps, wait for window 1, and ensure the sidebar is visible.
on ensureMapsFront()
	tell application "Maps" to activate
	delay 0.02
	tell application "System Events"
		tell process "Maps"
			set frontmost to true
		end tell
		repeat with i from 1 to 30
			try
				if (exists window 1 of process "Maps") then exit repeat
			end try
			delay 0.02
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
						delay 0.02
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
			set hit to my findByLabel(window 1, sidebarLabels, 0, 30)
			if hit is not missing value then my clickElement(hit)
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
				delay 0.02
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
				delay 0.02
			end repeat
			if candidate is missing value then
				error "add_to_guide: '+' (Ajouter à la liste) button not found"
			end if
			my clickElement(candidate)
		end tell
	end tell
end clickAddToList

-- Locate the search field, type the query, wait for results, click the first
-- result's "ajouter" button.
on typeSearchAndAddFirst(placeQuery)
	tell application "System Events"
		tell process "Maps"
			set tf to my findSearchTextField()
			if tf is missing value then
				error "add_to_guide: search text field not found"
			end if
			try
				set focused of tf to true
			end try
			try
				click tf
			end try
			delay 0.02
			try
				keystroke "a" using {command down}
				delay 0.01
				key code 51 -- delete
				delay 0.01
			end try
			keystroke placeQuery
			delay 0.02 -- wait for results to populate

			set addBtn to missing value
			repeat with attempt from 1 to 20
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
									set addBtn to contents of e
									exit repeat
								end if
							end try
						end if
					end repeat
				end try
				if addBtn is not missing value then exit repeat
				delay 0.01
			end repeat
			if addBtn is missing value then
				error "add_to_guide: no search result with 'ajouter' button for '" & placeQuery & "'"
			end if
			my clickElement(addBtn)
		end tell
	end tell
end typeSearchAndAddFirst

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
				delay 0.02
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
				delay 0.02
			end repeat
			set hideItems to {"Hide Sidebar", "Masquer la barre latérale", "Ocultar barra lateral", "Seitenleiste ausblenden"}
			set viewMenus to {"View", "Présentation", "Affichage", "Vista", "Darstellung"}
			repeat with vm in viewMenus
				repeat with hi in hideItems
					try
						click menu item hi of menu 1 of menu bar item vm of menu bar 1
						delay 0.02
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
				delay 0.02
			end repeat
		end tell
	end tell
	error "add_to_guide: timed out waiting for label '" & desc & "'"
end waitForLabel

-- Bounded DFS that returns the first element whose accessible label matches
-- one of `candidates`.
on findByLabel(parent, candidates, depth, maxDepth)
	if depth > maxDepth then return missing value
	tell application "System Events"
		set kids to {}
		try
			set kids to UI elements of parent
		end try
		repeat with k in kids
			set lbl to my elementLabel(k)
			if lbl is not "" and (candidates contains lbl) then
				return contents of k
			end if
			set hit to my findByLabel(k, candidates, depth + 1, maxDepth)
			if hit is not missing value then return hit
		end repeat
	end tell
	return missing value
end findByLabel

-- Read the accessible label of an element.
on elementLabel(el)
	tell application "System Events"
		try
			set v to description of el
			if v is not missing value then
				set s to v as text
				if s is not "" then return s
			end if
		end try
		try
			set v to name of el
			if v is not missing value then
				set s to v as text
				if s is not "" then return s
			end if
		end try
		try
			set v to title of el
			if v is not missing value then
				set s to v as text
				if s is not "" then return s
			end if
		end try
		try
			set v to value of el
			if v is not missing value then
				set s to v as text
				if s is not "" then return s
			end if
		end try
	end tell
	return ""
end elementLabel

-- Click an element, falling back to AXPress.
on clickElement(el)
	tell application "System Events"
		try
			click el
			return true
		end try
		try
			perform action "AXPress" of el
			return true
		end try
	end tell
	return false
end clickElement
