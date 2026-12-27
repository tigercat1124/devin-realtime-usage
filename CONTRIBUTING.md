# Contributing to ClaudeUsageBar

<!-- version: 2.0.0 -->

Thank you for your interest in contributing!

> **Note**: This codebase was originally AI-generated and has not been fully
> reviewed. Please double-check any behavior you rely on.

## Reporting issues

- Search existing issues first to avoid duplicates.
- For bugs, include your macOS version, Swift version (`swiftc --version`),
  and the output shown in the menu (or any error text).
- **Never** paste the contents of credential files or your API key into an
  issue. See [SECURITY.md](SECURITY.md) for how to report vulnerabilities.

## Making changes

1. Fork the repository and create a branch from `main`
   (`feature/<name>` or `fix/<name>`).
2. Build locally and verify the app still works:

   ```sh
   ./build.sh
   open ClaudeUsageBar.app
   ```

3. Keep changes focused — this project is intentionally a single-file app.
4. Open a pull request against `main` and describe:
   - what changed and why
   - how you tested it

## Code style

- Plain Swift + AppKit, no external dependencies (intentional: keeps the app
  auditable in a single file).
- Match the existing style: `// MARK:` sections, minimal comments, Japanese
  UI strings are acceptable but new user-facing strings should ideally be
  consistent with the surrounding language.

## License

By contributing, you agree that your contributions are licensed under the
[MIT License](LICENSE).
