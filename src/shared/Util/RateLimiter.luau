--!strict
-- Token bucket per key (usually a Player). Every remote handler checks one of these first.
local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type RateLimiter = typeof(setmetatable({} :: { rate: number, burst: number, buckets: { [any]: { tokens: number, last: number } } }, RateLimiter))

-- rate = tokens refilled per second, burst = bucket size
function RateLimiter.new(rate: number, burst: number): RateLimiter
	return setmetatable({ rate = rate, burst = burst, buckets = {} }, RateLimiter)
end

function RateLimiter.check(self: RateLimiter, key: any): boolean
	local now = os.clock()
	local b = self.buckets[key]
	if not b then
		b = { tokens = self.burst, last = now }
		self.buckets[key] = b
	end
	b.tokens = math.min(self.burst, b.tokens + (now - b.last) * self.rate)
	b.last = now
	if b.tokens >= 1 then
		b.tokens -= 1
		return true
	end
	return false
end

function RateLimiter.clear(self: RateLimiter, key: any)
	self.buckets[key] = nil
end

return RateLimiter
