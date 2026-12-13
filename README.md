# first-roblox-game

My first Roblox experience, written in [Luau](https://luau.org). The code lives in this repo and syncs into Roblox Studio with [Rojo](https://rojo.space).

> Game design and features will be documented here as the game takes shape.

## Project layout

```
src/
  server/   -> ServerScriptService.Server              (server scripts)
  client/   -> StarterPlayer.StarterPlayerScripts.Client (player scripts)
  shared/   -> ReplicatedStorage.Shared                (modules used by both)
default.project.json   Rojo project: maps src/ into the game
rokit.toml             pinned toolchain (rojo, selene, stylua, luau-lsp)
```

Rojo turns file names into script types: `*.server.luau` becomes a Script, `*.client.luau` a LocalScript, and any other `*.luau` a ModuleScript.

## Getting started

1. Install [Roblox Studio](https://create.roblox.com/docs/studio/setup) and [Rokit](https://github.com/rojo-rbx/rokit).
2. Install the toolchain from this folder:

   ```sh
   rokit install
   ```

3. Install the Rojo plugin in Studio (`rojo plugin install`), then start syncing:

   ```sh
   rojo serve
   ```

4. In Studio, open a place, click **Rojo → Connect**, and press **Play** to test.

To build a place file without Studio running: `rojo build -o game.rbxl`.

## Code quality

```sh
stylua src   # format
selene src   # lint
```

Every script starts with `--!strict`. The server is authoritative: anything the client sends through a remote is validated on the server.

## Working with AI agents

This repo is set up for Claude Code and other coding agents:

- [`CLAUDE.md`](CLAUDE.md) holds the project instructions. `AGENTS.md` is a symlink to it.
- [`.mcp.json`](.mcp.json) connects to Roblox Studio's built-in MCP server, so an agent can inspect the place, playtest, and read console output. Turn it on in Studio under **Assistant → ⋯ → Settings → MCP Servers → Enable Studio as MCP server**.
- [`.claude/skills/`](.claude/skills/) contains Roblox and Luau skills. Sources and licenses are in [`THIRD_PARTY_SKILLS.md`](.claude/skills/THIRD_PARTY_SKILLS.md).
