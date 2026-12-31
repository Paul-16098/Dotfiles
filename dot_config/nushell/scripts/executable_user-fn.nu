use std/log

const SELF = path self

# Edit this config.
export def "config user-fn" []: nothing -> nothing {
	run-external $env.config.buffer_editor ($SELF)
}

# whois wrapper to format output as a table
@complete external
export def --wrapped whois [
  --use-akae_re_api # use whois.akae.re API to get whois information
  --raw # if set, return raw output from whois-cli
  ...rest: string # a rest that to whois-cli
]: nothing -> table {
	if $use_akae_re_api {
		http get ( # nu-lint-ignore: catch_builtin_error_try
	  'https://whois.akae.re/api/whois?' + (
	    {
	      q: $rest.0
	    } | url build-query
	  )
	)
	} else if $raw {
		whois-cli ...$rest
	} else {
		let process_output = whois-cli --no-color ...$rest | complete
		if $process_output.exit_code != 0 {
			error make {
				msg: $"whois command failed with exit code ($process_output.exit_code)"
				label: {
					span: (metadata $rest).span
					text: $process_output.stderr
				}
				help: "try whois-cli --help for more information"
			}
		}

		log debug "Processing whois output"
		let raw_output = $process_output.stdout
		log debug $"raw whois output=($raw_output)"

		if "No entries found for the selected source(s)." in $raw_output {
			return $"(ansi red)($raw_output)(ansi reset)"
		}

		let normalized_output = $raw_output | str replace --regex `(>>> ([.\s\S]*))` ""
		log debug $"new whois output=($normalized_output)"
		log debug "Parsing whois output into table"

		let parsed_lines = $normalized_output
		| lines
		| where (str contains :)
		| str trim
		log debug $"parsed lines=($parsed_lines)"

		let parsed_pairs = $parsed_lines
		| parse "{k}: {v}"
		log debug $"parsed key-value pairs=($parsed_pairs)"

		let grouped = $parsed_pairs
		| group-by k --prune
		| update cells {|value|
	    if (($value | length) == 1) {
	      $value | get 0.v
	    } else {
	      $value | par-each --keep-order { $in.v }
	    }
	  }

		mut status_code_urls: table<"status codes": string, url: string> = []
		for $item in ($grouped."Domain Status"?) {
			let parts = $item | split row " "
			$status_code_urls ++= [["status codes", url]; [($parts | get 0), ($parts | get 1)]]
		}

		$grouped | merge {"Domain Status": $status_code_urls}
	}
}

# nu-lint-ignore: print_and_return_data
def app-update-job-list []: nothing -> table<name: string, fn: closure> {
	[
	[name fn];
	[
	  rust
	  { rustup up }
	]
	[
	  nushell
	  {
	    if (
	      gh api $"repos/nushell/nushell/compare/(version | get commit_hash)...HEAD" | from json | get files.filename
	      | any $it ends-with .rs
	    ) {
	      print --no-newline (char bel)
	      print "A new version of NuShell is available, updating."
	      start ~/.config/nushell/scripts/nu-selfupdate.ps1
	      exit --abort # nu-lint-ignore: exit_only_in_main
	    }
	  }
	]
	[
	carapace-selfupdate
	{
	  print --no-newline "now: "
	  carapace --version
	  let base = 'carapace --selfupdate nightly '
	  let date = $base | commandline complete | last --strict
	  let file = $base + $date | commandline complete | last --strict
	  if ($date | str trim) not-in (carapace --version) {
		print $"download ($file)"
		yes | run-external ($base + $date + $file | split row ' ')
		print --no-newline "new: "
		carapace --version
	  }
	}
	]
	[
	  update-kache
	  {
	    kache daemon stop

	    with-env {RUSTC_WRAPPER: '' KACHE_DISABLED: 1} {
	      cargo install-update kache --git
	    }
	    kache daemon start
	  }
	]
	[
	  cargo-packages
	  {
	    cargo install-update --all --git --filter=!name=nu --filter=!name=kache (
	      if $env.ZELLIJ? == '0' {
	        print --stderr "you are inside a zellij session not updata zellij"
	        "--filter=!name=zellij"
	      } else { "" }
	    ) ...(
	      $in.exclude? | default []
	      | par-each { $"--filter=!name=($in)" }
	    ) o+e>| lines | each { print $in } # nu-lint-ignore: each_nothing_to_for_loop
	  }
	]
	[
	  nu-plugins
	  {
	    for x in (glob ~/.cargo/bin/nu_*.exe) {
	      # nu-lint-ignore: redundant_nu_subprocess
	      if (nu -c $"plugin add ($x)" | complete | get exit_code) != 0 {
	        print $"(ansi red)Failed to apply: ($x)(ansi reset)"
	      } else {
	        print $"(ansi green)done: ($x)(ansi reset)"
	      }
	    }
	  }
	]
	[
	  generate-completions
	  {
	    mut s = ''
	    for app in [kache] {
	      $s += generate completions $app --source all
	    }
	    $s | save --force ($nu.user-autoload-dirs.0 | path join generate-completions.nu) # nu-lint-ignore: catch_builtin_error_try, unchecked_cell_path_index
	  }
	]
	[
	  atuin
	  {
	    atuin init --disable-ctrl-r --disable-ai nu | save --force ("~/.local/share/atuin/init.nu" | path expand) # nu-lint-ignore: catch_builtin_error_try
	  }
	]
	[
	  starship
	  {
	    starship init nu | save --force ($nu.user-autoload-dirs.0 | path join starship.nu) # nu-lint-ignore: catch_builtin_error_try, unchecked_cell_path_index
	  }
	]
	[
	  carapace
	  {
	    carapace _carapace nushell | save --force ($nu.user-autoload-dirs.0 | path join carapace.nu) # nu-lint-ignore: catch_builtin_error_try, unchecked_cell_path_index
	  }
	]
	[vlc {
	  const ARTIFACTS_BASE_URL = "https://artifacts.videolan.org/vlc/nightly-win64-llvm/"

	  let tmp_path = (mktemp --dry --suffix .exe)
	  print $"Downloading VLC nightly build to ($tmp_path)..."

	  let nig_path = http get $ARTIFACTS_BASE_URL | lines | parse r#'<td><a href="{url}">{date}/</a></td>'# | into datetime date --format %Y%m%d-%H%M | sort-by date | last | get url

	  print $"Resolved nightly path: ($nig_path)"

	  const CACHE_PATH = $nu.cache-dir | path join vlc-update-ver

	  if ($CACHE_PATH | path exists) {
		let cached_ver: string = open $CACHE_PATH | str trim
		print $"Current installed version: ($cached_ver)"
		if $cached_ver == $nig_path {
		  print "VLC is already up to date."
		  return
		}
	  }
	  print $"New version available: ($nig_path)"

	  let nig_url = $ARTIFACTS_BASE_URL + $nig_path
	  print $"Resolved nightly URL: ($nig_url)"

	  let ext = if $nu.os-info.name == windows { ".exe" } else { "" }

	  let nig_exe_path = http get $nig_url | lines | parse $'<td><a href="{url}">{name}($ext)</a></td>' | get 0
	  print $"Resolved nightly executable: ($nig_exe_path | get name)"

	  let nig_exe_url = $nig_url + ($nig_exe_path | get url)
	  print $"Resolved nightly executable URL: ($nig_exe_url)"
	  print "Starting download..."

	  let nig_sha_url = $nig_url + SHA512SUM

	  http get $nig_exe_url | save --progress --force $tmp_path
	  print "Download complete."

	  print $"Resolved nightly executable sha URL: ($nig_sha_url)"
	  let exp_sha = http get $nig_sha_url | decode utf-8 | lines | where $it ends-with $ext | first | split column --number 2 ' ' sha file | get 0.sha

	  let file_sha = open --raw $tmp_path | into binary | hash sha512

	  if $exp_sha != $file_sha {
		log critical $"($tmp_path): ($file_sha) not eq ($exp_sha), check ($nig_sha_url) and ($tmp_path) and ($nig_exe_url)"
	  } else {
		print "check sha complete."
	  }

	  start $tmp_path

	  $nig_path | str trim | save --force $CACHE_PATH
	}]
	[
	  yazi
	  {
	    let old = ya pkg list | lines | parse "\t{name} ({hash})"
	    ya pkg upgrade --discard o+e>| ignore
	    let new = ya pkg list | lines | parse "\t{name} ({hash})"
	    let diff = $old | difference $new | upsert new_hash {|row| $new | where name == $row.name | first | get hash }
	    print $"update ($diff | length) pkg:"
	    print $diff
	    rm ~/AppData/Roaming/yazi/config/plugins/piper.yazi/main.lua --permanent # nu-lint-ignore: catch_builtin_error_try
	    chezmoi apply ~/AppData/Roaming/yazi/config/plugins/piper.yazi/main.lua --force

	    open ~\AppData\Roaming\yazi\config\plugins\yatline.yazi\main.lua
	    | tee { rm ~\AppData\Roaming\yazi\config\plugins\yatline.yazi\main.lua --permanent }
	    | str replace --all spec.is_search spec.is_view # nu-lint-ignore: chained_str_transform
	    #
	    | str replace --all summary.total summary.total_tasks
	    | str replace --all summary.success summary.succeeded_tasks
	    | str replace --all summary.failed summary.failed_tasks
	    #
	    | save ~\AppData\Roaming\yazi\config\plugins\yatline.yazi\main.lua --force
	  }
	]
	[neovim { bob update }]
	[wsl { wsl --update }]
	[wsl-system { wsl --user root -- pacman -S -y -u --noconfirm }]
	[git { git update-git-for-windows --yes }]
	[uv-tools { uv tool upgrade --all }]
	[tldr { tldr --update }]
	[
	  'git repo'
	  {
	    for p in (
	      [
	        ~/tools/
	        ~/Documents/git/
	        ~\.config\nushell\scripts
	        ~\AppData\Local\RimSort\dbs\
	        `C:\Program Files (x86)\Steam\steamapps\common\Casualties Unknown Demo\CasualtiesUnknown_Data\Lang`
	      ] | path expand
	    ) {
	      cd $p
	      for gp in (glob **/.git) {
	        cd ($gp | path dirname | tee { print $in })
	        try { git pull --no-pause } catch { print $in.rendered }
	      }
	    }
	  }
	]
  ]
}

