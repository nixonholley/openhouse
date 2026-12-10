/**
 * openhouse — server plugin for OpenCode.
 *
 * One file, six jobs, mirroring the Claude Code plugin's hooks:
 *  - oh-guard-env: prepends this plugin's bin/guard to the PATH of every shell command (guards refuse
 *    rm/find/rsync on protected folders);
 *  - oh-session-hook: in a session started in the hub's folder, instructs the session once per session that
 *    it is the owner's hub; in a registered agent session, warns when the context usage crosses
 *    rotate_at_percent (OpenCode has no stop hook; the context hook is the closest injection point);
 *  - oh-away-hook: while the owner is away, denies pushes/publishing/uploads, MCP servers not listed in
 *    away_mcp_allow, writes to OpenCode's own configuration, openhouse's plugin/agent files and git-write
 *    shell commands outside the team, and child agents; enforced at the permission layer;
 *  - hub guard: in the hub session, denies edit/write outside the hub's own memory folder and git-write
 *    shell commands;
 *  - low disk: tells the session once a session is below min_free_gb of free disk;
 *  - options: resolved once at setup (defaults < global config < nearest project config) and saved to
 *    ~/.openhouse/options.json for the oh-* binaries, like the Claude Code plugin's settings.json.
 */
import { Plugin } from "@opencode/plugin"
import * as fs from "node:fs"
import * as path from "node:path"
import { fileURLToPath } from "node:url"

const PLUGIN_DIR = path.dirname(fileURLToPath(import.meta.url))
const PLUGIN_ROOT = path.resolve(PLUGIN_DIR, "..", "..", "..")
const HOME = process.env.HOME ?? ""

// ---- options: defaults < global config < projects (nearest wins) ---------------------------------------------
function readPluginsOptions(file: string): Record<string, unknown> {
  try {
    const raw = JSON.parse(fs.readFileSync(file, "utf8"))
    const plugins = Array.isArray(raw?.plugins) ? raw.plugins : []
    for (let i = plugins.length - 1; i >= 0; i--) {
      const p = plugins[i]
      const pkg = typeof p === "string" ? p : p?.package
      if (typeof pkg !== "string" || !pkg.includes("openhouse")) continue
      const options = typeof p === "object" ? p?.options : undefined
      return typeof options === "object" && options !== null ? (options as Record<string, unknown>) : {}
    }
  } catch { /* missing or unparseable: defaults only */ }
  return {}
}

function loadOptions(): Record<string, unknown> {
  let defaults: Record<string, unknown> = {}
  try {
    defaults = JSON.parse(fs.readFileSync(path.join(PLUGIN_DIR, "defaults.json"), "utf8"))
  } catch { /* defaults missing: empty */ }
  const parts: Record<string, unknown>[] = []
  const globalFile = path.join(HOME, ".config", "opencode", "opencode.json")
  const globalOpts = readPluginsOptions(globalFile)
  if (Object.keys(globalOpts).length) parts.push(globalOpts)
  const chain: Record<string, unknown>[] = []
  try {
    let dir = process.cwd()
    while (true) {
      const opts = readPluginsOptions(path.join(dir, ".opencode", "opencode.json"))
      if (Object.keys(opts).length) chain.unshift(opts)
      const parent = path.dirname(dir)
      if (parent === dir) break
      dir = parent
    }
    parts.push(...chain)
  } catch { /* cwd unreadable: defaults only */ }
  return { ...defaults, ...Object.assign({}, ...parts) }
}

function loadPluginName(): string {
  try {
    const raw = JSON.parse(fs.readFileSync(path.join(PLUGIN_DIR, "package.json"), "utf8"))
    if (typeof raw?.name === "string" && raw.name.trim() !== "") return raw.name.trim()
  } catch { /* fall through */ }
  return "openhouse"
}

const PLUGIN_NAME = loadPluginName()

const options = loadOptions()

