local o = require("overseer")

o.register_template({
	name = "just yazi-config-update (watch)",
	desc = "Auto-saved from task: just yazi-config-update",
	builder = function(_)
		return {
			cmd = { "just", "yazi-config-update" },
			components = {
				{ "on_exit_set_status" },
				{
					"on_complete_notify",
					on_change = false,
					statuses = { "FAILURE", "SUCCESS" },
					system = "never",
				},
				{
					"on_complete_dispose",
					require_view = { "SUCCESS", "FAILURE" },
					statuses = { "SUCCESS", "FAILURE", "CANCELED" },
					timeout = 300,
				},
				{
					"restart_on_save",
					delay = 500,
					interrupt = true,
					mode = "autocmd",
					paths = {
						"./AppData/Roaming/yazi/config/yazi.raw.toml",
						"./AppData/Roaming/yazi/config/theme.raw.toml",
					},
				},
			},
			cwd = ".",
			metadata = {},
			name = "just yazi-config-update",
			strategy = {
				"jobstart",
				preserve_output = false,
				use_terminal = true,
			},
		}
	end,
})
o.run_task({ name = "just yazi-config-update (watch)" })