const APP_UPDATE_COMPLETE_EXCLUDE = []

# for each app update job, check if the update is enabled in the config before spawning the job, the config should be a record with app names as keys and a record with status on/off as values, e.g. {app-update-nu: {status: on}, app-update-rustup: {status: off}}
# nu-lint-ignore: dont_mix_different_effects
export def app-update [--dry-run(-n), --exclude(-e): list<string>@$APP_UPDATE_COMPLETE_EXCLUDE]: oneof<record, nothing> -> nothing {
	let cofg = $in | default {}
	let exclude: list<string> = $exclude | default [] # nu-lint-ignore: check_typed_flag_before_use

	use std-rfc/pb

	let job_list = app-update-job-list
	let job_list_len = $job_list | length
	for item in ($job_list | enumerate) {
		pb set-idx $item.index $job_list_len
		if $item.item.name in $exclude {
			continue
		}
		let this_cofg = $cofg | get --optional $item.item.name | default {}
		print --stderr $"----- ($item.item.name)"
		if $dry_run {
			print --stderr $"dry run: ($this_cofg) | (view source $item.item.fn)"
		} else {
			try {
				$this_cofg | do $item.item.fn
			} catch { print $in.rendered }
		}
	}
	pb clear

	use osc.nu osc777
	osc777 app-update "all task done."

	print "All updates completed."
	null
}