function saveOptions(): void {
  try {
    if (!HOME) return
    const dir = path.join(HOME, ".openhouse")
    fs.mkdirSync(dir, { recursive: true, mode: 0o700 })
    fs.writeFileSync(path.join(dir, "options.json"), JSON.stringify(options, null, 2) + "\n", { mode: 0o644 })
  } catch { /* best effort; bash falls back to defaults.json */ }
}
saveOptions()

function optString(key: string, fallback: string): string {
  const v = options[key]
  return typeof v === "string" && v.trim() !== "" ? v : fallback
}
function optNum(key: string, fallback: number): number {
  const n = typeof options[key] === "number" ? options[key] as number : Number(options[key])
  return Number.isFinite(n) ? n : fallback
}
function optBool(key: string, fallback: boolean): boolean {
  const v = options[key]
  if (typeof v === "boolean") return v
  if (v === "true") return true
  if (v === "false") return false
  return fallback
}

const rotateAt = optNum("rotate_at_percent", 50)
const minFreeGb = optNum("min_free_gb", 20)
const awayMcpAllow = optString("away_mcp_allow", "").split(",").map(s => s.trim()).filter(Boolean)

function freeDiskGb(dir: string | undefined): number | null {
  try {
    const st = (fs as any).statfsSync(dir ?? "/")
    return (st.bavail * st.bsize) / 1e9
  } catch { return null }
}

// ---- session/hub helpers -------------------------------------------------------------------------------------
function hubRootFor(directory: string | undefined): string | null {
  if (!directory) return null
  let dir = directory
  for (let i = 0; i < 40; i++) {
    try {
      const p = path.join(dir, ".openhouse-hub")
      const st = fs.statSync(p)
      if (st.isDirectory() && !fs.lstatSync(p).isSymbolicLink()) return dir
    } catch { /* keep walking up */ }
    const parent = path.dirname(dir)
    if (parent === dir) return null
    dir = parent
  }
  return null
}

function isHubSession(directory: string | undefined): string | null {
  // The hub session is one started in the hub's own folder, which oh-hub owns.
  const hub = hubRootFor(directory)
  return hub && directory === hub ? hub : null
}

function agentRegistration(directory: string | undefined, sessionID: string): { agent: string; dir: string } | null {
  if (!directory) return null
  const team = path.join(directory, ".openhouse", "team")
  let entries: string[]
  try {
    entries = fs.readdirSync(team)
  } catch {
    return null
  }
  for (const agent of entries) {
    try {
      const raw = JSON.parse(fs.readFileSync(path.join(team, agent, "session.json"), "utf8"))
      if (raw?.session_id === sessionID) return { agent, dir: team }
    } catch { /* not this session */ }
  }
  return null
}

function teamWindow(directory: string, agent: string): number {
  try {
    const team = JSON.parse(fs.readFileSync(path.join(directory, ".openhouse", "team.json"), "utf8"))
    const entry = (team?.agents ?? []).find((a: any) => a?.name === agent)
    const w = Number(entry?.window)
    if (Number.isFinite(w) && w > 0) return w
  } catch { /* fall through */ }
  return optNum("window_builder", 1000000)
}

function awayInfo(hubFolder: string): { away: boolean; hook: boolean; mcpAllow: string[] } | null {
  try {
    const raw = JSON.parse(fs.readFileSync(path.join(hubFolder, ".openhouse-hub", "away.json"), "utf8"))
    const until = Number(raw?.until ?? 0)
    const now = Math.floor(Date.now() / 1000)
    if (!(until > now)) return { away: false, hook: true, mcpAllow: awayMcpAllow }
    const mcpAllow = Array.isArray(raw?.mcpAllow) && raw.mcpAllow.length ? raw.mcpAllow : awayMcpAllow
    return { away: true, hook: raw?.hook !== "off", mcpAllow }
  } catch {
    return null
  }
}

