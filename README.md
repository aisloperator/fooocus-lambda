# fooocus-lambda

One-command bootstrap for running [Fooocus](https://github.com/lllyasviel/Fooocus) on a
[Lambda](https://lambda.ai/) GPU cloud instance, with the web UI accessed securely from
your workstation over an SSH tunnel (no public exposure, no gradio.live share links).

> Created by AI Sloperator (http://www.aisloperator.com/) and Claude Fable 5 High on
> 2026-07-19. **Currently untested** — review before relying on it.

## What it does

Given the IP of a freshly launched Lambda instance, `fooocus-lambda.sh`:

1. Waits for SSH to become available on the instance.
2. Clones Fooocus and creates a Python virtualenv (`~/Fooocus/fooocus_env`).
3. Installs Fooocus's requirements, then pins four dependencies that have drifted
   past what Fooocus's bundled gradio 3.41 can tolerate:
   `fastapi==0.104.1`, `starlette==0.27.0`, `pydantic==2.4.2`, `pydantic_core==2.10.1`.
4. Patches gradio's `url_ok()` localhost self-check to always pass (it is flaky on
   headless cloud instances and adds no value when access is via SSH tunnel).
5. Launches Fooocus in the foreground over `ssh -t`, with a `-L 7865:localhost:7865`
   tunnel in the same session.

When the console shows the app has started, open **http://localhost:7865** in your
local browser.

## Usage

```bash
chmod +x fooocus-lambda.sh          # first time only
./fooocus-lambda.sh <instance-ip>
```

- **First run** downloads ~7 GB of models; watch the console for progress.
- **Ctrl-C** stops Fooocus on the instance and closes the tunnel.
- **Re-running** the script against the same instance skips setup steps that are
  already done and simply relaunches Fooocus — it doubles as your "start" command.

## Requirements

- A Lambda GPU instance (A10 is sufficient) launched with your SSH key, running
  the default Ubuntu image.
- `ssh` on your workstation; login as `ubuntu@<ip>` must work non-interactively.
- Local port 7865 free (edit `PORT` in the script to change it).

## Cost warning

Stopping Fooocus does **not** stop the instance. Lambda bills while the instance
is running — terminate it from the Lambda dashboard when you're done. Terminating
deletes local storage, including the downloaded models; attach a Lambda persistent
filesystem and point Fooocus's model paths at it (via `config.txt`) if you want
models to survive between sessions.

## Troubleshooting

- **"When localhost is not accessible, a shareable link must be created"** —
  gradio's startup self-check failed. The script patches this out; if you see it,
  the patch didn't apply (check the setup output for "Patched url_ok()").
- **`TypeError: unhashable type: 'dict'` when loading the UI** — fastapi/starlette
  too new for gradio 3.41. The pins in step 3 fix this.
- **`AttributeError: 'FieldInfo' object has no attribute 'in_'` at startup** —
  pydantic too new. Same fix. If `pydantic==2.4.2` conflicts with something,
  `pydantic==1.10.13` also works with this gradio generation.
- **New, different dependency errors months from now** — another transitive
  package has drifted; add a pin for it to the `pip install` block in the script.
- **Out-of-memory on smaller GPUs** — add `--always-low-vram` to the `launch.py`
  command at the bottom of the script.

## Security notes

The UI binds to localhost on the instance and is reachable only through your SSH
tunnel. The script does not use `--listen` or `--share`, so nothing is exposed
publicly. `StrictHostKeyChecking=accept-new` trusts the host key on first
connect, which is the usual tradeoff for scripting against freshly created
cloud instances.