# highlight git log subject, reformat merge commit messages to include links to PRs and branches, also highlight common prefixes like feat:, fix:, etc. and version tags like v1.2.3
@category git
def git-log-subject-highlight [remote_url: string]: string -> string {
	# Merge pull request #ID from ...
	# nu-lint-ignore: chained_str_transform
	str replace --regex '(?i)Merge pull request #(?<id>\d+) from (?<from>.+)' {|id from|
	$"[PR (ansi green_bold)($"($remote_url)/pull/($id)" | ansi link --text $'#($id)')(ansi reset) from (ansi green_bold)($from)(ansi reset)]"
  }
	# nu-lint-ignore: chained_str_transform
	# Merge branch 'branch' of ...
	# Merge branch 'branch' of ... into 'dev'
	| str replace --regex "(?i)Merge branch '(?<branch>.+)' of (?<from>[^ ]+)(?: into (?<into_branch>.+))?" {|branch from into_branch|
	let branch_link = $"($remote_url)/tree/($branch)" | ansi link --text $branch
	let from_link = $from | str replace --regex ^ssh\.gitgud\.io: https://gitgud.io/ | ansi link --text $from

	if ($into_branch | is-not-empty) {
	  $"[Merge branch '(ansi green_bold)($branch_link)(ansi reset)' of (ansi green_bold)($from_link)(ansi reset) into (ansi green_bold)($"($remote_url)/tree/($into_branch)" | ansi link --text $into_branch)(ansi reset)]"
	} else {
	  $"[Merge branch '(ansi green_bold)($branch_link)(ansi reset)' of (ansi green_bold)($from_link)(ansi reset)]"
	}
  }
	# Merge branch 'branch' into 'from'
	# Merge branch 'branch' into from
	| str replace --regex "(?i)Merge branch '(?<branch>.+)' into '?(?<from>[^']+)'?$" {|branch from|
	$"[Merge branch '(ansi green_bold)($"($remote_url)/tree/($branch)" | ansi link --text $branch)(ansi reset)' into '(ansi green_bold)($"($remote_url)/tree/($from)" | ansi link --text $from)(ansi reset)']"
  }
	# Merge commit 'cc62c8f4f6cb164756e97efb3a001fd73976a053' into tw-dev
	| str replace --regex "(?i)Merge commit '(?<commit>.+)' into '?(?<branch>[^']+)'?$" {|commit branch|
	$"[Merge commit '(ansi green_bold)($"($remote_url)/commit/($commit)" | ansi link --text $commit)(ansi reset)' into '(ansi green_bold)($"($remote_url)/tree/($branch)" | ansi link --text $branch)(ansi reset)']"
  }
	# feat:, fix:, docs:, style:, refactor:, perf:, test:, chore:
	| str replace --all --regex "(?i)^(feat|fix|docs|style|refactor|perf|test|chore|imp|revert|bump)(\\(.*\\))?(:|：)" $"(ansi green_bold)$1(ansi reset)(ansi green_bold)$2(ansi reset):"
	# Vx.x.x
	| str replace --all --regex "(?i)^(v[\\d\\.]+(-beta\\d+)?)" $"(ansi blue)$0(ansi reset)"
	| str replace --all --regex "#\\d+" $"(ansi green_bold)$0(ansi reset)"
}

# use in git log wrapper
const NOREPLY_EMAIL = [@users.noreply.github.com @noreply.codeberg.org noreply@github.com]

# use in git log wrapper to format author_email and committer_email, if it's a noreply email, show as "noreply email" in dark gray italic, otherwise add mailto link to the email
def format-git-email [email: string]: nothing -> string {
	if ($NOREPLY_EMAIL | all {|suffix| not ($email | str ends-with $suffix) }) {
		$"mailto:($email)" | ansi link --text $email
	} else {
		$"(ansi dark_gray_italic)noreply email(ansi reset)"
	}
}

# git log wrapper to format output as a table
# 
# noreply email is filtered out
# merge commit messages are reformatted to include links
# commit messages are highlighted for common prefixes
# version tags are highlighted
# no sort
@complete external
@category git
export def --wrapped "git log" [
  # --query-git-plugin # if set, query the git plugin for commit body
  ...rest: string
]: nothing -> table {
	# use a rarely used unicode character sequence as the split string to avoid conflicts with commit messages, also this sequence is visually distinctive to make it easier to debug if the parsing goes wrong
	const S = "»¦«"

	let remote_url = git-remote_url

	^git log --pretty=$"%h($S)%s($S)%aN($S)%aE($S)%aI($S)%cN($S)%cE($S)%cI" ...$rest # nu-lint-ignore: remove_hat_not_builtin
	| lines
	| split column $S commit subject author_name author_email author_date committer_name committer_email committer_date
	| into datetime committer_date author_date --format %+
	# add links to author_email and committer_email if not a noreply email, otherwise show as "noreply email"
	| update author_email {
	format-git-email $in
  }
	| update committer_email {
	format-git-email $in
  }
	# if author_email or committer_email is empty, show as "N/A"
	| default $"(ansi dark_gray_italic)N/A(ansi reset)" author_email committer_email
	# highlight subject and add links to PRs and branches for merge commits
	| update subject { str trim | git-log-subject-highlight $remote_url }
}

# get git remote url and convert to https if it's an ssh url, also remove .git suffix
@category git
def git-remote_url []: nothing -> string {
	git config get remote.origin.url | complete | get stdout | str trim | str replace git@ssh.gitgud.io: https://gitgud.io/ | str replace --regex \.git$ ""
}

export-env {

	# $env.NO_TUI_GIT_PULL to disable the wrapper for specific repos, useful for repos with very large number of commits to pull where counting commits can be slow, or repos with non-standard remote names where resolving upstream can be complicated
	# {
	#   REMOTE_URL: ["<github.com/><own/>repo"]
	#   FULL_COMMIT_SUBJECT: ["FULL SUBJECT"]}
	#   COMMIT_SUBJECT: ["SUBJECT"]
	# }
	$env.NO_TUI_GIT_PULL = $env.NO_TUI_GIT_PULL? | default {
	  REMOTE_URL: []
	  FULL_COMMIT_SUBJECT: []
	  COMMIT_SUBJECT: []
	}
}

