module ezcheck-comp.nu {
	const ALGORITHM = [
		'MD4'
		'SHA384'
		'MD2'
		'SHA1'
		'MD5'
		'SHA256'
		'SHA224'
		'SHA512_256'
		'XXHASH32'
		'XXHASH64'
		'XXHASH3_64'
		'SHA512'
	]

	@complete external
	export extern "ezcheck" [
		--help(-h)				 # Print help
		--version(-V)			  # Print version
]

	# Calculate hash for a file or text (alias: c)
	@complete external
	export extern "ezcheck calculate" [
	--file(-f): path			 # File(s) to calculate hash, specify filename with -f/--file or directly provide the filename.
	--text(-t): string			 # Direct text input for hash calculation
	--help(-h)					 # Print help
	ALGORITHM: string@$ALGORITHM

]

	# Compare with given hash (alias: m)
	@complete external
	export extern "ezcheck compare" [
	--file(-f): path # File to calculate hash, specify filename with -f/--file or directly provide the filename.
	--text(-t): string			 # Direct text input for hash comparing
	--check-hash(-c): string	   # Hash to compare with
	--help(-h)					 # Print help
	ALGORITHM: string@$ALGORITHM
]

	# Check with given shasum file (alias: k)
	@complete external
	export extern "ezcheck check" [
	--check-file(-c): path	   # shasum file to check with
	--help(-h)					 # Print help
]

	# Print this message or the help of the given subcommand(s)
	@complete external
	export extern "ezcheck help" []
}
export use ezcheck-comp.nu
