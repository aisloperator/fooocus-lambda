# CLAUDE.md

Context for AI assistants working on this repository.

## What this project is

A single bash script, `fooocus-lambda.sh`, that provisions Fooocus (a Stable
Diffusion XL web UI) on a fresh Lambda GPU cloud instance over SSH, then runs it
in the foreground with an SSH tunnel so the gradio UI is available at
`http://localhost:7865` on the user's workstation. There is intentionally no
public exposure: no `--listen` binding to 0.0.0.0, no `--share` gradio.live link.

## Key design decisions — do not undo these casually

1. **Dependency pins are load-bearing.** Fooocus 2.5.x bundles gradio 3.41.2,
   whose `requirements_versions.txt` does not pin fastapi/starlette/pydantic.
   Current versions of those packages break gradio 3.41 at runtime:
   - too-new fastapi/starlette → `TypeError: unhashable type: 'dict'` when
     rendering the UI page (TemplateResponse argument-order change);
   - too-new pydantic → `AttributeError: 'FieldInfo' object has no attribute
     'in_'` at app creation.
   The working set is: `fastapi==0.104.1`, `starlette==0.27.0`,
   `pydantic==2.4.2`, `pydantic_core==2.10.1` (pydantic `1.10.13` is a valid
   fallback). Do **not** "fix" errors by upgrading gradio to 4.x — Fooocus is
   written against 3.41 and the in-app upgrade banner should be ignored.

2. **The `url_ok()` patch is deliberate.** Gradio 3.41 makes a localhost HTTP
   self-check at startup and aborts with "When localhost is not accessible, a
   shareable link must be created" if it fails — which it does spuriously on
   headless cloud instances. The script sed-patches the function (located
   dynamically via `inspect.getsourcefile`) to `return True`. The patch is
   idempotent (guarded by a marker-comment grep). It disables only a convenience
   check; access still requires the SSH tunnel.

3. **Idempotency / re-runnability.** Every setup step is guarded (clone only if
   `~/Fooocus` missing, venv only if missing, patch only if not already applied),
   so re-running the script against a configured instance skips straight to
   launch. Preserve this property when editing.

4. **Foreground launch via `ssh -t`.** The final `exec ssh -t -L ...` combines
   the tunnel and the running process in one session, so Ctrl-C on the
   workstation kills Fooocus on the remote end (TTY signal propagation) and
   closes the tunnel together. Don't background the remote process or split the
   tunnel into a separate session without a reason.

## Conventions

- Bash with `set -euo pipefail`; remote payload is delivered as a quoted heredoc
  (`<<'REMOTE'`) so nothing expands locally.
- SSH options live in the `SSH_OPTS` array; user is `ubuntu` (Lambda default).
- Port is a single `PORT` variable used for both the tunnel and `--port`.
- The header comment carries attribution (AI Sloperator + Claude Fable 5 High,
  2026-07-19) and an UNTESTED warning — update the warning if/when the script
  is verified, but keep the attribution.

## Testing status

Untested end-to-end as of 2026-07-19. The individual fixes it automates were
verified interactively on a real Lambda A10 instance (the dependency errors and
their resolutions were observed live); the script itself has not been run.
Sensible first test: fresh A10 instance, run script, confirm UI loads through
the tunnel and an image generates; then Ctrl-C, re-run, confirm fast relaunch.

## Likely future work

- New transitive-dependency drift → add pins to the `pip install` block.
- Persistent model storage: mount a Lambda filesystem and point Fooocus's
  `config.txt` paths at it so the ~7 GB model download survives termination.
- Optional flags worth plumbing through: `--always-low-vram` for smaller GPUs,
  a `--port` override, preset selection (`--preset realistic`, etc.).
