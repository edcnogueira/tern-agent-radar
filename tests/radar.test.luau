local radar = require("../radar")

local failures = 0
local function check(name: string, got: any, want: any)
	if got ~= want then
		failures += 1
		print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
	end
end

local function agent(pane: number, state: string, extra: { [string]: any }?): any
	local a: { [string]: any } = { pane = pane, state = state, cwd = "/w/p" .. pane, session = 1, tab = 10, alive = true }
	for k, v in extra or {} do
		a[k] = v
	end
	return a
end

local function model(agents: { any }, memory: any, opts: { [string]: any }?): any
	local o = opts or {}
	return radar.build({
		agents = agents,
		memory = memory,
		sessions = o.sessions or { { id = 1, name = "setare" }, { id = 2, name = "kodacoda" } },
		positions = o.positions or { [10] = 1, [20] = 2 },
		branches = o.branches or {},
		focused = o.focused,
		now = o.now or 1000,
		group = o.group or "status",
		filter = o.filter,
	})
end

local function kinds(m: any): string
	local out = {}
	for _, s in m.sections do
		for _, r in s.rows do
			table.insert(out, r.pane .. ":" .. r.kind)
		end
	end
	return table.concat(out, " ")
end

-- A turn that ends while you look elsewhere shows as done until you focus the pane.
do
	local mem = {}
	radar.observe(mem, { agent(1, "working") }, nil, 100)
	radar.observe(mem, { agent(1, "idle") }, nil, 200)
	check("done unseen", kinds(model({ agent(1, "idle") }, mem)), "1:done")
	check("see changes", radar.see(mem, 1), true)
	check("see again", radar.see(mem, 1), false)
	check("done seen is idle", kinds(model({ agent(1, "idle") }, mem)), "1:idle")
end

-- A turn that ends on the focused pane is already seen.
do
	local mem = {}
	radar.observe(mem, { agent(1, "working") }, 1, 100)
	radar.observe(mem, { agent(1, "idle") }, 1, 200)
	check("focused end is seen", kinds(model({ agent(1, "idle") }, mem)), "1:idle")
end

-- An agent that was idle when first seen has no turn to report.
do
	local mem = {}
	radar.observe(mem, { agent(1, "idle") }, nil, 100)
	check("first sight idle", kinds(model({ agent(1, "idle") }, mem)), "1:idle")
end

-- agent_finished "failed" before or after the idle state marks the turn failed.
do
	local before = {}
	radar.observe(before, { agent(1, "working") }, nil, 100)
	radar.finished(before, 1, "failed", nil, 150)
	radar.observe(before, { agent(1, "idle") }, nil, 200)
	check("failed before idle", kinds(model({ agent(1, "idle") }, before)), "1:fail")

	local after = {}
	radar.observe(after, { agent(1, "working") }, nil, 100)
	radar.observe(after, { agent(1, "idle") }, nil, 200)
	radar.finished(after, 1, "failed", nil, 210)
	check("failed after idle", kinds(model({ agent(1, "idle") }, after)), "1:fail")

	-- Working again clears the ended turn.
	radar.observe(after, { agent(1, "working") }, nil, 300)
	check("working clears turn", kinds(model({ agent(1, "working") }, after)), "1:work")
	radar.observe(after, { agent(1, "idle") }, nil, 400)
	check("next turn done", kinds(model({ agent(1, "idle") }, after)), "1:done")
end

-- "closed"/"exited" results don't invent a turn.
do
	local mem = {}
	radar.observe(mem, { agent(1, "idle") }, nil, 100)
	radar.finished(mem, 1, "closed", nil, 150)
	check("closed ignored", kinds(model({ agent(1, "idle") }, mem)), "1:idle")
end