# git pull wrapper to show updated commits
# and add hooks for pre-pull and post-pull scripts if they exist in .git/hooks/pre-pull and .git/hooks/post-pull, also add options to skip hooks and skip pause, and add config to disable the wrapper for specific repos or specific commit subjects, if the pull includes commits with subjects that match the configured ones, skip the interactive prompt and directly pull, also handle the case when there is no tracking information for the current branch and show a helpful error message
@complete external
@category git
export def --wrapped "git pull" [
  --no-pause # if set, skip the interactive prompt and directly pull, useful for automation or when the user is confident about the changes being pulled
  --no-hooks # if set, skip running pre-pull and post-pull hooks
  ...rest: string
]: nothing -> nothing {
	def --wrapped pull-wrapped [...rest: string]: nothing -> nothing {
		if ("./.git/hooks/pre-pull" | path exists) and not $no_hooks {
			try {
				nu ./.git/hooks/pre-pull
			} catch {
				if not ($in.details.code == nu::shell::non_zero_exit_code) {
					error make --unspanned "pre-pull hook failed"
				}
			}
		}
		# nu-lint-ignore: remove_hat_not_builtin
		try { ^git pull ...$rest } catch {
			ignore | error make --unspanned "git pull failed"
		}
		if ("./.git/hooks/post-pull" | path exists) and not $no_hooks {
			try {
				nu ./.git/hooks/post-pull
			} catch {
				if not ($in.details.code == nu::shell::non_zero_exit_code) {
					error make --unspanned "post-pull hook failed"
				}
			}
		}
	}

	use std/log

	let remote_url = git-remote_url
	if (
	$env.NO_TUI_GIT_PULL.REMOTE_URL
	| any {|el| $remote_url ends-with $el }
  ) {
		print --stderr $"Repository '(ansi green_bold)($remote_url)(ansi reset)' is configured to skip the interactive pull wrapper. Running git pull with provided arguments..."
		pull-wrapped ...$rest
		return
	}

	# Fetch first so remote-tracking refs are fresh before we compare HEADs.
	let fetch_out = git fetch | complete
	log debug $"git fetch output: ($fetch_out)"
	if $fetch_out.exit_code != 0 {
		error make {
			msg: "git pull: Failed to fetch remote refs before pull"
			labels: [
				{
					text: "from this"
					span: (metadata $fetch_out).span
				}
			]
			inner: [
				{
					msg: out
					src: {
						name: 'git fetch'
						text: ($fetch_out | to json)
					}
					label: {
						text: this
						span: {
							start: 0
							end: ($fetch_out | to json | str length)
						}
					}
				}
			]
		}
	}

	let head_info = git rev-parse --verify HEAD | complete
	log debug $"git rev-parse HEAD output: ($head_info)"
	if $head_info.exit_code != 0 {
		print --stderr $"There is no tracking information for the current branch.
Please specify which branch you want to merge with.
See git-pull\(1) for details.

	('git pull <remote> <branch>' | nu-highlight)

If you wish to set tracking information for this branch you can do so with:

	('git branch --set-upstream-to=<remote>/<branch> ' + (git branch --show-current) | nu-highlight)\n"

		return
	}

	let current_branch_info = git branch --show-current | complete
	log debug $"git branch --show-current output: ($current_branch_info)"
	let current_branch = if $current_branch_info.exit_code == 0 {
		$current_branch_info.stdout | str trim
	} else {
		error make {
			msg: "Failed to get current branch name."
			labels: [
				{
					text: ($current_branch_info | to json)
					span: (metadata $current_branch_info).span
				}
			]
			inner: [
				{
					msg: out
					src: {
						name: 'git branch --show-current'
						text: ($current_branch_info | to json)
					}
					label: {
						text: this
						span: {
							start: 0
							end: ($current_branch_info | to json | str length)
						}
					}
				}
			]
		}
	}

	let upstream_info = git rev-parse --abbrev-ref --symbolic-full-name "@{upstream}" | complete
	log debug $"git rev-parse @{upstream} output: ($upstream_info)"
	# Prefer explicit upstream; no fall back.
	let upstream_ref = if $upstream_info.exit_code == 0 {
		$upstream_info.stdout | str trim
	} else if $upstream_info.stderr == "fatal: HEAD does not point to a branch\n" {
		# nu-lint-ignore: add_label_to_error
		error make --unspanned {
			code: 'git::rev-parse::HEAD-not-in-branch'
			msg: "fatal: HEAD does not point to a branch"
		}
	} else {
		error make {
			msg: "No upstream tracking information found."
			labels: [
				{
					text: $"Current branch is '($current_branch)'"
					span: (metadata $current_branch_info).span
				}
				{
					text: ($upstream_info | to json)
					span: (metadata $upstream_info).span
				}
			]
		}
		inner: [
			{
				msg: out
				src: {
					name: 'git rev-parse --abbrev-ref --symbolic-full-name "@{upstream}"'
					text: ($upstream_info | to json)
				}
				label: {
					text: this
					span: {
						start: 0
						end: ($upstream_info | to json | str length)
					}
				}
			}
		]
	}

	let old_commit = $head_info.stdout | str trim
	log debug $"Current commit: ($old_commit), Upstream ref: ($upstream_ref)"
	let new_commit_info = git rev-parse $upstream_ref | complete
	log debug $"git rev-parse $upstream_ref output: ($new_commit_info)"
	if $new_commit_info.exit_code != 0 {
		error make {
			msg: $"Could not resolve upstream ref '(ansi green_bold)($upstream_ref)(ansi reset)'."
			labels: [
				{
					text: ($new_commit_info | to json)
					span: (metadata $new_commit_info).span
				}
			]
		}
		return
	}
	let new_commit = $new_commit_info.stdout | str trim
	log debug $"Upstream commit: ($new_commit)"

	if $old_commit == $new_commit {
		print --stderr $"(ansi grey)Already up to date.(ansi reset)"
		return
	}

	# two-dot old..new means "reachable from new but not from old": commits to be pulled.
	let commits_to_pull = git rev-list --count $"($old_commit)..($new_commit)"
	log debug $"Commits to pull from upstream: ($commits_to_pull)"
	if $commits_to_pull == "0" {
		let commits_to_push = git rev-list --count $"($new_commit)..($old_commit)"

		# If upstream has no exclusive commits, local is ahead (or diverged without pullable commits).
		print --stderr $"Your branch is ahead of '(ansi green_bold)($upstream_ref)(ansi reset)' by (ansi green_bold)($commits_to_push)(ansi reset) commit\(s)."
		return
	}

	print --stderr $"Pulled latest changes. Showing commits from (ansi green_bold)($new_commit)(ansi reset) to (ansi green_bold)($old_commit)(ansi reset):"
	git log $"($old_commit)..($new_commit)" | let log | print --stderr $in

	if (
	$log.subject | ansi strip
	| all {|el| ($env.NO_TUI_GIT_PULL.FULL_COMMIT_SUBJECT | any {|sub| $el == $sub }) or ($env.NO_TUI_GIT_PULL.COMMIT_SUBJECT | any {|sub| $el =~ $sub }) }
  ) {
		print --stderr $"(ansi grey)The pull includes commits with subjects configured to skip the interactive pull wrapper.\nRunning git pull with provided arguments...(ansi reset)"
		pull-wrapped ...$rest
		return
	}
	if $no_pause {
		print --stderr $"(ansi grey)Running git pull with provided arguments without pause as --no-pause is set...(ansi reset)"
		pull-wrapped ...$rest
		return
	}
	if not $nu.is-interactive {
		print --stderr $"(ansi grey)Not running in interactive mode, skipping interactive pull wrapper.\nRunning git pull with provided arguments...(ansi reset)"
		pull-wrapped ...$rest
		return
	}

	const KEY_HINT = $"_P_ull(ansi reset), _S_how(ansi reset), _L_ogs(ansi reset) or _A_bort(ansi reset)." | str replace --all --regex "_(.)_" $"(ansi green_underline)$1(ansi reset_underline)"

	print --stderr $KEY_HINT
	loop {
		match (input listen --types [key]) {
			{type: "key", key_type: "char", code: "p"} => {
				print --stderr "Pulling latest changes..."
				pull-wrapped --quiet ...$rest
				print --stderr "Pull completed."
				break
			}
			{type: "key", key_type: "char", code: "s"} => {
				print --stderr "Showing changes..."

				git show $"($old_commit)..($new_commit)"

				print --stderr $KEY_HINT
			}
			{type: "key", key_type: "char", code: "l"} => {
				print --stderr "Viewing logs..."
				print --stderr $log
				print --stderr $KEY_HINT
			}
			{type: "key", key_type: "char", code: "a"} => {
				print --stderr "Aborting pull."
				break
			}
		}
	}
}

