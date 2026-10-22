# Security Policy

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities.

Instead, report them privately using one of these methods:

- **GitHub Private Vulnerability Reporting**: use the
  "Security" tab → "Report a vulnerability" on this repository
  ([GitHub private vulnerability reporting](https://docs.github.com/en/code-security/security-advisories/guidance-on-reporting-and-writing-information-about-vulnerabilities/privately-reporting-a-security-vulnerability)).
- If that is unavailable, contact the repository owner `@tigercat1124`
  through their GitHub profile.

Please include:

- A description of the vulnerability and its potential impact
- Steps to reproduce or a proof of concept
- Affected versions / commit hashes if known

We will acknowledge reports as soon as reasonably possible. This is a small
community project maintained in spare time, so please allow some time for a
response before public disclosure.

## Scope notes

- This app reads `windsurf_api_key` from
  `~/.local/share/devin/credentials.toml` at runtime and sends it only to the
  `server.codeium.com` API endpoint used by the `devin` CLI.
- **Never** commit `credentials.toml`, API keys, or tokens to this repository.
- If you discover a leaked credential in the repository history, report it
  privately — do not assume history rewriting has already happened.

## Supported Versions

Only the latest commit on `main` is supported. There are no versioned
releases; please update to the newest `main` before reporting issues.
