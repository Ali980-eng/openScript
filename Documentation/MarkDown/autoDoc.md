# AutoDoc PowerShell module

The `autoDoc.psm1` module generates documentation for source files with a
locally installed Ollama model. The executable `script/autoDoc.ps1` entry point
calls the module in `models/`.

## Requirements

- PowerShell.
- Ollama installed and available on `PATH`.
- The selected Ollama model available locally, or access to pull it.

## Run from the command line

```powershell
.\script\autoDoc.ps1
.\script\autoDoc.ps1 Set-OllamaModel '{"Name":"phi3:mini"}'
.\script\autoDoc.ps1 Invoke-AutoDoc '{"Path":".\src","OutputFormat":"All","Recurse":true}'
```

With no function name, the script prints the available exported functions.
Arguments are passed as a JSON object with the function's named parameters.
`Invoke-AutoDoc` accepts a file or directory. Supported output formats are
`txt`, `md`, `doxygen`, and `All`. For a directory, `-Recurse` includes
subdirectories and `-Extensions` can limit the file types. Generated files are
written to `.\Documentation` by default; `-OutputDir` changes the destination
and `-Force` permits replacing existing output.

For one file:

```powershell
.\script\autoDoc.ps1 Invoke-AutoDoc '{"Path":".\src\main.cpp","OutputFormat":"md","OutputDir":".\Documentation"}'
```
