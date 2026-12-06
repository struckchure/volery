# Serve web builds with Veb

Tasks: [06-12-26-volery-veb-preview-todo.md](06-12-26-volery-veb-preview-todo.md).

Use Veb's static file handling in the CLI, with a managed subprocess of the
same binary for bounded startup and shutdown. Serve only the flat web output
files on loopback. Print the URL by default; open a browser only on `--open`
or capture a screenshot with `--headless`.

Verify the refreshed local binary with a new project's desktop and web builds.
The first web build must initialize `vendor/SDL` and build the missing native
libraries without any manual dependency commands.
