--- this for debug
-- require("chronos"):setup({
-- 	enable = true,
-- 	notify_mode = "detailed", -- "summary" | "detailed"
-- 	detail_chunk_size = 12,
-- })


require("rclone"):setup()
---- 增強指令 ----
require("augment-command.config").setup({
	open_file_after_creation = true,
	smooth_scrolling = true,
	enter_archives = false
})
---- yatline ----
require("yatline"):setup({
	theme = require("yatline-catppuccin"):setup("macchiato"),

	total = { icon = "󰮍", fg = "yellow" },
	success = { icon = "", fg = "green" },
	failed = { icon = "", fg = "red" },

	header_line = {
		left = {
			section_a = {
				{ type = "line", custom = false, name = "tabs" },
			},
			section_b = {
			},
			section_c = {},
		},
		right = {
			section_a = {
				{ type = "coloreds", custom = false, name = "count",            params = { true, false } },
				{ type = "coloreds", custom = false, name = "task_states" },
				{ type = "string",   custom = false, name = "cursor_position" },
				{ type = "string",   custom = false, name = "cursor_percentage" },
			},
			section_b = {
				{ type = "string", custom = false, name = "search_query" },
				{ type = "string", custom = false, name = "filter_query" },
			},
			section_c = {},
		},
	},

	status_line = {
		left = {
			section_a = {
				{ type = "string", custom = false, name = "tab_mode" },
			},
			section_b = {
				{ type = "string", custom = false, name = "hovered_size" },
			},
			section_c = {
				{ type = "string",   custom = false, name = "hovered_path" },
				{ type = "coloreds", custom = false, name = "symlink" },
			},
		},
		right = {
			section_a = {
			},
			section_b = {
			},
			section_c = {
				{ type = "string",   custom = false, name = "hovered_mime" },
				{ type = "coloreds", custom = false, name = "permissions" },
			},
		},
	},
})
require("yatline-symlink"):setup()

--- mime-ext ---
require("mime-ext.local"):setup {
	-- 展開現有的檔案名稱資料庫（小寫），例如：
	with_files = {
	},

	-- 擴展現有的擴充資料庫（小寫），例如：
	with_exts = {
		nu = "text/x-nushell",
		nuon = "application/x-nuon"
	},

	-- Empty the default filename and extension databases,
	-- use only the custom ones configured with `with_files` and `with_exts`
	custom_only = true,

	-- 如果 MIME 類型不在檔案名稱和副檔名資料庫中，則回退到 Yazi 預設的 `mime.local` 插件，該插件使用 `file(1)`
	fallback_file1 = true,
}
require("mime-ext"):setup()
--- sopt ---
require('spot'):setup {
	metadata_section = {
		enable = true,
		hash_cmd = 'md5sum',      -- 其他哈希命令可能會更慢
		hash_filesize_limit = 150, -- 以 MB 為單位，設定 0 表示停用
		relative_time = true,     -- 2026-01-01 或 n 天前
		time_format = '%Y-%m-%d %H:%M', -- https://www.man7.org/linux/manpages/man3/strftime.3.html
		show_compression = true, ---@type boolean
	},
	plugins_section = {
		enable = true,
	},
	style = {
		section = 'green',
		key = 'reset',
		value = 'blue',
		colorize_metadata = false,
		height = 20,
		width = 60,
		key_length = 15,
	},
}
--- git ---
require("git"):setup()
--- sync_yanked ---
require("session"):setup {
	sync_yanked = true,
}
--- bookmark ---
-- local bookmarks = {}
-- for scheme, domains in pairs(vf) do
-- 	for domain, service in pairs(domains) do
-- 		ya.dbg(scheme, domain, service.kind)
-- 		if scheme == "rclone" then
-- 			table.insert(bookmarks, { tag = "[Auto]" .. scheme .. ": " .. domain, path = scheme .. "://" .. domain })
-- 		end
-- 	end
-- end
-- ya.dbg(bookmarks)
require("whoosh"):setup {
	keys = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ~/",
	-- bookmarks = bookmarks,
}
--- bat
require("bat"):setup({
	style = "numbers,changes",
	wrap = "character",
})

--- fchar
require('fchar'):setup {
	-- if true: f -> file, File, FILE
	insensitive = true,
	-- if true: f -> file, .file, @file, #file, ...file
	skip_symbols = false,
	-- if {"yazi-"}: f -> file, yazi-file
	skip_prefix = {},
	aliases = {},
	keys = { start = { "F", "j" } },
}
--- preview-git
require('preview-git'):setup()
--- preview-font
require('preview-font'):setup {}

require("zoxide"):setup {
	update_db = true,
}
