# Uninstall Zulong Memory beta

Use the installed CLI from the private source-runtime directory. On Windows the
default CLI is:

```powershell
$cli = "$env:LOCALAPPDATA\Zulong Memory Source Beta\.venv\Scripts\python.exe"
& $cli -m zulong_memory_mcp.cli host uninstall --target codex
& $cli -m zulong_memory_mcp.cli host uninstall --target claude-code
& $cli -m zulong_memory_mcp.cli host uninstall --target vscode
& $cli -m zulong_memory_mcp.cli runtime stop
& $cli -m zulong_memory_mcp.cli runtime uninstall
```

On macOS the default CLI is:

```sh
CLI="$HOME/Library/Application Support/Zulong Memory Source Beta/.venv/bin/python"
"$CLI" -m zulong_memory_mcp.cli host uninstall --target codex
"$CLI" -m zulong_memory_mcp.cli host uninstall --target claude-code
"$CLI" -m zulong_memory_mcp.cli host uninstall --target vscode
"$CLI" -m zulong_memory_mcp.cli runtime stop
"$CLI" -m zulong_memory_mcp.cli runtime uninstall
```

Uninstall is ownership-aware: it removes only Zulong-owned MCP entries and must
leave unrelated providers, model catalogs, IDE settings, and other MCP servers
untouched. Historical memory data is not deleted unless the user separately
removes the data directory.
