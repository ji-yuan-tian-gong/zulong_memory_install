# Zulong Memory source-runtime beta install

This internal beta installs Zulong Memory as a local stdio MCP server for
Codex by default. It is a Python 3.12 source-runtime package, not a signed
native app.

## Requirements

- Windows 10/11 or macOS.
- Python 3.12 available as `py -3.12`, `python`, `python3.12`, or `python3`.
- Network access to download hash-locked Python dependencies and the release
  archive.
- Codex, Claude Code, or VS Code already installed if you want automatic host
  registration.

Supabase login is not required for local memory. AIMAMI/model proxy is disabled
by default and the installer does not change model providers or model catalogs.

## One-line install

Windows PowerShell, default Codex MCP:

```powershell
irm https://raw.githubusercontent.com/ji-yuan-tian-gong/zulong_memory_install/main/install-source-beta.ps1 | iex
```

macOS Terminal, default Codex MCP:

```sh
curl -fsSL https://raw.githubusercontent.com/ji-yuan-tian-gong/zulong_memory_install/main/install-source-beta.sh | sh
```

## Install all supported hosts

Windows PowerShell:

```powershell
$url = 'https://raw.githubusercontent.com/ji-yuan-tian-gong/zulong_memory_install/main/install-source-beta.ps1'
$script = Join-Path $env:TEMP 'install-zulong-source-beta.ps1'
irm $url -OutFile $script
powershell -ExecutionPolicy Bypass -File $script -Targets codex,claude-code,vscode
```

macOS Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/ji-yuan-tian-gong/zulong_memory_install/main/install-source-beta.sh -o /tmp/install-zulong-source-beta.sh
sh /tmp/install-zulong-source-beta.sh --targets codex,claude-code,vscode
```

## Dry run

Windows:

```powershell
$url = 'https://raw.githubusercontent.com/ji-yuan-tian-gong/zulong_memory_install/main/install-source-beta.ps1'
$script = Join-Path $env:TEMP 'install-zulong-source-beta.ps1'
irm $url -OutFile $script
powershell -ExecutionPolicy Bypass -File $script -PlanOnly
```

macOS:

```sh
curl -fsSL https://raw.githubusercontent.com/ji-yuan-tian-gong/zulong_memory_install/main/install-source-beta.sh -o /tmp/install-zulong-source-beta.sh
sh /tmp/install-zulong-source-beta.sh --plan-only
```

The installer verifies HTTPS, file size, and SHA-256 before installing. It
keeps the previous installation until the final swap succeeds.
