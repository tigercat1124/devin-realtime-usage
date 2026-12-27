# Security Policy

<!-- version: 2.0.0 -->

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

- This app never reads credentials. It launches the official `claude` and
  `codex` CLIs, which handle authentication themselves.
- **Never** commit credentials, API keys, or tokens to this repository.
- If you discover a leaked credential in the repository history, report it
  privately — do not assume history rewriting has already happened.

## Supported Versions

Only the latest commit on `main` is supported. There are no versioned
releases; please update to the newest `main` before reporting issues.
