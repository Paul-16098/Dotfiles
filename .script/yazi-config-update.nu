def tmp1 []: string -> string {
	path relative-to ~ | '~\' + $in | str replace --all '\' '\\'
}

def main []: nothing -> nothing {
	open AppData/Roaming/yazi/config/yazi.raw.toml --raw
	| str replace --all '{nu}' $"nu --config ($nu.config-path | tmp1) --env-config ($nu.env-path | tmp1)" # nu-lint-ignore: chained_str_transform
	| str replace --all '{bat-previewer}' 'bat -p -n --color always --terminal-width $env.w '
	| tee { print $in }
	#   | from toml
	| collect
	| save AppData/Roaming/yazi/config/yazi.toml --force

	chezmoi apply --no-tty ~/AppData/Roaming/yazi/config/yazi.toml

	open AppData/Roaming/yazi/config/theme.raw.toml
	| update filetype.rules {
		$env.LS_COLORS = (vivid generate catppuccin-mocha )
		cd .\.script\lsColorsToToml\
		pnpm run start | $"rules = [($in)]" | from toml | get rules
	}
	| collect
	| save AppData/Roaming/yazi/config/theme.toml --force
	chezmoi apply --no-tty ~/AppData/Roaming/yazi/config/theme.toml
}
