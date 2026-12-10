/**
 * openhouse — TUI part (the hub screen).
 *
 * A slash command `/hub-screen` (aliases `/hub`) opens a panel showing the hub's own view, read fresh from
 * `oh-hub` while the panel is mounted (every 20s). Everything shown is read from oh-hub; the only actions a
 * press may take are `oh-hub wake`, `oh-hub continue`. No policy lives on this screen — the hub skill carries
 * the reasoning.
 */
import { Plugin } from "@opencode/plugin/tui"
import { usePlugin } from "@opencode/plugin/tui"
import { createSignal, createEffect, onCleanup } from "solid-js"
import * as path from "node:path"
import * as fs from "node:fs"

const POLL_MS = 20_000
const PLUGIN_ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), "..", "..", "..")

function hubRootFrom(directory: string): string | null {
  let dir = directory
  for (let i = 0; i < 40; i++) {
    try {
      const p = path.join(dir, ".openhouse-hub")
      if (fs.statSync(p).isDirectory()) return dir
    } catch { /* keep walking up */ }
    const parent = path.dirname(dir)
    if (parent === dir) return null
    dir = parent
  }
  return null
}

async function runHhHub(root: string, args: string[]): Promise<{ exitCode: number; stdout: string; stderr: string }> {
  const hhHub = path.join(PLUGIN_ROOT, "bin", "oh-hub")
  const { spawn } = await import("node:child_process")
  return await new Promise((resolve) => {
    const child = spawn(hhHub, args, { cwd: root })
    let stdout = ""
    let stderr = ""
    child.stdout?.on("data", (d) => { stdout += d })
    child.stderr?.on("data", (d) => { stderr += d })
    child.on("error", (err) => resolve({ exitCode: 1, stdout: "", stderr: String(err) }))
    child.on("close", (code) => resolve({ exitCode: code ?? 1, stdout, stderr }))
  })
}

async function loadView(root: string): Promise<any> {
  let projects: any[] = []
  let away: any = null
  let error = ""
  try {
    const r = await runHhHub(root, ["status", "--json"])
    if (r.exitCode === 0) {
      const s = JSON.parse(r.stdout)
      projects = s?.projects ?? []
      away = s?.hub?.away ?? null
    } else {
      error = `status: ${(r.stderr || r.stdout).trim().split("\n").slice(-1)[0] || `exit ${r.exitCode}`}`
    }
  } catch {
    error = "cannot read the hub (oh-hub status)"
  }
  return { root, projects, away, error }
}

export default Plugin.define({
  id: "openhouse",
  async setup(context) {
    const locationDirectory = () => {
      const location = context.location ?? context.data.location.default()
      return location?.directory ?? process.cwd()
    }

    context.keymap.layer(() => ({
      mode: "global",
      priority: 20,
      commands: [
        {
          id: "openhouse.screen",
          title: "Open hub screen",
          group: "Openhouse",
          palette: true,
          slash: { name: "hub-screen", aliases: ["hub"] },
          enabled: () => true,
          run: async () => {
            if (!hubRootFrom(locationDirectory())) {
              context.ui.toast.show({ message: "no hub folder found (.openhouse-hub)", variant: "error" })
              return
            }
            context.ui.panel.open("openhouse.panel")
          },
        },
      ],
    }))

    const unregisterSlot = context.ui.slot({
      append: "session.panel",
      render: (panel) => {
        if (panel.name !== "openhouse.panel") return null
        return <HubPanel />
      },
    })

    return () => {
      unregisterSlot?.()
    }
  },
})

function HubPanel() {
  const context = usePlugin()
  const [view, setView] = createSignal<any>(null)
  const locationDirectory = () => {
    const location = context.location ?? context.data.location.default()
    return location?.directory ?? process.cwd()
  }

  const refresh = async () => {
    const root = hubRootFrom(locationDirectory())
    if (!root) {
      setView({ root: null, projects: [], away: null, error: "no hub folder found (.openhouse-hub)" })
      return
    }
    try {
      setView(await loadView(root))
    } catch {
      setView({ root, projects: [], away: null, error: "cannot read the hub (oh-hub)" })
    }
  }

  createEffect(() => {
    void refresh()
  })
  const interval = setInterval(() => { void refresh() }, POLL_MS)
  onCleanup(() => clearInterval(interval))

  context.keymap.layer(() => ({
    mode: "global",
    priority: 30,
    commands: [
      {
        id: "openhouse.resume",
        title: "Resume stopped orchestrator",
        group: "Openhouse",
        bind: "r",
        enabled: () => {
          const v = view()
          return !!(v?.projects ?? []).some((p: any) => ["stopped", "resumable"].includes(p?.orchestrator?.state))
        },
        run: async () => {
          const v = view()
          const p = (v?.projects ?? []).find((p: any) => ["stopped", "resumable"].includes(p?.orchestrator?.state))
          if (!p) return
          const r = await runHhHub(v.root, ["wake", p.name])
          context.ui.toast.show({
            message: r.exitCode === 0 ? `resumed ${p.name}` : `could not resume ${p.name}: ${(r.stderr || r.stdout).trim().split("\n").slice(-1)[0]}`,
            variant: r.exitCode === 0 ? "success" : "error",
          })
          await refresh()
        },
      },
      {
        id: "openhouse.continue",
        title: "Continue orchestrator waiting on a question",
        group: "Openhouse",
        bind: "c",
        enabled: () => {
          const v = view()
          return !!(v?.projects ?? []).some((p: any) => p?.orchestrator?.starting || p?.orchestrator?.question)
        },
        run: async () => {
          const v = view()
          const p = (v?.projects ?? []).find((p: any) => p?.orchestrator?.starting || p?.orchestrator?.question)
          if (!p) return
          const r = await runHhHub(v.root, ["continue", p.name])
          context.ui.toast.show({
            message: r.exitCode === 0 ? `sent ${p.name}'s first line` : `could not continue ${p.name}: ${(r.stderr || r.stdout).trim().split("\n").slice(-1)[0]}`,
            variant: r.exitCode === 0 ? "success" : "error",
          })
          await refresh()
        },
      },
    ],
  }))

  const v = view()
  return (
    <box flexDirection="column" paddingX={1}>
      <text>{v?.root ? `openhouse hub — ${v.root}` : "openhouse hub — no hub folder found"}</text>
      {v?.away ? <text>away until {new Date(v.away.until * 1000).toISOString()}</text> : null}
      {v?.error ? <text>{v.error}</text> : null}
      {(v?.projects ?? []).map((p: any) => {
        const o = p.orchestrator ?? {}
        const state = o.state ?? "unknown"
        const agents = p.agents ?? []
        const open = p.open_tasks ?? 0
        return (
          <text>
            {p.name} — orchestrator {state} · {agents.length} agent{agents.length === 1 ? "" : "s"} · {open} open task{open === 1 ? "" : "s"}
            {o.question ? " · a question is on its screen" : ""}
          </text>
        )
      })}
      {(v?.projects ?? []).length === 0 ? <text>no projects yet — the hub is empty</text> : null}
      <text>r = resume · c = continue · esc = close</text>
    </box>
  )
}
