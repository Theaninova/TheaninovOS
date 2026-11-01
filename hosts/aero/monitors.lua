hl.on("monitor.added", function(monitor)
	if monitor.name == "DP-1" then
		hl.monitor({
			output = "eDP-1",
			disabled = true,
		})
	end
end)
hl.on("monitor.removed", function(monitor)
	if monitor.name == "DP-1" then
		hl.monitor({
			output = "eDP-1",
			disabled = false,
		})
	end
end)
