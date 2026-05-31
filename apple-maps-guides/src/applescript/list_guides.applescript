-- list_guides.applescript
-- Returns a newline-separated list of existing Guide names in the macOS Maps app.
--
-- Flow:
--   1. Click "Guides" in the sidebar to open the Library popover.
--   2. Enumerate all descriptions in the front window via `entire contents`.
--   3. Close popovers, place cards and the sidebar.
--   4. Filter labels down to guide-row entries.

on run argv
	my ensureMapsFront()
	my openGuidesSection()
	delay 0.8
	set rawLabels to my collectAllLabels()
	my closeAll()
	set guideNames to my extractGuideNames(rawLabels)
	set AppleScript's text item delimiters to linefeed
	return guideNames as text
end run

---------------------------------------------------------------------- entry helpers

-- Activate Maps, wait for window 1, and ensure the sidebar is visible.
on ensureMapsFront()
	tell application "Maps" to activate
	delay 0.4
	tell application "System Events"
		tell process "Maps"
			set frontmost to true
		end tell
		repeat with i from 1 to 25
			try
				if (exists window 1 of process "Maps") then exit repeat
			end try
			delay 0.2
		end repeat
	end tell
	my showSidebar()
end ensureMapsFront

-- Click "Show Sidebar" in the View menu (no-op if already shown - the menu
-- item title flips to "Hide Sidebar" in that case and our click silently
-- fails). Locale-tolerant.
on showSidebar()
	set showItems to {"Show Sidebar", "Afficher la barre latérale", "Mostrar barra lateral", "Seitenleiste einblenden"}
	set viewMenus to {"View", "Présentation", "Affichage", "Vista", "Darstellung"}
	tell application "System Events"
		tell process "Maps"
			repeat with vm in viewMenus
				repeat with si in showItems
					try
						click menu item si of menu 1 of menu bar item vm of menu bar 1
						delay 0.3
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

---------------------------------------------------------------------- label collection

-- Collect every non-empty accessible description in the Maps front window
-- using `entire contents`. Slower per call than a bounded DFS but reliably
-- enumerates SwiftUI subtrees that recursive walkers miss.
on collectAllLabels()
	set acc to {}
	tell application "System Events"
		tell process "Maps"
			try
				set els to entire contents of window 1
				repeat with e in els
					try
						set d to description of e
						if d is not missing value then
							set s to d as text
							if s is not "" then set end of acc to s
						end if
					end try
				end repeat
			end try
		end tell
	end tell
	return acc
end collectAllLabels

-- Filter labels to guide-row entries. Each guide visible in the Maps Library
-- popover exposes itself as either:
--   (a) two consecutive static texts: "<Name>" then "<N> <unit>"
--   (b) a single combined static text:  "<Name>, <N> <unit>"
-- where <unit> is a localised "place" word (lieu(x), place(s), Ort(e), ...).
-- Python is used because regex + paired scanning is fiddly in pure AppleScript.
on extractGuideNames(labels)
	if (count of labels) is 0 then return {}
	set AppleScript's text item delimiters to linefeed
	set joined to labels as text
	set AppleScript's text item delimiters to ""
	set pyScript to "import re, sys
unit = r'(?:lieux?|places?|guides?|items?|élément|éléments|Karten?|Orte?)'
count_re = re.compile(r'^\\d+\\s+' + unit + r'$')
combined_re = re.compile(r'^(.+?),\\s+\\d+\\s+' + unit + r'$')
chrome = {
  'Guides', 'Itinéraires', 'Lieux', 'Lieux épinglés', 'Lieux enregistrés',
  'Ajouts récents', 'Repères', 'Places', 'Routes', 'Recents',
  'Recently Added', 'Saved Places', 'Pinned Places', 'Pinned',
  'Mes guides', 'My Guides',
}
labels = [l.strip() for l in sys.stdin.read().splitlines() if l.strip()]
seen, prev = [], None
for l in labels:
    m = combined_re.match(l)
    if m:
        name = m.group(1).strip()
        if name and name not in chrome and name not in seen:
            seen.append(name)
        prev = None
        continue
    if count_re.match(l):
        if prev and prev not in chrome and prev not in seen:
            seen.append(prev)
        prev = None
        continue
    prev = l
print('\\n'.join(seen))"
	set cmd to "/usr/bin/python3 -c " & quoted form of pyScript
	try
		set out to do shell script cmd & " <<'__AMG_EOF__'" & linefeed & joined & linefeed & "__AMG_EOF__"
	on error errMsg
		error "extractGuideNames python failure: " & errMsg
	end try
	if out is "" then return {}
	-- `do shell script` returns CR-separated text; normalise to LF first.
	set AppleScript's text item delimiters to (ASCII character 13)
	set parts to text items of out
	set AppleScript's text item delimiters to linefeed
	set normalised to parts as text
	set extracted to paragraphs of normalised
	set AppleScript's text item delimiters to ""
	set cleaned to {}
	repeat with x in extracted
		set s to x as text
		if s is not "" then set end of cleaned to s
	end repeat
	return cleaned
end extractGuideNames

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
				delay 0.15
			end repeat
			set hideItems to {"Hide Sidebar", "Masquer la barre latérale", "Ocultar barra lateral", "Seitenleiste ausblenden"}
			set viewMenus to {"View", "Présentation", "Affichage", "Vista", "Darstellung"}
			repeat with vm in viewMenus
				repeat with hi in hideItems
					try
						click menu item hi of menu 1 of menu bar item vm of menu bar 1
						delay 0.2
						return
					end try
				end repeat
			end repeat
		end tell
	end tell
end closeAll

---------------------------------------------------------------------- generic helpers

-- Bounded DFS that returns the first element whose accessible label matches
-- one of `candidates`. Also peeks one level deeper so that we can return the
-- clickable parent when the label sits on a grand-child static text.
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
			try
				set grandKids to UI elements of k
				repeat with gk in grandKids
					set glbl to my elementLabel(gk)
					if glbl is not "" and (candidates contains glbl) then
						return contents of k
					end if
				end repeat
			end try
			set hit to my findByLabel(k, candidates, depth + 1, maxDepth)
			if hit is not missing value then return hit
		end repeat
	end tell
	return missing value
end findByLabel

-- Read the accessible label of an element. In macOS Maps (SwiftUI), labels
-- live on the `description` attribute; `name`, `title`, and `value` are
-- almost always `missing value`. We must check `is not missing value` before
-- coercing to text (coercion yields the literal "missing value" string).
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
