-- Ports ~/.config/skhd/skhdrc and the yabai rules that settings.luau cannot express.
-- Settings already cover BSP (dwindle), gap 3, focus-follows-mouse, mouse-follows-focus,
-- inactive dimming, and the Option+H/J/K/L and Option+1-7 chords.

local wm = omniwm

local function rule(fields)
	local entry = {}
	for key, value in pairs(fields) do
		if value ~= nil then
			entry[key] = value
		end
	end
	wm.rule(entry)
end

-- yabai manage=off
local floating = {
	{ appNameSubstring = "SideNotes" },
	{ appNameSubstring = "Session" },
	{ appNameSubstring = "Slidepad" },
	{ bundleId = "com.apple.systempreferences" },
	{ bundleId = "com.apple.SystemSettings" },
	{ bundleId = "com.apple.calculator" },
	{ appNameSubstring = "Karabiner-Elements" },
	{ bundleId = "io.zsa.keymapp" },
	{ appNameSubstring = "qemu-system" },
	{ bundleId = "com.cloudflare.1dot1dot1dot1.macos" },
	{ appNameSubstring = "cloudflare WARP" },
}

for _, match in ipairs(floating) do
	match.layout = "float"
	rule(match)
end

-- yabai space assignments. Chrome and Ghostty are also set in settings.luau.
local placed = {
	{ bundleId = "com.tinyspeck.slackmacgap", assignToWorkspace = "1" },
	{ bundleId = "com.google.Chrome", assignToWorkspace = "2" },
	{ bundleId = "org.alacritty", assignToWorkspace = "3" },
	{ bundleId = "com.mitchellh.ghostty", assignToWorkspace = "3" },
	{ bundleId = "md.obsidian", assignToWorkspace = "4" },
}

for _, match in ipairs(placed) do
	match.layout = "tile"
	match.assignToWorkspaceForAllWindows = true
	rule(match)
end

-- yabai auto_balance: equalize after the tree gains or loses a window.
local function balance()
	wm.dispatch(wm.cmd.balanceSizes())
end

wm.on("window.open", balance)
wm.on("window.close", balance)
wm.on("window.minimize", balance)
wm.on("window.move_to_workspace", balance)

local function copyMembers(members)
	local copy = {}
	if type(members) ~= "table" then
		return copy
	end
	if #members > 0 then
		for index = 1, #members do
			copy[index] = members[index]
		end
		return copy
	end
	for _, id in pairs(members) do
		table.insert(copy, id)
	end
	return copy
end

local function parseTree(nodes, index)
	local node = nodes[index]
	if type(node) ~= "table" then
		return nil, index
	end
	if node.kind == "leaf" then
		return {
			kind = "leaf",
			members = copyMembers(node.members),
			active = node.active,
		}, index + 1
	end
	local first, afterFirst = parseTree(nodes, index + 1)
	local second, afterSecond = parseTree(nodes, afterFirst)
	if not first or not second then
		return nil, index
	end
	return {
		kind = "split",
		orientation = node.orientation,
		ratio = node.ratio,
		first = first,
		second = second,
	}, afterSecond
end

local function flatten(node, out)
	if node.kind == "leaf" then
		table.insert(out, {
			kind = "leaf",
			members = node.members,
			active = node.active,
		})
		return
	end
	table.insert(out, {
		kind = "split",
		orientation = node.orientation,
		ratio = node.ratio,
	})
	flatten(node.first, out)
	flatten(node.second, out)
end

-- yabai --rotate 270. OmniWM vertical splits put the first child at the bottom,
-- so the child swap is the visual clockwise quarter-turn, not a literal copy of
-- yabai's SPLIT_X / SPLIT_Y condition.
local function rotateClockwise(node)
	if node.kind == "leaf" then
		return node
	end
	local first = rotateClockwise(node.first)
	local second = rotateClockwise(node.second)
	if node.orientation == "horizontal" then
		local ratio = 2 - (node.ratio or 1)
		if ratio < 0 then
			ratio = 0
		elseif ratio > 2 then
			ratio = 2
		end
		return {
			kind = "split",
			orientation = "vertical",
			ratio = ratio,
			first = second,
			second = first,
		}
	end
	return {
		kind = "split",
		orientation = "horizontal",
		ratio = node.ratio,
		first = first,
		second = second,
	}
end

local function mirror(node, axis)
	if node.kind == "leaf" then
		return node
	end
	local first = mirror(node.first, axis)
	local second = mirror(node.second, axis)
	local swap = (axis == "y" and node.orientation == "horizontal")
		or (axis == "x" and node.orientation == "vertical")
	if swap then
		first, second = second, first
	end
	return {
		kind = "split",
		orientation = node.orientation,
		ratio = node.ratio,
		first = first,
		second = second,
	}
