local MAX_REST = 1 -- Seconds

--- Returns a function that makes `callback` run soon. However often it's called, the callback runs only
--- once for all of the calls since its last run, and it rests between two runs: for at least `min_rest`
--- seconds, and for `rest_factor` times as long as it took, so that slow work leaves time for the rest
--- of Studio.
return function(min_rest: number, rest_factor: number, callback: ()->()): ()->()
	local is_scheduled = false
	local next_run = 0

	return function()
		if is_scheduled then return end
		is_scheduled = true
		task.delay(math.max(next_run - os.clock(), 0), function()
			is_scheduled = false
			local start = os.clock()
			callback()
			local finish = os.clock()
			next_run = finish + math.clamp((finish - start) * rest_factor, min_rest, MAX_REST)
		end)
	end
end