# git show wrapper to handle the case when git show is interrupted by user (exit code 141) to avoid showing error message
@complete external
@category git
export def --wrapped "git show" [...rest: string]: any -> string {
	# nu-lint-ignore: remove_hat_not_builtin
	try { ^git show ...$rest } catch {
		if not ($in.exit_code == 141) { error make "Not expected error" }
	}
}

# nu-lint-ignore: unused_helper_functions
def "complete git status-or-diff" [buffer: string]: nothing -> table<value: string, display: string, description: string, style: record<fg: string, attr: string>> {
	do $env.config.completions.external.completer [
		git
		diff
		($buffer | split row ' ' | reject 0)
	]
} # nu-lint-ignore: unused_helper_functions, list_param_to_variadic

# a wrapper for git status and git show, if no arguments, run git status, otherwise run git show with the provided arguments, also handle the case when git show is interrupted by user (exit code 141) to avoid showing error message
@complete "complete git status-or-diff"
@category git
export def --wrapped "git status-or-diff" [...rest: string]: any -> string {
	if ($rest | length) == 0 { git status } else {
		git diff ...$rest
	}
}

def "complete nu-log-lv" []: nothing -> record<options: record<match_description: bool>, completions: any> {
	{
		options: {match_description: true}
		completions: (
	  log log-level | transpose description value
	)
	}
}

# set debug env variables
# use as `with-env (set-debug-env --log-lv debug --backtrace full) { ... }`
export def set-debug-env [
  --rust-log-lv: string@[trace debug info warn error off] # set RUST_LOG level
  --rust-backtrace: string@['1' full] # set RUST_BACKTRACE level
  --nu-log-lv: int@"complete nu-log-lv" # set nu std/log level
  --yazi-log-lv: string@[debug info warn error] # set yazi log level
]: nothing -> record {
	mut fin_env = {}

	for d in (
	[
	  [env-name value];
	  [RUST_LOG $rust_log_lv] # nu-lint-ignore: check_typed_flag_before_use
	  [RUST_BACKTRACE $rust_backtrace] # nu-lint-ignore: check_typed_flag_before_use
	  [NU_LOG_LEVEL $nu_log_lv] # nu-lint-ignore: check_typed_flag_before_use
	  [YAZI_LOG $yazi_log_lv] # nu-lint-ignore: check_typed_flag_before_use
	]
  ) {
		if ($d.value | is-not-empty) {
			$fin_env = $fin_env | upsert $d.env-name $d.value
		}
	}

	$fin_env
}

def "nu-complete-ext exe" []: nothing -> record {
	use complete-tools.nu complete-ext
	complete-ext exe
}

# check if input is a valid exe file
def is-exe [exe_file: path]: nothing -> nothing {
	if not ($exe_file | str ends-with .exe) {
		error make {
			msg: "Input file is not an .exe file"
			label: {
				text: here
				span: (metadata $exe_file).span
			}
			help: "please provide a valid .exe file"
		}
	}
	if not ($exe_file | path exists) {
		error make {
			msg: $"File not found: ($exe_file)"
			label: {
				text: here
				span: (metadata $exe_file).span
			}
			help: "please provide a valid .exe file path"
		}
	}
}

# get dll dependencies of an exe file
export def get-dll [
  exe_file: path@"nu-complete-ext exe" # the exe file to analyze
]: nothing -> table<command: string, path?: path> {
	is-exe $exe_file
	let dll_dep = file $exe_file | get details.dependencies
	$dll_dep
	| par-each {|dll_name|
	let dll_find = which $dll_name --all;
	if ($dll_find | length) == 0 {
	  let loc_dll_path = $exe_file | path dirname | path join $dll_name
	  if ($loc_dll_path | path exists) {
	    return {
	      command: $dll_name
	      path: $loc_dll_path
	      type: $"(ansi d)local(ansi reset)"
	    }
	  }
	  {
	    command: (
	      {
	        scheme: https
	        host: search.brave.com
	        path: search
	        params: {
	          q: $dll_name
	        }
	      } | url join | ansi link --text $dll_name
	    )
	    type: "not found"
	  }
	} else {
	  $dll_find
	  | upsert type {|table|
	    if ($table | get path | str starts-with ($env.WINDIR | path expand)) {
	      $"(ansi d)external(ansi reset):(ansi grey70)system(ansi reset)"
	    } else {
	      $"(ansi d)external(ansi reset):(ansi grey70)user(ansi reset)"
	    }
	  }
	}
  }
	| flatten
}

# my custom pause function
export def pause []: nothing -> nothing {
	print "Press any key to continue..."
	loop {
		if (input listen --types [key] | get code) == enter {
			break
		}
	}
	null
}

def "nu-complete steamcmd" []: nothing -> record {
	{
		options: {sort: false}
		completions: [
			{
				value: +login
				description: 'Login to Steam: login <username> [<password>] [<Steam guard code>]'
			}
			{
				value: '"+login anonymous"'
				description: 'you may login anonymously using "login anonymous" if the content you
wish to download is available for anonymous access.'
			}
			{
				value: +runscript
				description: 'Executing a sequence of commands via a script file'
			}
			{
				value: +workshop_download_item
				description: 'download an item using the workshop system: workshop_download_item <appid> <PublishedFileId>'
			}
			{
				value: +help
				description: 'Displays help information about SteamCMD commands.'
			}
		]
	}
}
# steamcmd wrapper to login
export def steamcmd [
  --REPL # if set, run steamcmd in interactive mode, otherwise run with provided arguments, default is false
  ...args: string@"nu-complete steamcmd" # +COMMAND [ARG]...
]: nothing -> nothing {
	/steamcmd/steamcmd.exe ...$args (if not $REPL { '+exit' } else { '' })
}