end

local function replaceTree(ctx, transform)
	local tree = ctx.dwindle
	if type(tree) ~= "table" or type(tree.nodes) ~= "table" or tree.nodes[1] == nil then
		wm.notify("Rotate and mirror need a Dwindle layout")
		return
	end
	local root = parseTree(tree.nodes, 1)
	if not root then
		wm.notify("Could not read the Dwindle tree")
		return
	end
	local nodes = {}
	flatten(transform(root), nodes)
	wm.dispatch("dwindle", "replace", {
		workspaceId = tree.workspaceId,
		revision = tree.revision,
		preselect = tree.preselect,
		nodes = nodes,
	})
end

local function each(list, visit)
	if type(list) ~= "table" then
		return
	end
	if #list > 0 then
		for index = 1, #list do
			visit(list[index])
		end
		return
	end
	for _, item in pairs(list) do
		visit(item)
	end
end

local function findWindow(ctx, id)
	local found = nil
	each(ctx.windows, function(window)
		if window.id == id then
			found = window
		end
	end)
	return found
end

local function findMonitor(ctx, idOrName, preferCurrent)
	local found = nil
	each(ctx.monitors, function(monitor)
		if preferCurrent and monitor.current then
			found = monitor
		elseif idOrName and (monitor.id == idOrName or monitor.name == idOrName) then
			found = monitor
		end
	end)
	return found
end

local function frameOf(monitor)
	if not monitor then
		return nil
	end
	return monitor.workingFrame or monitor.visibleFrame or monitor.frame
end

-- yabai --toggle float --grid 4:4:1:1:2:2 centers a half-size window.
local function toggleFloat(ctx)
	local window = findWindow(ctx, ctx.windowId)
	local floating = window and (window.floating or window.mode == "floating")
	wm.dispatch(wm.cmd.toggleFocusedWindowFloating())
	if floating or not window then
		return
	end
	local monitor = findMonitor(ctx, window.monitor, false) or findMonitor(ctx, nil, true)
	local frame = frameOf(monitor)
	if not frame then
		return
	end
	wm.dispatch("window", "set-floating-frame", window.id, {
		x = frame.x + frame.width * 0.25,
		y = frame.y + frame.height * 0.25,
		width = frame.width * 0.5,
		height = frame.height * 0.5,
	})
end

local function workspacesOnMonitor(ctx, monitorId)
	local list = {}
	each(ctx.workspaces, function(ws)
		if ws.monitor == monitorId and ws.number then
			table.insert(list, ws)
		end
	end)
	table.sort(list, function(a, b)
		return a.number < b.number
	end)
	return list
end

local function currentWorkspace(ctx)
	local named = nil
	local current = nil
	each(ctx.workspaces, function(ws)
		if ws.current then
			current = ws
		end
		if ws.name == ctx.workspace then
			named = ws
		end
	end)
	return current or named
end

-- yabai space --focus prev/next does not wrap. Move stays on this display.
local function moveWindowByWorkspace(ctx, delta)
	if not ctx.windowId then
		return
	end
	local current = currentWorkspace(ctx)
	if not current then
		return
	end
	local list = workspacesOnMonitor(ctx, current.monitor)
	local index = nil
	for i, ws in ipairs(list) do
		if ws.id == current.id or ws.name == current.name then
			index = i
			break
		end
	end
	local target = index and list[index + delta]
	if not target then
		return
	end
	wm.dispatch("window", "move-to-workspace", ctx.windowId, target.number or target.name)
end

-- y grows upward, matching yabai north/south.
local function focusDisplay(ctx, direction)
	local current = findMonitor(ctx, nil, true)
	local origin = frameOf(current)
	if not current or not origin then
		return
	end
	local originX = origin.x + origin.width / 2
	local originY = origin.y + origin.height / 2
	local best = nil
	local bestDistance = nil
	each(ctx.monitors, function(monitor)
		if monitor.id == current.id then
			return
		end
		local frame = frameOf(monitor)
		if not frame then
			return
		end
		local dx = (frame.x + frame.width / 2) - originX
		local dy = (frame.y + frame.height / 2) - originY
		local matches = (direction == "left" and dx < -1 and math.abs(dx) >= math.abs(dy))
			or (direction == "right" and dx > 1 and math.abs(dx) >= math.abs(dy))
			or (direction == "up" and dy > 1 and math.abs(dy) >= math.abs(dx))
			or (direction == "down" and dy < -1 and math.abs(dy) >= math.abs(dx))
		if not matches then
			return
		end
		local distance = dx * dx + dy * dy
		if not bestDistance or distance < bestDistance then
			best = monitor
			bestDistance = distance
		end
	end)
	if not best then
		return
	end
	local target = nil
	each(ctx.workspaces, function(ws)
		if ws.monitor == best.id or ws.monitor == best.name then
			if ws.visible or ws.current then
				target = ws
			elseif not target then
				target = ws
			end
		end
	end)
	if target then
		wm.dispatch("workspace", "focus-name", target.name)
	end
