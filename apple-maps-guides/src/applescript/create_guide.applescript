-- create_guide.applescript
-- Creates a new Guide in the macOS Maps app.
--
-- Flow:
--   1. Open the Guides / Library popover (click "Guides" in the sidebar).
--   2. Click the "+" button at the bottom of the guides list
--      (description: "Ajouter à la liste").
--   3. Wait for the "Nouveau guide" sheet, type the name into the text field.
--   4. Click the "OK" button (top-right of the sheet).
--   5. Close popovers, place cards and the sidebar.

on run argv
	if (count of argv) < 1 then error "create_guide: missing guide name argument"
	set guideName to item 1 of argv as text
	if guideName is "" then error "create_guide: empty guide name"

	my ensureMapsFront()
	my openGuidesSection()
	delay 0.02
	my clickAddToList()
	my waitForLabel("Nouveau guide", 20)
	my fillNameAndConfirm(guideName)
	delay 0.02
	my closeAll()
	return "ok:" & guideName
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
						delay 0.05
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

---------------------------------------------------------------------- create flow

-- Click the "+" button at the bottom of the Guides popover. We enumerate
-- `entire contents` (DFS over the SwiftUI tree often misses the button) and
-- pick the first AXButton whose description is "Ajouter à la liste".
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
				delay 0.05
			end repeat
			if candidate is missing value then
				error "create_guide: '+' button (Ajouter à la liste) not found"
			end if
			my clickElement(candidate)
		end tell
	end tell
end clickAddToList

-- Type the guide name into the new-guide sheet's text field and click OK.
on fillNameAndConfirm(guideName)
	tell application "System Events"
		tell process "Maps"
			set tf to my findTextField()
			if tf is missing value then
				error "create_guide: text field not found in sheet"
			end if
			try
				set focused of tf to true
			end try
			try
				click tf
			end try
			delay 0.02
			keystroke "a" using {command down}
			delay 0.02
			key code 51 -- delete
			delay 0.02
			keystroke guideName
			delay 0.02

			set okBtn to my findButtonByDescription("OK")
			if okBtn is missing value then
				error "create_guide: OK button not found"
			end if
			my clickElement(okBtn)
		end tell
	end tell
end fillNameAndConfirm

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
				delay 0.05
			end repeat
			set hideItems to {"Hide Sidebar", "Masquer la barre latérale", "Ocultar barra lateral", "Seitenleiste ausblenden"}
			set viewMenus to {"View", "Présentation", "Affichage", "Vista", "Darstellung"}
			repeat with vm in viewMenus
				repeat with hi in hideItems
					try
						click menu item hi of menu 1 of menu bar item vm of menu bar 1
						delay 0.05
						return
					end try
				end repeat
			end repeat
		end tell
	end tell
end closeAll

---------------------------------------------------------------------- search helpers

-- Find the first AXButton whose description matches `desc` anywhere in the
-- front window. Uses `entire contents` for SwiftUI reliability.
on findButtonByDescription(desc)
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
							if d is not missing value and (d as text) is desc then
								return contents of e
							end if
						end try
					end if
				end repeat
			end try
		end tell
	end tell
	return missing value
end findButtonByDescription

-- Find the first AXTextField anywhere in the front window.
on findTextField()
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
					if r is "AXTextField" then return contents of e
				end repeat
			end try
		end tell
	end tell
	return missing value
end findTextField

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
				delay 0.05
			end repeat
		end tell
	end tell
	error "create_guide: timed out waiting for label '" & desc & "'"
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

-- Read the accessible label of an element. In macOS Maps (SwiftUI), labels
-- live on `description`. Coercing `missing value` to text yields the literal
-- string "missing value", so we must explicitly check for it.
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