-- Entering waiting_input asks for a toast, except on the focused pane.
do
	local mem = {}
	radar.observe(mem, { agent(1, "working"), agent(2, "working") }, 2, 100)
	local w = radar.observe(mem, { agent(1, "waiting_input"), agent(2, "waiting_input") }, 2, 200)
	check("toast count", #w, 1)
	check("toast pane", w[1], 1)
	local again = radar.observe(mem, { agent(1, "waiting_input"), agent(2, "waiting_input") }, nil, 300)
	check("toast once per wait", #again, 0)
end

-- Gone panes are forgotten.
do
	local mem = {}
	radar.observe(mem, { agent(1, "idle"), agent(2, "idle") }, nil, 100)
	radar.observe(mem, { agent(2, "idle") }, nil, 200)
	check("forgotten", mem["1"], nil)
end

-- Order: waiting (oldest first), working (longest first), done (newest first), idle, exited.
do
	local mem = {}
	local t0 = { agent(1, "idle"), agent(2, "idle"), agent(3, "idle"), agent(4, "idle"), agent(5, "idle"), agent(6, "idle"), agent(7, "idle") }
	radar.observe(mem, t0, nil, 0)
	radar.observe(mem, {
		agent(1, "working"), agent(2, "working"), agent(3, "working"), agent(4, "working"),
		agent(5, "idle"), agent(6, "idle"), agent(7, "idle"),
	}, nil, 10)
	radar.observe(mem, {
		agent(1, "waiting_input"), agent(2, "working"), agent(3, "working"), agent(4, "working"),
		agent(5, "idle"), agent(6, "idle"), agent(7, "idle"),
	}, nil, 20)
	radar.observe(mem, {
		agent(1, "waiting_input"), agent(2, "waiting_input"), agent(3, "idle"), agent(4, "working"),
		agent(5, "idle"), agent(6, "idle"), agent(7, "idle"),
	}, nil, 30)
	local now = {
		agent(1, "waiting_input"), agent(2, "waiting_input"), agent(3, "idle"), agent(4, "idle"),
		agent(5, "working"), agent(6, "idle"), agent(7, "exited", { alive = false }),
	}
	radar.observe(mem, now, nil, 40)
	local m = model(now, mem, { now = 100 })
	check("order", kinds(m), "1:wait 2:wait 5:work 4:done 3:done 6:idle 7:exited")
	check("counts wait", m.counts.wait, 2)
	check("counts work", m.counts.work, 1)
	check("counts done", m.counts.done, 2)
	check("counts idle", m.counts.idle, 2)
	check("idle folded", m.sections[#m.sections].folded, true)
	check("filter", kinds(model(now, mem, { now = 100, filter = "done" })), "4:done 3:done")
	check("age wait", m.sections[1].rows[1].age, "1m")
	check("age done", m.sections[3].rows[1].age, "1m ago")
end

-- Session grouping follows the session order and tints sessions with a waiting agent.
do
	local mem = {}
	local list = { agent(1, "idle", { session = 2, tab = 20 }), agent(2, "waiting_input", { session = 1 }), agent(3, "working", { session = 2, tab = 20 }) }
	radar.observe(mem, list, nil, 0)
	local m = model(list, mem, { group = "session" })
	check("session count", #m.sections, 2)
	check("session first", m.sections[1].label, "setare")
	check("session first tone", m.sections[1].tone, "warning")
	check("session second", m.sections[2].label, "kodacoda")
	check("session second tone", m.sections[2].tone, "muted")
	check("session rows", kinds(m), "2:wait 3:work 1:idle")
	check("sessions", m.sessions, 2)
	check("session where names the tab only", m.sections[2].rows[1].where, "tab 2")
end

-- Row text: name from cwd, where with tab position or parked, branch, messages.
do
	local mem = {}
	local list = {
		agent(1, "waiting_input", { cwd = "/work/api/", last_message = "\n  Allow migrate?  \nmore" }),
		agent(2, "idle", { parked = true, tab = 77 }),
		agent(3, "working", { delivery_error = "omp needs updating" }),
		agent(4, "waiting_input", { session = 99, tab = 77 }),
	}
	radar.observe(mem, list, nil, 0)
	local m = model(list, mem, { branches = { [1] = "PP-18/x" } })
	local by = {}
	for _, r in m.rows do
		by[r.pane] = r
	end
	check("name", by[1].name, "api")
	check("branch", by[1].branch, "PP-18/x")
	check("where tab", by[1].where, "setare › 1")
	check("headline", by[1].message, "Allow migrate?")
	check("where parked", by[2].where, "setare › parked")
	check("delivery error", by[3].message, "omp needs updating")
	check("delivery error flag", by[3].error, true)
	check("wait fallback", by[4].message, "Waiting for your input")
	check("unknown session", by[4].where, "")
end

do
	local mem = {}
	local list = {
		agent(1, "waiting_input", { cwd = "/w/api", last_message = "Allow migrate?" }),
		agent(2, "working", { cwd = "/w/web", session = 2, tab = 20, last_message = "Edit a.tsx" }),
		agent(3, "idle", { cwd = "/w/docs", parked = true }),
	}
	radar.observe(mem, list, nil, 0)
	local picks = radar.picks(model(list, mem, { group = "session", now = 300 }))
	check("pick order", picks[1].pane .. picks[2].pane .. picks[3].pane, "123")
	check("pick wait detail", picks[1].detail, "Allow migrate? · setare › 1 · 5m")
	check("pick work detail", picks[2].detail, "kodacoda › 2 · 5m · Edit a.tsx")
	check("pick parked detail", picks[3].detail, "setare › parked · 5m ago")
	check("pick groups", picks[1].group .. "/" .. picks[2].group .. "/" .. picks[3].group, "Needs you/Working/Idle")
	check("pick label", picks[1].label, "api")
end

do
	local mem = {}
	local list = {
		agent(1, "working", { cwd = "/a/api" }),
		agent(2, "working", { cwd = "/b/api" }),
		agent(3, "working", { cwd = "/c/api", session = 2, tab = 20 }),
		agent(4, "working", { cwd = "/d/api", session = 2, tab = 20 }),
		agent(5, "working", { cwd = "/w/web" }),
	}
	radar.observe(mem, list, nil, 0)
	local m = model(list, mem, { branches = { [1] = "main", [2] = "PP-18/x", [3] = "main", [4] = "main" } })
	local by = {}
	for _, p in radar.picks(m) do
		by[p.pane] = p.label
	end
	check("pick label by branch", by[2], "api · PP-18/x")
	check("pick label by location", by[1], "api · main · setare › 1")
	check("pick label by pane", by[3], "api · main · kodacoda › 2 · pane 3")
	check("pick label by pane too", by[4], "api · main · kodacoda › 2 · pane 4")
	check("pick label unique", by[5], "web")
end

do
	local mem = {}
	local list = { agent(1, "working", { cwd = "/a/api" }), agent(2, "working", { cwd = "/a/api", tab = 20 }) }
	radar.observe(mem, list, nil, 0)
	local picks = radar.picks(model(list, mem, { branches = { [1] = "main", [2] = "main" }, now = 60 }))
	check("pick same branch label", picks[1].label, "api · setare › 1")
	check("pick same branch label 2", picks[2].label, "api · setare › 2")
	check("pick located detail", picks[1].detail, "1m")
end

-- Titles say what an agent is on, unless they only repeat the row; the widget card lists the rows.
do
	local mem = {}
	local big = 9007199254740991
	local list = {
		agent(1, "waiting_input", { cwd = "/w/api", title = "  Fix login  " }),
		agent(2, "working", { cwd = "/w/api", title = "api" }),
		agent(3, "idle", { cwd = "/w/web", title = "omp", program = "omp", last_message = "Done." }),
		agent(big, "working", { cwd = "", title = "Shell agent" }),
	}
	radar.observe(mem, list, nil, 0)
	local m = model(list, mem, { now = 120 })
	local by = {}
	for _, r in m.rows do
		by[r.pane] = r
	end
	check("title", by[1].title, "Fix login")
	check("titled wait has no stock message", by[1].message, nil)
	check("title repeating the name", by[2].title, nil)
	check("title repeating the program", by[3].title, nil)
	check("title as the name", by[big].name, "Shell agent")
	check("title as the name, once", by[big].title, nil)
	check("pick label with title", radar.picks(m)[1].label, "api · Fix login")

	local card = radar.card(m)
	check("card rows", #card, 4)
	check("card wait", card[1].id .. "|" .. card[1].label .. "|" .. card[1].text .. "|" .. card[1].tone, "1|api · Fix login|needs you 2m|warn")
	check("card work", card[2].label .. "|" .. card[2].text .. "|" .. card[2].tone, "api|working 2m|accent")
	check("card id of a large pane", tonumber(card[3].id), big)
	check("card idle", card[4].text .. "|" .. card[4].tone, "idle 2m ago|muted")
	check("card button", card[1].actions[1].id, "go")

	local many = {}
	for i = 1, 40 do
		table.insert(many, agent(i, "working", { cwd = "/w/" .. string.rep("x", 300) }))
	end
	local capped = radar.card(model(many, {}))
	check("card keeps 32 rows", #capped, 32)
	check("card label within 200 characters", utf8.len(capped[1].label), 200)
end

-- The radar's place in a tab: [1 | [2 / [3 | 9]]], the radar is pane 9.
do
	local function leaf(pane: number): any
		return { pane = pane }
	end
	local function split(dir: string, ratio: number, first: any, second: any): any
		return { split = dir, ratio = ratio, first, second }
	end
	local function tab(ratio: number): any
		return split("right", 0.5, leaf(1), split("down", 0.3, leaf(2), split("right", ratio, leaf(3), leaf(9))))
	end
	local tree = tab(0.75)

	-- A width is the product of the side-by-side splits; stacked ones don't narrow a pane.
	local share, side = radar.share(tree, 9)
	check("share nested", share, 0.125)
	check("side at the right of its split", side, "left")
	share, side = radar.share(tree, 3)
	check("share first of a split", share, 0.375)
	check("side at the left of its split", side, "right")
	share, side = radar.share(tree, 2)
	check("share stacked is its column's", share, 0.5)
	check("side stacked is its column's", side, "left")
	check("share of a pane elsewhere", radar.share(tree, 7), nil)
	share, side = radar.share(split("down", 0.5, leaf(1), leaf(9)), 9)
	check("share full width", share, 1)
	check("no side at full width", side, nil)

	-- The dock target: the right edge, through the stack by way of the focused pane.
	check("edge follows focus down", radar.edge(tree, 3), 9)
	check("edge takes the top unfocused", radar.edge(tree, 1), 2)
	check("edge of one pane", radar.edge(leaf(4), nil), 4)

	-- A dragged divider keeps the shape; a pane leaving changes it.
	check("shape ignores ratios", radar.shape(tree), radar.shape(tab(0.6)))
	check("shape", radar.shape(tree), "(1|(2/(3|9)))")
	check("shape without a pane", radar.shape(split("right", 0.5, leaf(1), split("down", 0.3, leaf(2), leaf(9)))), "(1|(2/9))")
end

-- Helpers.
check("duration under a minute", radar.duration(59), "<1m")
check("duration minute boundary", radar.duration(60), "1m")
check("duration m", radar.duration(125), "2m")
check("duration h", radar.duration(7300), "2h")
check("duration d", radar.duration(200000), "2d")
check("cut short", radar.cut("abc", 5), "abc")
check("cut long", radar.cut("abcdef", 4), "abc…")
check("cut utf8", radar.cut("ãéíõú", 3), "ãé…")

if failures > 0 then
	error(failures .. " failed")
end
print("ok")
