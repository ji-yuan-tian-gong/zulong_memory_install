# Zulong Memory source-runtime beta

This repository publishes the install metadata for Zulong Memory internal beta
`0.1.0-beta.1`.

Current release type: source-runtime beta.

- Windows and macOS are supported through a Python 3.12 source runtime.
- This is not a signed native `.exe`, `.pkg`, `.dmg`, or `.deb`.
- The local BGE and ALBERT model assets are bundled in the release archive.
- Supabase login is not required for local memory MCP operation.
- AIMAMI/model proxy is disabled by default. Standard MCP install does not
  modify model providers, model catalogs, or proxy ports.

## One-line install

Windows PowerShell:

```powershell
irm https://raw.githubusercontent.com/ji-yuan-tian-gong/zulong_memory_install/main/install-source-beta.ps1 | iex
```

macOS Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/ji-yuan-tian-gong/zulong_memory_install/main/install-source-beta.sh | sh
```

By default this installs the Codex MCP entry. To install all three supported
hosts, use the commands in [INSTALL.md](INSTALL.md).

## 联系与支持

如需安装协助或进一步了解祖龙记忆，请通过微信二维码联系，或拨打电话：
**13298914562**。

<p align="center">
  <img src="assets/wechat-qr.png" alt="微信二维码" width="360">
</p>

## Published files

- `latest.json` - release pointer
- `runtime-manifest.json` - platform/runtime index
- `source-runtime-manifest.json` - source-runtime artifact manifest
- `SHA256SUMS` - checksums for the release archive, manifests, and installers
- `install-source-beta.ps1` - Windows installer
- `install-source-beta.sh` - macOS installer

The source archive itself is attached to the GitHub release
`v0.1.0-beta.1` and is verified by size and SHA-256 before install.
