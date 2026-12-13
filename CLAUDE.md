# first-roblox-game

A Roblox experience written in Luau. The code lives on disk and syncs into Roblox Studio with Rojo. Claude can also work with the open place through the Roblox Studio MCP server.

> `AGENTS.md` is a symlink to this file. Edit `CLAUDE.md` only.

## Layout

| Path | Roblox location | Runs on |
| --- | --- | --- |
| `src/server/` | `ServerScriptService.Server` | Server |
| `src/client/` | `StarterPlayer.StarterPlayerScripts.Client` | Each player's client |
| `src/shared/` | `ReplicatedStorage.Shared` | Both (ModuleScripts) |

`default.project.json` defines the mapping. Rojo turns file names into script types:

- `*.server.luau` becomes a `Script`
- `*.client.luau` becomes a `LocalScript`
- any other `*.luau` becomes a `ModuleScript`
- `init.luau` / `init.server.luau` / `init.client.luau` inside a folder makes the folder itself that script

## Toolchain

The tools are pinned in `rokit.toml`: rojo, selene, stylua and luau-lsp. Install them with `rokit install`.

- `rojo serve`: live-sync `src/` into Studio. Connect from the Rojo plugin in Studio.
- `rojo build -o game.rbxl`: build a place file (gitignored).
- `rojo sourcemap -o sourcemap.json`: sourcemap for luau-lsp.
- `stylua src`: format. Run it before committing.
- `selene src`: lint.
- Type-check (needs `globalTypes.d.luau` from https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau in the repo root; it's gitignored):
  `rojo sourcemap default.project.json -o sourcemap.json` then
  `luau-lsp analyze --platform=roblox --sourcemap=sourcemap.json --definitions=@roblox=globalTypes.d.luau src`

Run stylua, selene and the type check after every change, and fix anything they report before calling the work done.

## Roblox Studio MCP

`.mcp.json` registers Studio's built-in MCP server as `Roblox_Studio`. It runs `%LOCALAPPDATA%\Roblox\mcp.bat`, which Studio creates. To use it:

1. Open Studio and a place.
2. Go to Assistant → … → Settings → MCP Servers and turn on **Enable Studio as MCP server**.
3. In Claude Code, approve the `Roblox_Studio` project server (`/mcp` reconnects it).

This is the only Studio MCP registration. Don't add a second one (for example the `roblox-studio` plugin, or Studio's "Quick connect" for Claude Code), or the tools will show up twice. The `roblox-get-started` skill in `.claude/skills/` covers setup and troubleshooting. It's vendored from Roblox's official plugin, and its `connect.md` assumes the plugin, so read "the plugin's server" there as `Roblox_Studio` here.

Once connected:

- Call `list_roblox_studios` first and keep the returned `studio_id`.
- Use Studio's `list_roblox_skills` / `get_roblox_skill` (and `get_best_practices`) for Roblox-specific guidance. They match the user's Studio version. Older docs and skills call these `list_skills` / `skill`.
- Source of truth: scripts belong in `src/` and sync in through Rojo. Don't author or edit scripts in Studio through MCP (`multi_edit`, `execute_luau`) when Rojo manages them, or the next sync will overwrite the change. Use MCP to build and inspect the world (parts, models, terrain, lighting), read console output, and playtest.
- Before large MCP edits to the place, ask the user to save or publish a version.

## Skills

Project skills live in `.claude/skills/`. Sources and licenses are in `.claude/skills/THIRD_PARTY_SKILLS.md`.

- `roblox-get-started` (Roblox, official): connecting Studio.
- `roblox` plus 16 `roblox-*` specialists (roblox-suite): `roblox` routes broad requests; the others cover core, networking, datastores, UI, physics, NPCs, animation, audio, VFX, teleport, game passes, Open Cloud, Rojo, MCP, testing and audits.
- `roblox-luau` (awesome-gamedev-agent-skills): everyday Luau scripting patterns.

Where a skill says to use Studio's "Quick connect" or add a `Roblox_Studio` entry, skip that here: `.mcp.json` already registers it. Where it mentions skills that aren't installed (for example `roblox-studio-workflow`), use the closest installed one (`roblox-mcp`).

## Coding conventions

- Start every file with `--!strict` and type function parameters and returns.
- Get services with `game:GetService("...")` at the top of the file.
- **The server is authoritative.** Never trust the client: validate every `RemoteEvent` / `RemoteFunction` argument on the server (type, range, ownership, rate).
- Keep game state and DataStore access on the server only. Wrap DataStore calls in `pcall` and retry.
- Disconnect connections and clean up instances you create (for example with a Trove or Maid-style cleaner) so nothing leaks when players leave.
- Prefer `task.wait` / `task.spawn` / `task.delay` over the deprecated `wait` / `spawn` / `delay`.
- Use string interpolation (`` `Hello {name}` ``) and tabs for indentation (see `stylua.toml`).

## Workflow

1. Edit Luau in `src/`.
2. Run `stylua src` and `selene src`.
3. With `rojo serve` running and Studio connected, playtest in Studio (or via MCP `start_stop_play` + `get_console_output`).
4. Commit small, focused changes.
