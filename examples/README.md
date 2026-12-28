# Examples

These examples use the runnable entry points in `script/` and the sample
source file beside this README.

Run the line-count examples from the repository root:

```powershell
pwsh -File .\examples\count.ps1
```

```bash
bash ./examples/count.sh
```

To try documentation generation, run the following from the repository root.
It requires Ollama and a locally available model; the output is written to
`Documentation/sample`:

```powershell
.\script\autoDoc.ps1 Invoke-AutoDoc '{"Path":".\examples\sample.cpp","OutputFormat":"All","OutputDir":".\Documentation\sample"}'
```