end

local function bind(chord, action, label, reads)
	wm.keymap.set(chord, action, { label = label, reads = reads })
end

bind("Option+W", wm.cmd.windowSwitcher("next", "active-workspace"), "Focus next window")
bind("Option+Shift+W", wm.cmd.windowSwitcher("previous", "active-workspace"), "Focus previous window")

bind("Option+P", wm.cmd.switchWorkspace("prev"), "Previous workspace")
bind("Option+N", wm.cmd.switchWorkspace("next"), "Next workspace")

-- macOS Mission Control desktop shortcuts. The system copies are turned off so
-- these reach OmniWM instead of an empty native Space.
for workspaceNumber = 1, 9 do
	bind("Control+" .. workspaceNumber, wm.cmd.switchWorkspace(workspaceNumber), "Desktop " .. workspaceNumber)
end
bind("Control+Shift+Left Arrow", function(ctx)
	moveWindowByWorkspace(ctx, -1)
end, "Move window to desktop left", { "workspaces", "details" })
bind("Control+Shift+Right Arrow", function(ctx)
	moveWindowByWorkspace(ctx, 1)
end, "Move window to desktop right", { "workspaces", "details" })
bind("Option+Shift+P", function(ctx)
	moveWindowByWorkspace(ctx, -1)
end, "Move window to previous workspace", { "workspaces", "details" })
bind("Option+Shift+N", function(ctx)
	moveWindowByWorkspace(ctx, 1)
end, "Move window to next workspace", { "workspaces", "details" })

bind("Option+Shift+H", wm.cmd.move("left"), "Warp west")
bind("Option+Shift+J", wm.cmd.move("down"), "Warp south")
bind("Option+Shift+K", wm.cmd.move("up"), "Warp north")
bind("Option+Shift+L", wm.cmd.move("right"), "Warp east")

bind("Option+Shift+R", function(ctx)
	replaceTree(ctx, rotateClockwise)
end, "Rotate layout clockwise", { "dwindle" })
bind("Option+Shift+Y", function(ctx)
	replaceTree(ctx, function(root)
		return mirror(root, "y")
	end)
end, "Mirror y-axis", { "dwindle" })
bind("Option+Shift+X", function(ctx)
	replaceTree(ctx, function(root)
		return mirror(root, "x")
	end)
end, "Mirror x-axis", { "dwindle" })
bind("Option+Shift+T", toggleFloat, "Toggle float", { "windows", "monitors", "frames", "details" })
bind("Option+Shift+S", wm.cmd.toggleColumnTabbed(), "Stack focused group")
bind("Option+Shift+D", wm.cmd.setWorkspaceLayout("dwindle"), "BSP layout")

bind("Control+Option+H", function(ctx)
	focusDisplay(ctx, "left")
end, "Focus display west", { "monitors", "workspaces", "frames", "details" })
bind("Control+Option+L", function(ctx)
	focusDisplay(ctx, "right")
end, "Focus display east", { "monitors", "workspaces", "frames", "details" })
bind("Control+Option+K", function(ctx)
	focusDisplay(ctx, "up")
end, "Focus display north", { "monitors", "workspaces", "frames", "details" })
bind("Control+Option+J", function(ctx)
	focusDisplay(ctx, "down")
end, "Focus display south", { "monitors", "workspaces", "frames", "details" })

bind("Control+Option+Shift+H", wm.cmd.moveToMonitor("left"), "Move window to display west")
bind("Control+Option+Shift+L", wm.cmd.moveToMonitor("right"), "Move window to display east")
bind("Control+Option+Shift+K", wm.cmd.moveToMonitor("up"), "Move window to display north")
bind("Control+Option+Shift+J", wm.cmd.moveToMonitor("down"), "Move window to display south")

bind("Option+T", wm.act.launch({ "/usr/bin/open", "-n", "-a", "Alacritty" }), "New Alacritty")
bind("Option+S", wm.act.openApp("com.tinyspeck.slackmacgap"), "Open Slack")
bind("Option+B", wm.act.openApp("com.google.Chrome"), "Open Chrome")
