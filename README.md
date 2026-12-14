# roblox-luau-utils

Small, dependency-free Luau utilities for Roblox games. Five modules you end up rewriting in every project, written once properly.

| Module | What it does |
|---|---|
| **Signal** | Fast custom events. Tables pass by reference. Errors in one handler don't break the others |
| **Cleanup** | Tracks connections, instances, threads and objects, then tears them all down in one call. No more leaks |
| **Timing** | `debounce`, `throttle`, per-player `cooldown`, and repeating `every` |
| **Retry** | Retries DataStore/HTTP calls with exponential backoff |
| **TableUtil** | `deepCopy`, `reconcile` (for saved data), `shuffle`, `keys`, `count`, `weightedPick` (loot tables) |

## Install

### Wally
```toml
[dependencies]
Utils = "thetaisnotapoohead/roblox-luau-utils@0.1.0"
```

### Manual
Download the repo, put the `src` folder in `ReplicatedStorage`, and rename it `Utils`.

### Rojo
`default.project.json` is included, so you can drop this repo in as a Rojo project.

## Usage

```lua
local Utils = require(game.ReplicatedStorage.Utils)
local Signal, Cleanup, Timing, Retry, TableUtil =
	Utils.Signal, Utils.Cleanup, Utils.Timing, Utils.Retry, Utils.TableUtil
```

### Signal
```lua
local roundEnded = Signal.new()

local conn = roundEnded:Connect(function(winner)
	print(winner.Name, "won!")
end)

roundEnded:Fire(player)
local winner = roundEnded:Wait() -- yields until the next Fire
conn:Disconnect()
```

### Cleanup
```lua
local cleanup = Cleanup.new()

cleanup:Add(part.Touched:Connect(onTouched))       -- disconnected
cleanup:Add(Instance.new("Highlight", character))  -- destroyed
cleanup:Add(task.delay(10, explode))               -- cancelled
cleanup:Add(function() print("round over") end)    -- called
cleanup:Add(myTween, "Cancel")                     -- custom method

cleanup:Clean() -- everything above, last added first
```

### Timing
```lua
-- Only save once the player stops changing settings for 2s
local saveSettings = Timing.debounce(function(settings)
	remote:FireServer(settings)
end, 2)

-- Gun can fire at most 4 times per second
local shoot = Timing.throttle(fireBullet, 0.25)

-- 5 second cooldown per player on the server
local canDash = Timing.cooldown(5)
DashRemote.OnServerEvent:Connect(function(player)
	if not canDash(player) then return end
	dash(player)
end)

-- Check for orphans every 30 seconds; stop is cleanup-safe
local stop = Timing.every(30, checkForOrphans)
cleanup:Add(stop)
```

### Retry
```lua
local ok, data = Retry.call(function()
	return PlayerStore:GetAsync(tostring(player.UserId))
end, {
	attempts = 5,
	baseDelay = 1, -- waits 1s, 2s, 4s, 8s between tries
	onRetry = function(attempt, err)
		warn("Load attempt", attempt, "failed:", err)
	end,
})
```

### TableUtil
```lua
local DEFAULT_DATA = { coins = 0, gems = 0, settings = { music = true } }

-- Old saves get any new fields added, existing values stay
local data = TableUtil.reconcile(loadedData or {}, DEFAULT_DATA)

local drop = TableUtil.weightedPick({ common = 70, rare = 25, legendary = 5 })
```

## Tests

`tests/spec.luau` covers every module. To run it in Studio, build the test place with Rojo:

```bash
rojo build test.project.json -o tests.rbxl
```

Open `tests.rbxl` and press Play. Results print in the Output window.

## Contributing

PRs welcome, see [CONTRIBUTING.md](CONTRIBUTING.md). Issues tagged **good first issue** are a good place to start.

## License

MIT
