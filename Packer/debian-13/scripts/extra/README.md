# Extra provisioners

Drop any `*.sh` file in this directory and it will be executed during the build,
after `01-install.sh` / `02-auto-updates.sh` and before the final cleanup.

Requirements:
- must be idempotent and run non-interactively (no prompts)
- must exit non-zero on failure
- export `DEBIAN_FRONTEND=noninteractive` yourself if you call apt
