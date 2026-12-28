# openScript

![logo](documentation/logo.jpg)

**openScript** is a collection of PowerShell modules and Bash scripts that
simplify common development tasks.

## Features

- Project size and source-code statistics.
- Build and test workflow helpers.
- Static analysis utilities.
- Local AI integration through Ollama for documentation and test generation.
- Cross-shell tools for PowerShell and Bash.

## Repository layout

- `models/` contains the primary PowerShell modules (`*.psm1`) and Bash tools
  (`*.bash`).
- `script/` contains runnable entry points with script extensions. PowerShell
  entry points (`*.ps1`) call the matching module in `models/`, while Bash
  tools (`*.sh`) run directly. Update the implementation in `models/` first
  when changing PowerShell behavior.
- `agentAssistant.py` discovers PowerShell modules and Bash tools in `models/`.
  It continues to discover top-level PowerShell scripts and Bash `.sh` scripts
  from the project root.
- `examples/` contains runnable usage samples; `tests/` contains Python
  standard-library tests for the agent tool catalog.
- `documentation/` contains usage documentation and other project resources.

## Using the tools

Run a PowerShell entry point by naming the exported function and its named
arguments as a JSON object:

```powershell
.\script\autoDoc.ps1 Invoke-AutoDoc '{"Path":".\src","OutputFormat":"All","Recurse":true}'
```

For the PowerShell build and GUI entry points:

```powershell
.\script\build.ps1 -ProjectName sample -Language C -Compiler gcc -SourcePath .\src
pwsh -STA -File .\script\GUI.ps1 -ShowForm -Title "Sample"
```

For module-backed PowerShell entries, omitting the function name lists the
available functions. GUI forms require Windows PowerShell with Windows Forms
support and an STA thread.

Run a Bash tool from `script/`:

```bash
bash ./script/autoDoc.sh --path ./src --format all --recurse
```

List tools exposed by the agent adapter:

```bash
python agentAssistant.py info
```

Run the local tests with Python:

```bash
python -m unittest discover -s tests
```

## Project philosophy

openScript complements existing tools with simple, reusable helpers. It
prioritizes practical workflows, lightweight integration, and developer
productivity without unnecessary complexity.
