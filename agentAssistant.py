#!/usr/bin/env python3
"""Expose openScript's PowerShell modules and script catalog to AI agents.

An agent adapter can pass ``get_function_call_tools()`` to its model and route
the resulting calls to ``dispatch_tool()``. No PowerShell code is evaluated
from tool arguments; calls are limited to project modules and scripts.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any


PROJECT_ROOT = Path(__file__).resolve().parent
POWER_DIR = PROJECT_ROOT / "power"

_POWERSHELL_PURPOSES = {
    "autodoc": (
        "Generates TXT, Markdown, or Doxygen documentation for source files "
        "using a local Ollama model.",
        ["Set-OllamaModel", "Invoke-AutoDoc"],
    ),
    "build": (
        "Provides a PowerShell build configuration class for C, C++, C#, and "
        "Python projects; it does not export a module function.",
        [],
    ),
    "clear_text": (
        "Removes terminal escape sequences and related artifacts from text "
        "files or supported files in a directory.",
        ["Invoke-ClearText"],
    ),
    "count": (
        "Counts source and text lines, measures files by extension, and "
        "reports file sizes.",
        [
            "CountAllLines",
            "CountCodeLines",
            "Measure-CodeLines",
            "Measure-FilesByExtension",
            "Get-FileSizeTotal",
            "CountSmartLines",
        ],
    ),
    "gui": (
        "Creates and manages Windows Forms controls and windows.",
        [
            "Initialize-Gui",
            "Set-GuiProperties",
            "New-GuiControl",
            "New-GuiForm",
            "New-GuiLabel",
            "New-GuiButton",
            "Add-GuiControl",
            "Show-GuiForm",
        ],
    ),
    "hct": (
        "Reads computer hardware information such as CPU, RAM, BIOS, and GPU.",
        [
            "Get-InfoCPU",
            "Get-InfoRAM",
            "Get-InfoBIOS",
            "Get-InfoGPU",
            "Get-InfoFullReport",
        ],
    ),
    "project": (
        "Creates a project structure and its initial project files.",
        ["New-Project"],
    ),
    "replace": (
        "Replaces literal, case-sensitive text in one file while preserving "
        "its detected encoding.",
        ["Invoke-ReplaceText"],
    ),
    "staticcheck": (
        "Runs cppcheck static analysis for C and C++ source directories.",
        ["Invoke-CCheckLib", "Invoke-CxxCheckLib", "Invoke-CppCheckLib"],
    ),
    "staticdata": (
        "Reads and updates typed values in the project's staticdata.txt store, "
        "including integer and Boolean operations.",
        ["Invoke-StaticData"],
    ),
    "test": (
        "Generates test code from library source and documentation using an "
        "AI endpoint or local model.",
        ["Get-FrameworkSpecificPrompt", "New-Test"],
    ),
}

_POWERSHELL_SCRIPT_PURPOSES = {
    "infosystem.ps1": (
        "Displays project version, license, brief information, or help "
        "documentation for a project file."
    ),
}

_BASH_PURPOSES = {
    "autodoc.bash": (
        "Generates TXT, Markdown, or Doxygen documentation for source files "
        "using Ollama."
    ),
    "count.bash": (
        "Counts lines and files, measures file sizes, and reports smart "
        "(non-blank, non-comment) line totals."
    ),
    "git_update.bash": (
        "Stages selected files, creates a Git commit, and updates a remote "
        "branch."
    ),
    "staticcheck.bash": (
        "Runs cppcheck static analysis for C and C++ source directories."
    ),
    "test.bash": (
        "Generates test code from documentation and library source using an "
        "AI endpoint."
    ),
    "git_update.sh": (
        "Stages selected files, creates a Git commit, and updates a remote "
        "branch."
    ),
}


class AgentAssistantError(RuntimeError):
    """Raised when a project tool cannot be discovered or invoked."""


def _is_within(path: Path, directory: Path) -> bool:
    try:
        path.relative_to(directory)
        return True
    except ValueError:
        return False


def _module_files() -> dict[str, Path]:
    if not POWER_DIR.is_dir():
        return {}
    project_root = PROJECT_ROOT.resolve()
    power_root = POWER_DIR.resolve()
    if not _is_within(power_root, project_root):
        return {}
    modules: dict[str, Path] = {}
    for path in POWER_DIR.glob("*.psm1"):
        resolved = path.resolve()
        if resolved.is_file() and _is_within(resolved, power_root):
            modules[path.stem.lower()] = resolved
    return modules


def _script_files() -> dict[str, Path]:
    scripts: dict[str, Path] = {}
    for path in PROJECT_ROOT.rglob("*.ps1"):
        relative_path = path.relative_to(PROJECT_ROOT)
        if any(part.startswith(".") for part in relative_path.parts):
            continue
        resolved = path.resolve()
        if resolved.is_file() and _is_within(resolved, PROJECT_ROOT.resolve()):
            scripts[relative_path.as_posix().lower()] = resolved
    return scripts


def _bash_files() -> dict[str, Path]:
    scripts: dict[str, Path] = {}
    bash_dir = PROJECT_ROOT / "bash"
    if bash_dir.is_dir():
        for path in (*bash_dir.glob("*.bash"), *bash_dir.glob("*.sh")):
            scripts[path.relative_to(PROJECT_ROOT).as_posix().lower()] = path
    for path in PROJECT_ROOT.glob("*.sh"):
        scripts[path.relative_to(PROJECT_ROOT).as_posix().lower()] = path
    return scripts


def get_tool_info(shell: str = "all", name: str | None = None) -> list[dict[str, Any]]:
    """Return descriptions of the project's PowerShell modules and Bash scripts.

    ``shell`` accepts ``powershell``, ``bash``, or ``all``. ``name`` optionally
    filters entries by module or project-relative script name.
    """

    shell = shell.lower()
    if shell not in {"all", "powershell", "bash"}:
        raise ValueError("shell must be 'all', 'powershell', or 'bash'.")

    query = name.lower() if name else None
    entries: list[dict[str, Any]] = []

    if shell in {"all", "powershell"}:
        for module_name, module_path in sorted(_module_files().items()):
            purpose, commands = _POWERSHELL_PURPOSES.get(
                module_name,
                ("PowerShell module from this project.", []),
            )
            entries.append(
                {
                    "shell": "powershell",
                    "kind": "module",
                    "name": module_path.stem,
                    "path": module_path.relative_to(PROJECT_ROOT).as_posix(),
                    "purpose": purpose,
                    "commands": commands,
                }
            )

        for script_name, script_path in sorted(_script_files().items()):
            entries.append(
                {
                    "shell": "powershell",
                    "kind": "script",
                    "name": script_path.name,
                    "path": script_path.relative_to(PROJECT_ROOT).as_posix(),
                    "purpose": _POWERSHELL_SCRIPT_PURPOSES.get(
                        script_path.name.lower(),
                        "PowerShell script from this project.",
                    ),
                }
            )

    if shell in {"all", "bash"}:
        for script_name, script_path in sorted(_bash_files().items()):
            entries.append(
                {
                    "shell": "bash",
                    "kind": "script",
                    "name": script_path.name,
                    "path": script_path.relative_to(PROJECT_ROOT).as_posix(),
                    "purpose": _BASH_PURPOSES.get(
                        script_path.name.lower(),
                        "Bash script from this project.",
                    ),
                }
            )

    if query:
        entries = [
            entry
            for entry in entries
            if query in entry["name"].lower() or query in entry["path"].lower()
        ]
    return entries


def get_function_call_tools() -> list[dict[str, Any]]:
    """Return OpenAI-compatible function tool declarations for agent setup."""

    modules = sorted(
        path.stem
        for module_name, path in _module_files().items()
        if _POWERSHELL_PURPOSES.get(module_name, ("", []))[1]
    )
    scripts = sorted(path for path in _script_files())
    return [
        {
            "type": "function",
            "function": {
                "name": "get_open_script_tool_info",
                "description": (
                    "Find the purpose and available functions of openScript "
                    "PowerShell modules and Bash scripts."
                ),
                "parameters": {
                    "type": "object",
                    "properties": {
                        "shell": {
                            "type": "string",
                            "enum": ["all", "powershell", "bash"],
                            "description": "Which shell's tools to list.",
                        },
                        "name": {
                            "type": "string",
                            "description": "Optional module or script name filter.",
                        },
                    },
                    "additionalProperties": False,
                },
            },
        },
        {
            "type": "function",
            "function": {
                "name": "invoke_open_script_module",
                "description": (
                    "Invoke an exported function from an allowlisted PowerShell "
                    "module under this project's power directory. Pass the "
                    "function's named parameters as a JSON object."
                ),
                "parameters": {
                    "type": "object",
                    "properties": {
                        "module": {
                            "type": "string",
                            "enum": modules,
                            "description": "PowerShell module name, without .psm1.",
                        },
                        "function": {
                            "type": "string",
                            "description": "Exported function name from that module.",
                        },
                        "arguments": {
                            "type": "object",
                            "description": "Named PowerShell function parameters.",
                            "additionalProperties": True,
                        },
                    },
                    "required": ["module", "function"],
                    "additionalProperties": False,
                },
            },
        },
        {
            "type": "function",
            "function": {
                "name": "invoke_open_script_ps1",
                "description": (
                    "Run an allowlisted .ps1 script from this project with "
                    "separate command-line arguments; no shell command string "
                    "is evaluated."
                ),
                "parameters": {
                    "type": "object",
                    "properties": {
                        "script": {
                            "type": "string",
                            "enum": scripts,
                            "description": "Project-relative path to an existing .ps1 script.",
                        },
                        "arguments": {
                            "type": "array",
                            "items": {"type": "string"},
                            "description": "Script arguments as separate strings.",
                        },
                    },
                    "required": ["script"],
                    "additionalProperties": False,
                },
            },
        },
    ]


_MODULE_INVOKE_SCRIPT = r"""
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$response = $null
try {
    $request = ConvertFrom-Json -InputObject $env:OPEN_SCRIPT_REQUEST -AsHashtable -ErrorAction Stop
    $modulePath = Join-Path -Path (Join-Path $env:OPEN_SCRIPT_ROOT 'power') -ChildPath ($request.module + ".psm1")
    $expectedRoot = [System.IO.Path]::GetFullPath((Join-Path $env:OPEN_SCRIPT_ROOT 'power'))
    $resolvedModule = (Resolve-Path -LiteralPath $modulePath -ErrorAction Stop).Path
    if (-not $resolvedModule.StartsWith($expectedRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'Module path is outside the project PowerShell directory.'
    }

    $importedModules = @(Import-Module -Name $resolvedModule -PassThru -Force -ErrorAction Stop)
    $moduleName = [System.IO.Path]::GetFileNameWithoutExtension($resolvedModule)
    $command = Get-Command -Name $request.function -Module $moduleName -ErrorAction Stop |
        Where-Object { $_.CommandType -in @('Function', 'Cmdlet') } |
        Select-Object -First 1
    if ($null -eq $command) {
        throw "Function '$($request.function)' is not exported by module '$moduleName'."
    }

    $parameters = @{}
    foreach ($key in $request.arguments.Keys) {
        if (-not $command.Parameters.ContainsKey([string]$key)) {
            throw "Unknown parameter '$key' for '$($request.function)'."
        }
        $parameters[[string]$key] = $request.arguments[$key]
    }

    $rawOutput = @(& $command @parameters *>&1)
    $output = foreach ($item in $rawOutput) {
        if ($item -is [System.Management.Automation.InformationRecord]) {
            [string]$item.MessageData
        }
        elseif ($item -is [System.Management.Automation.ErrorRecord]) {
            [pscustomobject]@{ stream = 'error'; message = $item.ToString() }
        }
        else {
            $item
        }
    }
    $response = @{ success = $true; output = @($output) }
}
catch {
    $response = @{ success = $false; error = $_.Exception.Message }
}
[Console]::Out.WriteLine(($response | ConvertTo-Json -Depth 30 -Compress))
"""

_SCRIPT_INVOKE_SCRIPT = r"""
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$response = $null
try {
    $request = ConvertFrom-Json -InputObject $env:OPEN_SCRIPT_REQUEST -AsHashtable -ErrorAction Stop
    $target = [System.IO.Path]::GetFullPath($env:OPEN_SCRIPT_TARGET)
    $root = [System.IO.Path]::GetFullPath($env:OPEN_SCRIPT_ROOT)
    if (-not $target.StartsWith($root + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'Script path is outside the project directory.'
    }
    $scriptArguments = @($request.arguments)
    $rawOutput = @(& $target @scriptArguments *>&1)
    $output = foreach ($item in $rawOutput) {
        if ($item -is [System.Management.Automation.InformationRecord]) {
            [string]$item.MessageData
        }
        elseif ($item -is [System.Management.Automation.ErrorRecord]) {
            [pscustomobject]@{ stream = 'error'; message = $item.ToString() }
        }
        else {
            $item
        }
    }
    $response = @{ success = $true; output = @($output) }
}
catch {
    $response = @{ success = $false; error = $_.Exception.Message }
}
[Console]::Out.WriteLine(($response | ConvertTo-Json -Depth 30 -Compress))
"""


def _powershell_executable() -> str:
    executable = shutil.which("pwsh") or shutil.which("powershell")
    if not executable:
        raise AgentAssistantError(
            "PowerShell was not found. Install PowerShell 7 (pwsh) or Windows PowerShell."
        )
    return executable


def _run_powershell(
    script: str,
    request: dict[str, Any],
    timeout: int,
    target: Path | None = None,
) -> dict[str, Any]:
    command = base64.b64encode(script.encode("utf-16le")).decode("ascii")
    environment = {
        **os.environ,
        "OPEN_SCRIPT_ROOT": str(PROJECT_ROOT),
        "OPEN_SCRIPT_REQUEST": json.dumps(request, ensure_ascii=False),
    }
    if target is not None:
        environment["OPEN_SCRIPT_TARGET"] = str(target)

    try:
        process = subprocess.run(
            [
                _powershell_executable(),
                "-NoLogo",
                "-NoProfile",
                "-NonInteractive",
                "-EncodedCommand",
                command,
            ],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            env=environment,
            timeout=timeout,
            check=False,
        )
    except subprocess.TimeoutExpired as exc:
        raise AgentAssistantError(f"PowerShell invocation timed out after {timeout} seconds.") from exc
    except OSError as exc:
        raise AgentAssistantError(f"Could not start PowerShell: {exc}") from exc

    lines = [line for line in process.stdout.splitlines() if line.strip()]
    if not lines:
        details = process.stderr.strip() or f"PowerShell exited with code {process.returncode}."
        raise AgentAssistantError(details)
    try:
        response = json.loads(lines[-1])
    except json.JSONDecodeError as exc:
        details = process.stderr.strip() or process.stdout.strip()
        raise AgentAssistantError(f"PowerShell returned invalid JSON: {details}") from exc
    if not response.get("success"):
        raise AgentAssistantError(response.get("error", "PowerShell tool failed."))
    return response


def invoke_powershell_module(
    module: str,
    function: str,
    arguments: dict[str, Any] | None = None,
    timeout: int = 300,
) -> list[Any]:
    """Invoke an exported function from one of the project's PowerShell modules."""

    if not isinstance(module, str) or not isinstance(function, str):
        raise TypeError("module and function must be strings.")
    modules = _module_files()
    module_path = modules.get(module.lower())
    if module_path is None:
        raise ValueError(f"Unknown project PowerShell module: {module!r}.")
    if not _POWERSHELL_PURPOSES.get(module.lower(), ("", []))[1]:
        raise ValueError(f"PowerShell module {module!r} does not export callable functions.")
    if not function.strip():
        raise ValueError("function must not be empty.")
    if arguments is None:
        arguments = {}
    if not isinstance(arguments, dict) or not all(isinstance(key, str) for key in arguments):
        raise TypeError("arguments must be a JSON object with string keys.")
    if not 1 <= timeout <= 3600:
        raise ValueError("timeout must be between 1 and 3600 seconds.")

    response = _run_powershell(
        _MODULE_INVOKE_SCRIPT,
        {
            "module": module_path.stem,
            "function": function,
            "arguments": arguments,
        },
        timeout,
    )
    return response["output"]


def invoke_powershell_script(
    script: str,
    arguments: list[str] | None = None,
    timeout: int = 300,
) -> list[Any]:
    """Run an allowlisted project .ps1 file with separate string arguments."""

    if not isinstance(script, str):
        raise TypeError("script must be a project-relative path string.")
    scripts = _script_files()
    key = script.replace("\\", "/").lower()
    target = scripts.get(key)
    if target is None:
        raise ValueError(f"Unknown project PowerShell script: {script!r}.")
    if arguments is None:
        arguments = []
    if not isinstance(arguments, list) or not all(isinstance(item, str) for item in arguments):
        raise TypeError("arguments must be a list of strings.")
    if not 1 <= timeout <= 3600:
        raise ValueError("timeout must be between 1 and 3600 seconds.")

    response = _run_powershell(
        _SCRIPT_INVOKE_SCRIPT,
        {"arguments": arguments},
        timeout,
        target=target.resolve(),
    )
    return response["output"]


def dispatch_tool(name: str, arguments: dict[str, Any]) -> Any:
    """Dispatch an agent function call by its declared function name."""

    if not isinstance(arguments, dict):
        raise TypeError("Function-call arguments must be a JSON object.")
    if name == "get_open_script_tool_info":
        return get_tool_info(
            shell=arguments.get("shell", "all"),
            name=arguments.get("name"),
        )
    if name == "invoke_open_script_module":
        return invoke_powershell_module(
            module=arguments.get("module"),
            function=arguments.get("function"),
            arguments=arguments.get("arguments", {}),
        )
    if name == "invoke_open_script_ps1":
        return invoke_powershell_script(
            script=arguments.get("script"),
            arguments=arguments.get("arguments", []),
        )
    raise ValueError(f"Unknown agent tool: {name!r}.")


def _print_json(value: Any) -> None:
    print(json.dumps(value, ensure_ascii=False, indent=2, default=str))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="action", required=True)

    subparsers.add_parser("tools", help="Print OpenAI-compatible function tool definitions.")

    info_parser = subparsers.add_parser("info", help="Describe project modules and scripts.")
    info_parser.add_argument("--shell", choices=["all", "powershell", "bash"], default="all")
    info_parser.add_argument("--name", help="Optional module or script name filter.")

    call_parser = subparsers.add_parser("call-module", help="Invoke an exported PowerShell module function.")
    call_parser.add_argument("--module", required=True)
    call_parser.add_argument("--function", required=True)
    call_parser.add_argument("--arguments", default="{}", help="JSON object of named parameters.")
    call_parser.add_argument("--timeout", type=int, default=300)

    script_parser = subparsers.add_parser("run-script", help="Run an allowlisted project .ps1 script.")
    script_parser.add_argument("--script", required=True, help="Project-relative script path.")
    script_parser.add_argument(
        "--arguments",
        default="[]",
        help="JSON array of separate string arguments.",
    )
    script_parser.add_argument("--timeout", type=int, default=300)

    args = parser.parse_args(argv)
    try:
        if args.action == "tools":
            _print_json(get_function_call_tools())
        elif args.action == "info":
            _print_json(get_tool_info(shell=args.shell, name=args.name))
        elif args.action == "call-module":
            module_arguments = json.loads(args.arguments)
            _print_json(
                invoke_powershell_module(
                    args.module,
                    args.function,
                    module_arguments,
                    timeout=args.timeout,
                )
            )
        elif args.action == "run-script":
            script_arguments = json.loads(args.arguments)
            _print_json(
                invoke_powershell_script(
                    args.script,
                    script_arguments,
                    timeout=args.timeout,
                )
            )
    except (AgentAssistantError, OSError, TypeError, ValueError, json.JSONDecodeError) as exc:
        print(json.dumps({"error": str(exc)}, ensure_ascii=False), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
