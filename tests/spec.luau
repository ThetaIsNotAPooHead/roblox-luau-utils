--!nonstrict
--[[
	Test suite. Runs inside Roblox (Studio command bar, a Script, or run-in-roblox).
	Usage:
		local results = require(path.to.tests.spec)(require(path.to.RobloxLuauUtils))
		print(results.passed, "passed,", results.failed, "failed")
]]

return function(Utils)
	local Signal, Cleanup, Timing, Retry, TableUtil =
		Utils.Signal, Utils.Cleanup, Utils.Timing, Utils.Retry, Utils.TableUtil

	local passed, failed, failures = 0, 0, {}

	local function test(name: string, fn: () -> ())
		local ok, err = pcall(fn)
		if ok then
			passed += 1
		else
			failed += 1
			table.insert(failures, name .. ": " .. tostring(err))
		end
	end

	local function eq(actual, expected, label)
		if actual ~= expected then
			error(string.format("%s: expected %s, got %s", label or "value", tostring(expected), tostring(actual)), 2)
		end
	end

	-- Signal ---------------------------------------------------------------
	test("Signal fires connected handlers with args", function()
		local s = Signal.new()
		local got
		s:Connect(function(a, b)
			got = a + b
		end)
		s:Fire(2, 3)
		eq(got, 5)
	end)

	test("Signal passes tables by reference", function()
		local s = Signal.new()
		local t = {}
		local got
		s:Connect(function(v)
			got = v
		end)
		s:Fire(t)
		eq(got, t)
	end)

	test("Signal Disconnect stops handler", function()
		local s = Signal.new()
		local count = 0
		local c = s:Connect(function()
			count += 1
		end)
		s:Fire()
		c:Disconnect()
		s:Fire()
		eq(count, 1)
		eq(c.Connected, false)
	end)

	test("Signal Once fires only once", function()
		local s = Signal.new()
		local count = 0
		s:Once(function()
			count += 1
		end)
		s:Fire()
		s:Fire()
		eq(count, 1)
	end)

	test("Signal handler error doesn't stop others", function()
		local s = Signal.new()
		local ran = false
		s:Connect(function()
			error("boom")
		end)
		s:Connect(function()
			ran = true
		end)
		s:Fire()
		eq(ran, true)
	end)

	test("Signal disconnecting during Fire is safe", function()
		local s = Signal.new()
		local count = 0
		local c2
		s:Connect(function()
			count += 1
			c2:Disconnect()
		end)
		c2 = s:Connect(function()
			count += 100
		end)
		s:Fire()
		eq(count, 1)
	end)

	test("Signal Wait yields until Fire", function()
		local s = Signal.new()
		local got
		task.spawn(function()
			got = s:Wait()
		end)
		eq(got, nil, "before fire")
		s:Fire("hi")
		eq(got, "hi", "after fire")
	end)

	test("Signal DisconnectAll", function()
		local s = Signal.new()
		local count = 0
		local c = s:Connect(function()
			count += 1
		end)
		s:DisconnectAll()
		s:Fire()
		eq(count, 0)
		eq(c.Connected, false)
	end)

	-- Cleanup --------------------------------------------------------------
	test("Cleanup calls functions in reverse order", function()
		local order = {}
		local c = Cleanup.new()
		c:Add(function()
			table.insert(order, 1)
		end)
		c:Add(function()
			table.insert(order, 2)
		end)
		c:Clean()
		eq(order[1], 2)
		eq(order[2], 1)
	end)

	test("Cleanup handles connections, instances, objects", function()
		local c = Cleanup.new()
		local s = Signal.new()
		local conn = c:Add(s:Connect(function() end))
		local folder = c:Add(Instance.new("Folder"))
		local bindable = Instance.new("BindableEvent")
		local rbxConn = c:Add(bindable.Event:Connect(function() end))
		local destroyed = false
		c:Add({
			Destroy = function()
				destroyed = true
			end,
		})
		c:Clean()
		eq(conn.Connected, false, "signal conn")
		eq(rbxConn.Connected, false, "rbx conn")
		eq(destroyed, true, "object")
		local ok = pcall(function()
			folder.Parent = workspace
		end)
		eq(ok, false, "instance destroyed (parent locked)")
		bindable:Destroy()
	end)

	test("Cleanup custom method name", function()
		local c = Cleanup.new()
		local stopped = false
		c:Add({
			Stop = function()
				stopped = true
			end,
		}, "Stop")
		c:Clean()
		eq(stopped, true)
	end)

	test("Cleanup cancels threads", function()
		local c = Cleanup.new()
		local reached = false
		c:Add(task.delay(0.05, function()
			reached = true
		end))
		c:Clean()
		task.wait(0.1)
		eq(reached, false)
	end)

	test("Cleanup Remove untracks item", function()
		local c = Cleanup.new()
		local called = false
		local fn = function()
			called = true
		end
		c:Add(fn)
		eq(c:Remove(fn), true)
		c:Clean()
		eq(called, false)
	end)

	test("Cleanup keeps going after an error, then rethrows", function()
		local c = Cleanup.new()
		local ran = false
		c:Add(function()
			ran = true
		end)
		c:Add(function()
			error("fail")
		end)
		local ok = pcall(function()
			c:Clean()
		end)
		eq(ok, false, "rethrew")
		eq(ran, true, "other item still cleaned")
	end)

	-- Timing ---------------------------------------------------------------
	local realClock = Timing.clock
	local fakeNow = 0
	Timing.clock = function()
		return fakeNow
	end

	test("Timing.throttle limits calls", function()
		fakeNow = 0
		local count = 0
		local f = Timing.throttle(function()
			count += 1
		end, 1)
		eq(f(), true)
		eq(f(), false)
		fakeNow = 0.5
		eq(f(), false)
		fakeNow = 1.01
		eq(f(), true)
		eq(count, 2)
	end)

	test("Timing.cooldown is per key", function()
		fakeNow = 0
		local canUse = Timing.cooldown(5)
		local a, b = {}, {}
		eq(canUse(a), true)
		eq(canUse(a), false)
		eq(canUse(b), true)
		fakeNow = 5.1
		eq(canUse(a), true)
	end)

	Timing.clock = realClock

	test("Timing.debounce runs once after calls stop", function()
		local calls, last = 0, nil
		local f = Timing.debounce(function(v)
			calls += 1
			last = v
		end, 0.05)
		f(1)
		f(2)
		f(3)
		eq(calls, 0, "not yet")
		task.wait(0.15)
		eq(calls, 1, "once")
		eq(last, 3, "last args")
	end)

	test("Timing.every repeats until stopped", function()
		local calls = 0
		local stop = Timing.every(0.03, function()
			calls += 1
		end)
		task.wait(0.12)
		eq(calls >= 2, true, "repeats")
		stop()
		local stopped = calls
		task.wait(0.08)
		eq(calls, stopped, "stops")
		eq(pcall(stop), true, "stop is idempotent")
	end)

	-- Retry ----------------------------------------------------------------
	test("Retry succeeds after failures", function()
		local tries = 0
		local retried = 0
		local ok, value = Retry.call(function()
			tries += 1
			if tries < 3 then
				error("nope")
			end
			return "data"
		end, {
			attempts = 5,
			baseDelay = 0,
			onRetry = function()
				retried += 1
			end,
		})
		eq(ok, true)
		eq(value, "data")
		eq(tries, 3)
		eq(retried, 2)
	end)

	test("Retry returns false and last error", function()
		local ok, err = Retry.call(function()
			error("always", 0)
		end, { attempts = 2, baseDelay = 0 })
		eq(ok, false)
		eq(err, "always")
	end)

	test("Retry returns multiple values", function()
		local ok, a, b = Retry.call(function()
			return 1, 2
		end)
		eq(ok, true)
		eq(a, 1)
		eq(b, 2)
	end)

	-- TableUtil ------------------------------------------------------------
	test("TableUtil.deepCopy copies nested and cycles", function()
		local original = { a = { b = 1 } }
		original.self = original
		local copy = TableUtil.deepCopy(original)
		eq(copy ~= original, true, "new table")
		eq(copy.a ~= original.a, true, "nested new")
		eq(copy.a.b, 1)
		eq(copy.self, copy, "cycle preserved")
	end)

	test("TableUtil.reconcile fills missing keys only", function()
		local saved = { coins = 50, settings = { music = false } }
		local defaults = { coins = 0, gems = 0, settings = { music = true, sfx = true } }
		local result = TableUtil.reconcile(saved, defaults)
		eq(result.coins, 50)
		eq(result.gems, 0)
		eq(result.settings.music, false)
		eq(result.settings.sfx, true)
		eq(saved.gems, nil, "input untouched")
	end)

	test("TableUtil.shuffle keeps all items", function()
		local arr = TableUtil.shuffle({ 1, 2, 3, 4, 5 }, Random.new(42))
		table.sort(arr)
		eq(table.concat(arr, ","), "1,2,3,4,5")
	end)

	test("TableUtil.keys and count", function()
		local d = { x = 1, y = 2, z = 3 }
		eq(#TableUtil.keys(d), 3)
		eq(TableUtil.count(d), 3)
	end)

	test("TableUtil.weightedPick respects weights", function()
		local rng = Random.new(1)
		eq(TableUtil.weightedPick({ only = 1, never = 0 }, rng), "only")
		eq(TableUtil.weightedPick({ a = 0 }, rng), nil)
		local hits = { common = 0, rare = 0 }
		for _ = 1, 2000 do
			local k = TableUtil.weightedPick({ common = 9, rare = 1 }, rng)
			hits[k] += 1
		end
		eq(hits.common > hits.rare * 4, true, "common picked far more")
	end)

	return { passed = passed, failed = failed, failures = failures }
end
