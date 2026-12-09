local ReplicatedStorage = game:GetService("ReplicatedStorage")

local results = require(ReplicatedStorage.Tests.spec)(require(ReplicatedStorage.Utils))

for _, failure in results.failures do
	warn("FAIL", failure)
end
print(string.format("roblox-luau-utils: %d passed, %d failed", results.passed, results.failed))