# https://www.chezmoi.io/user-guide/frequently-asked-questions/design/#why-does-chezmoi-cd-spawn-a-shell-instead-of-just-changing-directory
export def --env "chezmoi cd" [] {
	cd (chezmoi source-path | path expand)
}
# used in keybindings.nu for F5
export def reload-config []: nothing -> string {
	[
		' let _pwd = pwd'
		'source ($nu.env-path)'
		'source ($nu.config-path)'
		'# load vendor autoloads'
		(
	  $nu.vendor-autoload-dirs | par-each --keep-order {|dir|
	    if ($dir | path exists) {
	      cd $dir # nu-lint-ignore: catch_builtin_error_try
	      glob *.nu | par-each --keep-order {|path| $"source ($path)" }
	    }
	  }
	)
		'# load user autoloads'
		(
	  $nu.user-autoload-dirs | par-each --keep-order {|dir|
	    if ($dir | path exists) {
	      cd $dir # nu-lint-ignore: catch_builtin_error_try
	      glob *.nu | par-each --keep-order {|path| $"source ($path)" }
	    }
	  }
	)
		'cd $_pwd'
		'unlet $_pwd'
	] | flatten | flatten | str join "\n"
}
def "nu-complete image" []: nothing -> record {
	use complete-tools.nu complete-mime
	complete-mime image/*
}

# copy image to clipboard using powershell
export def "clip copy-image" [
  ...paths: path@"nu-complete image" # paths of images to copy to clipboard
]: nothing -> nothing {
	if $nu.os-info.name != windows {
		error make 'only windows is supported for copying images to clipboard'
	}

	let base = "Add-Type -AssemblyName System.Windows.Forms;"

	$paths | each {|path|
	let path = $path | path expand
	if not ($path | path exists) {
	  error make {
	    msg: $"File not found: (ansi green)($path)(ansi reset)"
	    label: {
	      text: here
	      span: (metadata $path).span
	    }
	    help: "please provide a valid image file path"
	  }
	}
	if ($path | path type) != file {
	  error make {
	    msg: $"Path is not a file: (ansi green)($path)(ansi reset)"
	    label: {
	      text: here
	      span: (metadata $path).span
	    }
	    help: "please provide a valid image file path"
	  }
	}
	if not (ls $path --mime-type | get 0.type | str starts-with image/) {
	  error make {
	    msg: $"File is not an image: (ansi green)($path)(ansi reset)"
	    label: {
	      text: here
	      span: (metadata $path).span
	    }
	    help: "please provide a valid image file path"
	  }
	}
	if (ls $path --mime-type | get 0.type) == image/gif {
	  error make {
	    msg: $"GIF images are not supported: (ansi green)($path)(ansi reset)"
	    label: {
	      text: here
	      span: (metadata $path).span
	    }
	    help: "please provide a non-GIF image file path"
	  }
	}

	print --stderr $"Copying image to clipboard: (ansi green)($path)(ansi reset)"

	let app_comm = $"[Windows.Forms.Clipboard]::SetImage\($\([System.Drawing.Image]::Fromfile\('($path)')));"
	let comm = $base + $app_comm

	print --stderr $"> ($comm)"
	pwsh -Sta -Command $comm | complete | if ($in.exit_code != 0) {
	  # nu-lint-ignore: add_label_to_error
	  error make --unspanned {
	    msg: $"Failed to copy image to clipboard: (ansi green)($path)(ansi reset)"
	    inner: [
	      {msg: $in.stderr}
	    ]
	  }
	} else {
	  print --stderr $"Successfully copied image to clipboard: (ansi green)($path)(ansi reset)"
	}
  }
	null
}

# get meme and copy to clipboard
export def meme [
  type: string@[fzf yazi nushell] = yazi # what tool to use to pick meme
]: nothing -> nothing {
	let meme_base_path = '~\OneDrive\文件\meme' | path expand

	cd $meme_base_path
	mut meme_path: list<string> = []
	match $type {
		yazi => {
			let chooser_file = mktemp --tmpdir yazi-chooser_file.XXXXXX
			let yazi_id = random int 1_000_000_000..9_999_999_999

			y --chooser-file $chooser_file --client-id ($yazi_id) --watch-events | where kind == cd | each {
	    if ($in.body.url | path expand) not-starts-with $meme_base_path {
	      print --stderr $"Invalid meme path: (ansi green)($in.body.url | path expand)(ansi reset), must be under (ansi green)($meme_base_path)(ansi reset)"
	      meme yazi
	    }
	  }

			$meme_path = open $chooser_file | lines # nu-lint-ignore: catch_builtin_error_try
			rm --force --permanent $chooser_file # nu-lint-ignore: catch_builtin_error_try
		}
		fzf => {
			$meme_path = ^fzf --multi --ansi --preview 'viu --sixel -w $env.FZF_PREVIEW_COLUMNS -h $env.FZF_PREVIEW_LINES {}' | lines # nu-lint-ignore: remove_hat_not_builtin
		}
		nushell => {
			$meme_path = ls | input list --multi | default {name: []} | get name
		}
		$_ => {
			error make {
				msg: $"Invalid meme type: (ansi green)($type)(ansi reset)"
				label: {
					text: here
					span: (metadata $type).span
				}
				help: "please provide a valid meme type"
			}
		}
	}

	clip copy-image ...$meme_path
}

# use $color_code to highlight text in output
@example "highlight with text" { "abc" | highlight a } --result "\u{1b}[1;31ma\u{1b}[0mbc"
@example "highlight with 2 text" { "abc" | highlight a c } --result "\u{1b}[1;31ma\u{1b}[0mb\u{1b}[1;31mc\u{1b}[0m"
@example "highlight with regex" { "abc" | highlight --regex "^a.*$" } --result "\u{1b}[1;31mabc\u{1b}[0m"
export def highlight [
  --color-code (-c) = "red_bold" # use in ansi $color_code to highlight text, hex string or color name supported
  --regex (-r) # if set, treat highlight_text as regex pattern, otherwise treat it as plain text, default is false
  ...highlight_text: string # text to highlight in output, can not include regex special characters
]: string -> string {
	let highlight_regex = (
	$highlight_text
	| if not $regex { str escape-regex } else { $in }
	| str join '|'
  )
	$in | str replace --all --regex $"\(($highlight_regex)\)" $"(ansi $color_code)$1(ansi reset)"
}
# alternative buffer wrapper, use callback to run commands in alternative buffer and get the output, the callback should return the output as a string, the alternative buffer will be cleared after the callback is executed
# nu-lint-ignore: missing_in_type, missing_output_type
export def --env alternative-buffer [
  fn: closure # a callback to run commands in alternative buffer, the callback should return the output as a string

  --keep-env # Keep the environment defined inside the command.

  # nu-lint-ignore: add_type_hints_arguments
  ...rest: any # a rest to pass to the callback
]: any -> any {
	print --no-newline (ansi --escape ?1049h)

	$in | do --env=$keep_env $fn ...$rest | let out

	print --no-newline (ansi --escape ?1049l)

	$out
}

# a wrapper for netstat -ano to output a table with Proto, Local Address, Foreign Address, State and PID columns, also parse the PID to int and filter out the first 3 lines of the output
export def netstat-ano-wrapped []: nothing -> table {
	if $nu.os-info.name == windows {
		netstat -a -n -o
		| lines
		| skip 3
		| str trim
		| parse --regex '^(?P<Proto>UDP|TCP)\s+(?P<Local Address>\S+)\s+(?P<Foreign Address>\S+)\s+(?P<State>LISTENING|ESTABLISHED|TIME_WAIT|)\s+(?P<PID>\d+)$'
		| into int PID
	} else {
		error make 'netstat -a -n -o wrapper is only implemented for windows'
	}
}

# a wrapper for ps command to filter processes by port, only implemented for windows, use netstat -ano to get the PID of the process listening on the specified port, then use ps to get the process information, also pass the rest arguments to ps command
export def "ps port" [port: int, --long(-l)]: nothing -> table {
	let pid: list<int> = if $nu.os-info.name == windows {
		netstat-ano-wrapped | where 'Local Address' ends-with $":($port)" | get PID
	} else {
		error make 'ps port wrapper is only implemented for windows'
	}

	ps --long=$long | where pid in $pid
}

# a wrapper for ps command to filter processes by name, use ps to get the process information, then filter the processes by name using regex match, also pass the rest arguments to ps command
export def "ps name" [name: string, --long(-l)]: nothing -> table {
	ps --long=$long | where name =~ $name
}

# an wrapper to run ollama server and then run a callback function, if ollama server is already running, it will not start a new server, the callback function should return the output as a string
# nu-lint-ignore: missing_in_type, missing_output_type, add_type_hints_arguments
export def 'ollama wrapper-if-not-run' [
  fn: closure
  # nu-lint-ignore: add_type_hints_arguments
  ...rest: any
  # nu-lint-ignore: unused_parameter
  --log-to-stderr # if set, log the output of ollama server to stderr
]: any -> any {
	let id: oneof<int, nothing> = if (ps port 11434 | length) == 0 {
		job spawn --auto-kill --description "ollama server for ollama wrapper-if-not-run" {
	  ollama serve | tee { if $log_to_stderr { lines | each { print --stderr $in } } } | job send 0
	}
	} else { null }

	$in | do $fn ...$rest | let out

	if ($id | is-not-empty) {
		try {
			job kill $id
		} catch {
			ps name ollama | kill ...$in.pid --force
		}
	}

	$out
}

def "nu-complete-ext nu" []: nothing -> record {
	use complete-tools.nu complete-ext
	complete-ext nu
}

# get the definition of a function in a nushell file, return a record with the function name and the definition, if the function is not found, return an error
export def what-def [file: path@"nu-complete-ext nu"]: nothing -> record {
	$"use ($file)
  scope modules|get 1
  |update commands {
	let INs
	mut o: table = []

	for $IN in $INs {
	  let commands_info = scope commands|where decl_id == $IN.decl_id|first

	  $o = $o ++ [
	    [name description];
	    [$IN.name $commands_info.description]
	  ]
	}

	$o
  }
  |update aliases {
	let INs
	mut o: table = []

	for $IN in $INs {
	  let aliases_info = scope aliases|where decl_id == $IN.decl_id|first

	  $o = $o ++ [
	    [name expansion description];
	    [$IN.name $aliases_info.expansion $aliases_info.description]
	  ]
	}

	$o
  }
  |reject --optional module_id
  |to nuon"
	| nu -n -c $in # nu-lint-ignore: redundant_nu_subprocess
	| from nuon # nu-lint-ignore: catch_builtin_error_try
}

# ask user for yes or no input, if default_choice is set, use it as the default choice, if user input is invalid, return null
# the prompt will impl by call and not in this function
# the return value is one of true, false or null, if null, the caller should handle the invalid input and ask again
export def 'input ask-yn' [default_choice?: bool]: nothing -> oneof<bool, nothing> {
	input --numchar 1 --suppress-output --default=(
	if ($default_choice | is-not-empty) {
	  if $default_choice { 'y' } else { 'n' }
	} else { '' }
  )
	| str lowercase
	| if $in == y {
		return true
	} else if $in == n {
		return false
	} else {
		print --stderr "Please enter 'y' or 'n'." # nu-lint-ignore: error_make_for_non_fatal
		return null
	}
}

# get the last command from the input string
# WARN: the sigil like `^` and `%` will be removed from the command
@example "command without sigil" { "random chars|split chars" | ast get-last-command } --result "split chars"
export def "ast get-last-command" [input?: string]: nothing -> string, string -> string {
	let command: string = if ($input | is-not-empty) {
		$input
	} else { $in }

	if 'shape_pipe' in (ast $command --flatten | get shape) {
		# get span that the commands after the first pipe
		let span = ast $command --flatten | skip until {|x| $x.shape == shape_pipe } | reject 0 | get span
		let span_start = $span.start | first
		let span_end = $span.end | last

		# command that no first pipe
		let command = $command | str substring $span_start..$span_end

		# pipe can be more than one, so we need to run this function until there is no pipe in the command, so we can use recursion to get the last command
		$command | ast get-last-command
	} else {
		$command
	}
}

# get the command from the input string that is not a flag
# WARN: the sigil like `^` and `%` will be removed from the command
# WARN: Only works for the one command, no pipe and subcommand
export def "ast remove-flag" [
  input?: string
  --only-internal # if set, only remove the internal flags, default is false
  --only-external # if set, only remove the external flags, default is false
  --remove-external-smart # only remove external where start with `-`
]: [nothing -> string string -> string] {
	let command: string = if ($input | is-not-empty) {
		$input
	} else { $in }

	if $only_internal and $only_external {
		error make --unspanned "Cannot use --only-internal and --only-external at the same time"
	}

	mut allow = if $only_internal {
		[shape_internalcall]
	} else if $only_external {
		[shape_external]
	} else {
		[shape_internalcall shape_external]
	}

	if $remove_external_smart {
		$allow ++= [shape_externalarg]
	}

	let ast = ast $command --flatten
	# print "ast=" $ast
	let span = $ast | take while {|x| 
	  # print "$x=" $x

	  mut b = ($x.shape in $allow)
	  # print $"($x.shape) in ($allow) = ($b)"

	  if $remove_external_smart { 
		$b = $b and (
		  $x.content not-starts-with '-'
		) }
	  # print $b

	  $b
	} | get span

	let span_start = $span.start | first
	let span_end = $span.end | last

	$command | str substring $span_start..$span_end | str trim --right
}

# get the preview of all vivid themes, return a table with name and preview columns, the preview column is a grid of the theme colors
export def 'vivid preview-all' []: nothing -> table<name: string, preview: string, preview-data: table<name: string, color: string>> {
	vivid themes | lines | par-each --keep-order {|t|
	let preview_data = vivid generate $t | split row : | split column '=' name color
	{
	  name: $t
	  preview: (
	    $preview_data | update name {|t| $"(ansi --escape ($t.color))m($t.name)(ansi reset)" } | reject color | grid --color --icons
	  )
	  # preview-data: $preview_data
	}
  }
}

# use google undocumented, public-facing endpoint to translate
@example "translate text from auto-detected language to English" { "Bonjour le monde" | google-translate en } --result "Hello world\n"
export def google-translate [
  tl: string # Target language code.
  sl: string = "auto" # Source language code (use auto for auto-detection).
  --full # return full api resp
  --retry: int = 3 # retry on error
  --retry-delay: duration # retry delay on error
  --use-curl # use curl instead of http command, default is false
]: [
  string -> string
  string -> any
] {
	let q = $in

	let url = ({
		  scheme: https
		  host: translate.googleapis.com 
		  path: translate_a/single 
		  params: {
			client: gtx
			dt: t
			dj: "1"
			source: input
			sl: $sl
			tl: $tl
			q: $q
		  }
		}|url join)

	let resp = if $use_curl {
		curl $url --retry $retry ...(
			if ($retry_delay | is-not-empty) {
				[
					'--retry-delay'
					(
						$retry_delay
						| format duration sec
						| str replace --regex ' sec$' ''
					)
				]
			}
		) | from json
	} else {
		let retry_delay = if ($retry_delay | is-not-empty) { $retry_delay } else { 10sec }
		try { http $url } catch {
			if not $retry == 0 {
				print --stderr $"google-translate failed, wait ($retry_delay) and retrying... ($retry) retries left"
				if ($env.attemap? | is-empty) { $env.attemap = 0 }
				$env.attemap += 1
				sleep $retry_delay
				return (
				$q
				| google-translate --full=$full --retry=($retry - 1) --retry-delay=($retry_delay * 2) $tl $sl
			)
			}
		}
	}

	if $full {
		$resp
	} else {
		($resp.sentences.trans | str join "") + "\n"
	}
}

# hool llemonade req to view
export def --wrapped 'lemonade hook' [--no-think, ...rest]: nothing -> nothing {
	let id = job spawn --auto-kill --description "" { LemonadeServer --port 11435 }
	mitmproxy ...$rest --mode reverse:http://127.0.0.1:11435@11434 ...(if $no_think { [-s .mitmproxy/mitmproxy-script/src/ai-no-think.py] })
	job kill $id
}

# clean temp data
export def clean []: nothing -> nothing {
	uv cache prune

	if $nu.os-info.name != windows {
		return
	}

	const TEMP_BASE = '~/AppData/Local/Temp'
	cd $TEMP_BASE

	let entrys = (
	  (glob 'cargo-install*')
	  ++ (glob '**/*.log')
	  ++ (glob 'cargo-argfile.*')
	  ++ (glob 'RimSort_update_*_*')
	  ++ (glob '*-*-*-*-*.nu')
	  ++ (glob 'kache-rustc-artifact-*')
	  ++ (glob 'kache-rustc-*.args')
	  ++ (glob 'my-http-server-test-public-*')
	  ++ (glob 'trivy-*')
      ++ (glob 'yazi-build-*-*')
      ++ (glob carapace-selfupdate_*.zip)
	  ++ (ls | where size == 0b | get name)
  ) | uniq

	let total = $entrys | length
	print --stderr $"clean ($total) entry..."

	$entrys | par-each {|file|
      try { rm --all --recursive --permanent $file;true } catch {
        get details
        | match $in { 
          _ if $in.code == nu::shell::io::already_in_use => { print $"(ansi green)already used(ansi reset): ($file)" }
          _ if $in.code == nu::shell::io::permission_denied  => { print $"(ansi green)permission denied(ansi reset): ($file)" }
          _ if $in.code == nu::shell::io::not_found => { print $"(ansi green)not found(ansi reset): ($file)" }

          _ => { table --expand | print }
        };false
      }
    } | uniq --count | transpose -dr | default 0 true | default 0 false | print $"(ansi green)($in.true) time ok(ansi reset) and (ansi red)($in.false) time fail(ansi reset)"

	print --stderr done
}
module _help {
	# nu-lint-ignore: unused_helper_functions, positional_to_pipeline
	def "complete help" [token: record]: nothing -> record {
		$token.text | commandline complete --detailed
	}

	def help-external [command: string]: nothing -> string { tldr ($command | ast remove-flag --remove-external-smart) }
	def help-intermal [...rest: string]: nothing -> string {
		mut o = ""
		$o += (%help ...$rest)
		let match_alias = scope aliases | select name expansion | where $rest.0 starts-with $it.name
		if ($match_alias | length) == 1 {
			$o += (help ...($match_alias.0.expansion | split row " "))
		}
		$o
	}

	# overlay built-in help command to improve the help output, use tldr for external command
	@complete "complete help"
	export def help [...rest: string]: nothing -> string {
		let command = $rest | str join " "
		mut $o = ""

		if $command starts-with % {
			$o += (help-intermal ...$rest)
		} else if $command starts-with ^ {
			$o += (help-external $command)
		} else {
			try {
				$o += (help-intermal ...$rest)
			} catch {
				return (help-external $command)
			}
		}

		if (($o | lines | length) > (term size).rows) and (is-terminal --stdout) {
			$env.LESS? = ($env.LESS? | default "") + " -R -E -X -F" # nu-lint-ignore: default_empty_masks_missing
			$o | ^($env.NU_HELP_PAGER? | default $env.PAGER? | default less)
		} else {
			$o
		}
	}
}
export use _help help
