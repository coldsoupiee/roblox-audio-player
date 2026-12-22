-- "task" on a simulated clock, so the test does not need to run in real time.
local sim = { now = 0 }
local sleeping = {}
function sim.spawn(f) local co = coroutine.create(f); assert(coroutine.resume(co)); return co end
function sim.wait(seconds)
	table.insert(sleeping, { co = coroutine.running(), at = sim.now + (seconds or 0) })
	coroutine.yield()
end
function sim.advance(dt)
	sim.now += dt
	for i = #sleeping, 1, -1 do
		if sleeping[i].at <= sim.now then
			local co = table.remove(sleeping, i).co
			assert(coroutine.resume(co))
		end
	end
end
return sim