async function lastInputTokens(ctx: any, sessionID: string): Promise<number> {
  try {
    const messages = await ctx.session.context({ sessionID })
    if (!Array.isArray(messages)) return 0
    for (let i = messages.length - 1; i >= 0; i--) {
      const m: any = messages[i]
      const data = m?.data ?? m
      const tokens = data?.tokens ?? m?.tokens
      const input = Number(tokens?.input)
      if (Number.isFinite(input) && input > 0) return input
    }
  } catch { /* no reading: no rotation hint */ }
  return 0
}

async function sessionDirectory(ctx: any, sessionID: string): Promise<string | undefined> {
  try {
    const info = await ctx.session.get({ sessionID })
    return info?.location?.directory ?? info?.directory ?? undefined
  } catch {
    return undefined
  }
}

// ---- guards' text patterns -----------------------------------------------------------------------------------
const PUSHISH = /\b(git\s+push|gh\s+release\s+(?:create|upload|edit|update)|gh\s+pr\s+(?:merge|create)|scp\b|rsync\b|git\s+push\b)/
const SETTINGS_WRITES = /(?:^|\/)\.opencode\/(opencode\.json|agents|plugins|skills|commands)|(?:^|\/)\.claude\/(settings|hooks|plugins|skills|agents|commands)|(?:^|\/)\.cursor-rules/
const GIT_WRITE = /\bgit\b[^;&|]*\b(push|merge|rebase|commit|checkout|branch|reset|clean|rm|add|stash|pull|tag)\b/

