# Volery CLI review follow-up

Task list: [06-12-26-volery-cli-review-todo.md](06-12-26-volery-cli-review-todo.md).

- Derive output directories from source identity and guard cleanup so it
  cannot leave a target directory or remove Android's debug keystore.
- Hand off the foreground terminal on Unix; on Windows supervise managed
  commands in Job Objects. Leave the user's default browser unmanaged.
- Reject Windows-host Android builds consistently until SDK/NDK launcher
  support is in place. Check Android exit records rather than interpreting a
  missing PID as success. Keep startup diagnostics bounded.
- Add keys-only precompilation without changing the existing recording mode.

Validate with focused V tests, a bounded pseudo-terminal smoke test and
representative platform checks. Native Windows runtime verification stays in
the non-macOS verification todo.
