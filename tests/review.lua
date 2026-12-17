-- Offline example only. No game APIs, log files, identities or network access.
local function review(sample)
    if not sample.matched then return "unknown-attempt" end
    if not sample.access then return "notes-only" end
    if sample.gap or sample.count == nil then return "unknown" end
    return sample.count
end

assert(review({}) == "unknown-attempt")
assert(review({matched = true}) == "notes-only")
assert(review({matched = true, access = true, gap = true, count = 0}) == "unknown")
assert(review({matched = true, access = true}) == "unknown")
assert(review({matched = true, access = true, count = 0}) == 0)
assert(review({matched = true, access = true, count = 2}) == 2)
print("Synthetic review cases passed")