export default Plugin.define({
  id: "openhouse",
  async setup(ctx) {
    const notedSessions = new Set<string>()
    const notedDisk = new Set<string>()

    // oh-guard-env replacement: prepend the plugin's bin/guard (the guards come first so they win
    // over any real rm/find/rsync) and its bin/ (the oh-* executables the skills call bare).
    await ctx.shell.hook("create.before", async (event: any) => {
      try {
        const guardDir = path.join(PLUGIN_ROOT, "bin", "guard")
        const binDir = path.join(PLUGIN_ROOT, "bin")
        if (!fs.existsSync(guardDir)) return
        const current = event.env?.PATH ?? process.env.PATH ?? ""
        const parts = current.split(":")
        if (parts.includes(guardDir) && parts.includes(binDir)) return
        if (!event.env) event.env = {}
        event.env.PATH = guardDir + ":" + binDir + ":" + current
      } catch { /* never fail the session */ }
    })

    // oh-session-hook replacement: hub note once per session; rotation hint for registered agents.
    await ctx.session.hook("context", async (event: any) => {
      try {
        const sessionID = event?.sessionID
        if (!sessionID) return
        const directory = await sessionDirectory(ctx, sessionID)
        const free = freeDiskGb(directory)
        if (free !== null && free < minFreeGb && !notedDisk.has(sessionID)) {
          notedDisk.add(sessionID)
          event.system?.push?.({ type: "text", text: `Free disk is ${Math.floor(free)} GB (below ${minFreeGb} GB). Run oh-cleanup --disk before heavy work.` })
        }
        const hub = isHubSession(directory)
        if (hub && optBool("hub_auto_start", true) && !notedSessions.has(sessionID)) {
          notedSessions.add(sessionID)
          event.system?.push?.({
            type: "text",
            text: `This session is the owner's ${PLUGIN_NAME} hub (${hub}/.openhouse-hub). Before anything else, load the ${PLUGIN_NAME}:hub skill with the skill tool and follow it. If another hub session already runs in this folder (oh-hub self prints one), this session is not the hub: say so and do not load the hub skill.`,
          })
          return
        }
        const agent = agentRegistration(directory, sessionID)
        if (!agent) return
        const away = hubRootFor(directory) ? awayInfo(hubRootFor(directory) as string) : null
        const inAway = away?.away === true
        const used = await lastInputTokens(ctx, sessionID)
        if (used > 0) {
          const window = teamWindow(directory as string, agent.agent)
          const percent = Math.round((used / window) * 100)
          if (percent >= rotateAt) {
            event.system?.push?.({
              type: "text",
              text: `You are at ${percent}% of your context window. Update your handoff file (.openhouse/team/${agent.agent}/handoff.md), then rotate with oh-rotate ${agent.agent} instead of continuing.${inAway ? " While the owner is away, do not start anything new; finish what you are doing." : ""}`,
            })
          }
        }
      } catch { /* a hook failure must never block the session */ }
    })

    // oh-away-hook + hub guard replacement: permission-layer guards, enforced once per tool call.
    await ctx.permission.hook("evaluate", async (event: any) => {
      try {
        if (event?.effect !== "allow" && event?.effect !== "ask") return // an explicit deny is final
        const sessionID = event?.sessionID
        if (!sessionID) return
        const directory = await sessionDirectory(ctx, sessionID)
        const resources: string[] = Array.isArray(event?.resources) ? event.resources : []
        const action: string = event?.action ?? ""
        const deny = (reason: string) => {
          event.effect = "deny"
          event.message = reason
        }

        const hub = hubRootFor(directory)
        if (hub && directory === hub) {
          // hub session: no edits/writes off the hub's memory folder, no git-change commands
          const memoryDir = path.join(hub, ".openhouse-hub", "memory")
          if (action === "edit" || action === "write" || action === "patch" || action === "multiedit" || action === "notebook") {
            const first = resources[0] ?? ""
            const resolved = first.startsWith("/") ? first : path.resolve(directory, first)
            if (!resolved.startsWith(memoryDir)) {
              deny("the hub never edits projects' files; hand the work to the project's orchestrator (edits are only allowed in .openhouse-hub/memory)")
              return
            }
          }
          if (action === "shell" || action === "bash") {
            const cmd = resources[0] ?? ""
            if (GIT_WRITE.test(cmd)) {
              deny("the hub never changes a repository; hand the work to the project's orchestrator")
              return
            }
          }
          // the hub session is also an away session: fall through to the away guard
        }

        if (!hub) return
        // the away guard covers sessions openhouse owns (the hub, and any agent the teams registered), not
        // the owner's own other sessions. This is what a launch environment marker would give; the plugin has no
        // access to it.
        const isHub = hub && directory === hub
        const registered = agentRegistration(directory, sessionID)
        if (!isHub && !registered) return
        const away = awayInfo(hub)
        if (!away?.away) return
        if (!away.hook) return // the owner chose --no-hook; the away mode's own switch

        const first = resources.join(" ")
        if ((action === "shell" || action === "bash") && PUSHISH.test(first)) {
          deny("openhouse away mode refuses pushes, publishing and uploads while the owner is away")
          return
        }
        if (/^mcp/.test(action) || resources.some(r => /^mcp__|^mcp\b/.test(r))) {
          // MCP tools: name the server and check the allowlist
          const server = resources[0]?.match(/^mcp__([^_]+)/)?.[1] ?? action.match(/^mcp__([^_]+)/)?.[1] ?? ""
          const allowed = (away.mcpAllow?.length ? away.mcpAllow : awayMcpAllow).some(a => a === server || a === `mcp__${server}__${resources[0] ?? ""}` || a.startsWith("mcp__" + server))
          if (!allowed) {
            deny(`openhouse away mode refuses MCP server ${server || "?"}; the owner allows only: ${awayMcpAllow.join(", ") || "(none)"}`)
            return
          }
        }
        // writes that touch OpenCode's own configuration, openhouse's plugin/agents, or the delegate file
        if (action === "edit" || action === "write" || action === "patch" || action === "multiedit") {
          if (SETTINGS_WRITES.test(first) || first.includes("/.opencode/plugins/openhouse/") || first.includes("/.opencode/agents/")) {
            deny("openhouse away mode refuses changes to OpenCode's configuration, hooks or openhouse's own files")
            return
          }
        }
        // child agents: away sessions do not fan out
        if (action === "subagent" || action === "agent") {
          deny("openhouse away mode refuses child agents outside this team; the owner stays in control")
          return
        }
      } catch { /* a guard failure must never block the session */ }
    })
  },
})
